using System.Collections.Concurrent;
using System.Net;
using Authentic.Api.Data;
using Authentic.Api.Email;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.AspNetCore.TestHost;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Time.Testing;
using Npgsql;

namespace Authentic.Api.Tests.Infrastructure;

/// <summary>
/// Runs the real API against a real PostgreSQL database (a fresh one per factory),
/// with a controllable clock and an email sender that captures codes.
/// Set AUTHENTIC_TEST_PG to point at another server.
/// </summary>
public sealed class AuthenticApiFactory : WebApplicationFactory<Program>
{
    public static string ServerConnectionString =>
        Environment.GetEnvironmentVariable("AUTHENTIC_TEST_PG")
        ?? "Host=127.0.0.1;Port=55432;Username=authentic_test;Password=authentic-test";

    private readonly string _database = "authentic_test_" + Guid.NewGuid().ToString("N")[..12];

    public const string DiracoSecret = "test-diraco-secret-0123456789abcdef";
    public const string OtherSecret = "test-other-secret-0123456789abcdef";

    public FakeTimeProvider Time { get; } = new(DateTimeOffset.UtcNow);
    public CapturingEmailSender Emails { get; } = new();
    public string ConnectionString => $"{ServerConnectionString};Database={_database}";

    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        builder.UseEnvironment("Testing");
        builder.UseSetting("ConnectionStrings:Authentic", ConnectionString);
        builder.UseSetting("Database:MigrateOnStartup", "true");
        builder.UseSetting("Email:Provider", "Log");
        // Tests run account deletion explicitly, with the fake clock.
        builder.UseSetting("UserData:RunDeletionWorker", "false");
        // Two test services ("relying parties"). Only hashes of their secrets are configured, as in production.
        builder.UseSetting("Approvals:Clients:0:Id", "diraco-web");
        builder.UseSetting("Approvals:Clients:0:Name", "Arabic Diraco");
        builder.UseSetting("Approvals:Clients:0:Domain", "diraco.com");
        builder.UseSetting("Approvals:Clients:0:SecretSha256", Authentic.Api.Auth.AuthCrypto.Sha256Hex(DiracoSecret));
        builder.UseSetting("Approvals:Clients:0:ReturnUrls:0", "diro://authentic/return");
        // Two platforms behind that one client, as with the shared sign-in server auth.diraco.com.
        builder.UseSetting("Approvals:Clients:0:Platforms:0:Id", "diraco-pay-web");
        builder.UseSetting("Approvals:Clients:0:Platforms:0:Name", "Diraco Pay");
        builder.UseSetting("Approvals:Clients:0:Platforms:0:Domain", "pay.diraco.com");
        builder.UseSetting("Approvals:Clients:0:Platforms:1:Id", "insure");
        builder.UseSetting("Approvals:Clients:0:Platforms:1:Name", "DIRACO Insure");
        builder.UseSetting("Approvals:Clients:1:Id", "other-service");
        builder.UseSetting("Approvals:Clients:1:Name", "Other Service");
        builder.UseSetting("Approvals:Clients:1:SecretSha256", Authentic.Api.Auth.AuthCrypto.Sha256Hex(OtherSecret));
        builder.ConfigureTestServices(services =>
        {
            services.AddSingleton<TimeProvider>(Time);
            services.AddSingleton<IEmailSender>(Emails);
            services.AddSingleton<Microsoft.AspNetCore.Hosting.IStartupFilter, TestClientIpStartupFilter>();
        });
    }

    public HttpClient CreateClientFrom(string ip)
    {
        var client = CreateClient();
        client.DefaultRequestHeaders.Add(TestClientIpStartupFilter.Header, ip);
        return client;
    }

    public AuthenticDbContext CreateDbContext() =>
        new(new DbContextOptionsBuilder<AuthenticDbContext>().UseNpgsql(ConnectionString).Options);

    protected override void Dispose(bool disposing)
    {
        base.Dispose(disposing);
        if (!disposing) return;
        NpgsqlConnection.ClearAllPools();
        using var connection = new NpgsqlConnection($"{ServerConnectionString};Database=postgres");
        connection.Open();
        using var command = new NpgsqlCommand($"DROP DATABASE IF EXISTS \"{_database}\" WITH (FORCE)", connection);
        // A non-superuser test role can't end PostgreSQL's own background workers (autovacuum) on the
        // database; they finish within moments, so retry instead of failing an otherwise green test.
        for (var attempt = 1; ; attempt++)
        {
            try
            {
                command.ExecuteNonQuery();
                return;
            }
            catch (PostgresException e) when (e.SqlState is "42501" or "55006" && attempt < 10)
            {
                Thread.Sleep(200);
            }
        }
    }
}

/// <summary>Captures verification emails so tests can read the code.</summary>
public sealed class CapturingEmailSender : IEmailSender
{
    private readonly ConcurrentDictionary<string, ConcurrentQueue<string>> _codes = new();

    public int SentCount => _codes.Values.Sum(q => q.Count);

    public Task SendVerificationCodeAsync(string to, string code, TimeSpan validFor, CancellationToken cancellationToken)
    {
        _codes.GetOrAdd(to, _ => new()).Enqueue(code);
        return Task.CompletedTask;
    }

    public string LastCodeFor(string email) =>
        _codes.TryGetValue(email.Trim().ToLowerInvariant(), out var q) && !q.IsEmpty
            ? q.Last()
            : throw new InvalidOperationException($"No email sent to {email}.");
}

/// <summary>TestServer has no remote IP; take it from a test-only header.</summary>
internal sealed class TestClientIpStartupFilter : Microsoft.AspNetCore.Hosting.IStartupFilter
{
    public const string Header = "X-Test-Client-Ip";

    public Action<Microsoft.AspNetCore.Builder.IApplicationBuilder> Configure(Action<Microsoft.AspNetCore.Builder.IApplicationBuilder> next) => app =>
    {
        app.Use(async (context, nextMiddleware) =>
        {
            context.Connection.RemoteIpAddress =
                IPAddress.TryParse(context.Request.Headers[Header], out var ip) ? ip : IPAddress.Loopback;
            await nextMiddleware();
        });
        next(app);
    };
}
