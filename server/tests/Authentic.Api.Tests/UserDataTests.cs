using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Security.Cryptography;
using System.Text.Json;
using Authentic.Api.Audit;
using Authentic.Api.Data;
using Authentic.Api.Users;
using Authentic.Api.Tests.Infrastructure;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.Extensions.Options;

namespace Authentic.Api.Tests;

/// <summary>Profile, contacts, consents, export and account deletion: only ever the caller's own data.</summary>
public sealed class UserDataTests : IDisposable
{
    private readonly AuthenticApiFactory _factory = new();
    private readonly HttpClient _client;

    public UserDataTests() => _client = _factory.CreateClientFrom("203.0.113.70");

    public void Dispose() => _factory.Dispose();

    private async Task<HttpResponseMessage> SendAsync(HttpMethod method, string path, string token, object? body = null)
    {
        using var request = new HttpRequestMessage(method, path);
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
        if (body is not null) request.Content = JsonContent.Create(body);
        return await _client.SendAsync(request);
    }

    private static object Profile(string first = "Amina", string last = "El Idrissi") => new
    {
        firstName = first, middleName = (string?)null, lastName = last, dateOfBirth = "1990-04-12",
        preferredLanguage = "nl", timeZone = "Europe/Amsterdam",
    };

    private async Task<Guid> UserIdOf(string email)
    {
        await using var db = _factory.CreateDbContext();
        return (await db.UserEmails.SingleAsync(e => e.EmailNormalized == email)).UserId;
    }

    [Theory]
    [InlineData("GET", "/v1/users/me/profile")]
    [InlineData("PUT", "/v1/users/me/profile")]
    [InlineData("GET", "/v1/users/me/contacts")]
    [InlineData("GET", "/v1/users/me/consents")]
    [InlineData("PUT", "/v1/users/me/consents")]
    [InlineData("GET", "/v1/users/me/export")]
    [InlineData("GET", "/v1/users/me/deletion")]
    [InlineData("POST", "/v1/users/me/deletion")]
    [InlineData("DELETE", "/v1/users/me/deletion")]
    [InlineData("DELETE", "/v1/sessions")]
    public async Task EveryRoute_NeedsASignedInUser(string method, string path)
    {
        using var request = new HttpRequestMessage(new HttpMethod(method), path);
        Assert.Equal(HttpStatusCode.Unauthorized, (await _client.SendAsync(request)).StatusCode);
    }

    [Fact]
    public async Task Profile_RoundTrips_AndIsEncryptedAtRest_AndAudited_WithoutValues()
    {
        var me = await _client.SignInAsync(_factory, "profile@example.com");
        var put = await SendAsync(HttpMethod.Put, "/v1/users/me/profile", me.AccessToken, Profile());
        Assert.Equal(HttpStatusCode.OK, put.StatusCode);

        var profile = await (await SendAsync(HttpMethod.Get, "/v1/users/me/profile", me.AccessToken))
            .Content.ReadFromJsonAsync<ProfileResponse>();
        Assert.Equal("Amina", profile!.FirstName);
        Assert.Equal("El Idrissi", profile.LastName);
        Assert.Equal(new DateOnly(1990, 4, 12), profile.DateOfBirth);
        Assert.Equal("Europe/Amsterdam", profile.TimeZone);

        await using var db = _factory.CreateDbContext();
        var row = await db.UserProfiles.SingleAsync();
        foreach (var stored in new[] { row.FirstNameEnc, row.LastNameEnc, row.DateOfBirthEnc })
        {
            Assert.StartsWith("dev:", stored);
            Assert.DoesNotContain("Amina", stored);
            Assert.DoesNotContain("1990", stored);
        }
        // The same name encrypts differently every time (fresh nonce).
        await SendAsync(HttpMethod.Put, "/v1/users/me/profile", me.AccessToken, Profile());
        await using var db2 = _factory.CreateDbContext();
        Assert.NotEqual(row.FirstNameEnc, (await db2.UserProfiles.SingleAsync()).FirstNameEnc);

        var evt = await db.AuditEvents.Where(e => e.Action == "profile.updated").OrderBy(e => e.Id).FirstAsync();
        var details = evt.Details!.RootElement.GetRawText();
        Assert.Contains("firstName", details);
        Assert.DoesNotContain("Amina", details);
        Assert.DoesNotContain("1990", details);
    }

    [Fact]
    public async Task Profile_OfOneUser_IsNeverVisibleOrChangeableByAnother()
    {
        var a = await _client.SignInAsync(_factory, "alice@example.com");
        var b = await _client.SignInAsync(_factory, "bob@example.com");
        await SendAsync(HttpMethod.Put, "/v1/users/me/profile", a.AccessToken, Profile("Alice", "A"));

        var bobs = await (await SendAsync(HttpMethod.Get, "/v1/users/me/profile", b.AccessToken))
            .Content.ReadFromJsonAsync<ProfileResponse>();
        Assert.Null(bobs!.FirstName);

        await SendAsync(HttpMethod.Put, "/v1/users/me/profile", b.AccessToken, Profile("Bob", "B"));
        var alices = await (await SendAsync(HttpMethod.Get, "/v1/users/me/profile", a.AccessToken))
            .Content.ReadFromJsonAsync<ProfileResponse>();
        Assert.Equal("Alice", alices!.FirstName);

        var contacts = await (await SendAsync(HttpMethod.Get, "/v1/users/me/contacts", b.AccessToken))
            .Content.ReadFromJsonAsync<List<ContactResponse>>();
        Assert.Equal("bob@example.com", Assert.Single(contacts!).Value);
    }

    [Fact]
    public async Task Profile_CiphertextCopiedToAnotherUser_CannotBeRead()
    {
        var a = await _client.SignInAsync(_factory, "copy-a@example.com");
        var b = await _client.SignInAsync(_factory, "copy-b@example.com");
        await SendAsync(HttpMethod.Put, "/v1/users/me/profile", a.AccessToken, Profile("Secret", "Name"));
        await SendAsync(HttpMethod.Put, "/v1/users/me/profile", b.AccessToken, Profile("Other", "Person"));

        // Someone with database access moves Alice's encrypted name onto Bob's row.
        var aId = await UserIdOf("copy-a@example.com");
        var bId = await UserIdOf("copy-b@example.com");
        await using (var db = _factory.CreateDbContext())
        {
            var stolen = (await db.UserProfiles.SingleAsync(p => p.UserId == aId)).FirstNameEnc;
            await db.UserProfiles.Where(p => p.UserId == bId).ExecuteUpdateAsync(s => s.SetProperty(p => p.FirstNameEnc, stolen));
        }

        var response = await SendAsync(HttpMethod.Get, "/v1/users/me/profile", b.AccessToken);
        Assert.Equal(HttpStatusCode.ServiceUnavailable, response.StatusCode);
        Assert.Equal("profile_unavailable", await response.ProblemCodeAsync());
        Assert.DoesNotContain("Secret", await response.Content.ReadAsStringAsync());
    }

    [Theory]
    [InlineData("firstName", "Am\u0000ina")]
    [InlineData("firstName", "A‮mina")]
    [InlineData("dateOfBirth", "2999-01-01")]
    [InlineData("preferredLanguage", "dutch language")]
    [InlineData("timeZone", "Mars/Olympus")]
    public async Task Profile_RejectsInvalidInput(string field, string value)
    {
        var me = await _client.SignInAsync(_factory, "invalid@example.com");
        var body = JsonSerializer.SerializeToNode(Profile())!.AsObject();
        body[field] = value;
        var response = await SendAsync(HttpMethod.Put, "/v1/users/me/profile", me.AccessToken, body);
        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
        Assert.Contains(field, await response.Content.ReadAsStringAsync());
    }

    [Fact]
    public async Task Consents_DefaultToNotGranted_AndHistoryIsAppendOnly()
    {
        var me = await _client.SignInAsync(_factory, "consent@example.com");
        var initial = await (await SendAsync(HttpMethod.Get, "/v1/users/me/consents", me.AccessToken))
            .Content.ReadFromJsonAsync<List<ConsentResponse>>();
        Assert.All(initial!, c => Assert.False(c.Granted));

        Assert.Equal(HttpStatusCode.OK, (await SendAsync(HttpMethod.Put, "/v1/users/me/consents", me.AccessToken,
            new { purpose = "marketing", granted = true, policyVersion = "2026-12" })).StatusCode);
        await SendAsync(HttpMethod.Put, "/v1/users/me/consents", me.AccessToken,
            new { purpose = "marketing", granted = false, policyVersion = "2026-12" });
        Assert.Equal(HttpStatusCode.BadRequest, (await SendAsync(HttpMethod.Put, "/v1/users/me/consents", me.AccessToken,
            new { purpose = "sell_my_data", granted = true, policyVersion = "2026-12" })).StatusCode);

        var current = await (await SendAsync(HttpMethod.Get, "/v1/users/me/consents", me.AccessToken))
            .Content.ReadFromJsonAsync<List<ConsentResponse>>();
        Assert.False(current!.Single(c => c.Purpose == "marketing").Granted);

        await using var db = _factory.CreateDbContext();
        Assert.Equal(2, await db.UserConsents.CountAsync());
        // The database refuses to rewrite history.
        await Assert.ThrowsAnyAsync<Exception>(() =>
            db.UserConsents.ExecuteUpdateAsync(s => s.SetProperty(c => c.Granted, true)));
        await Assert.ThrowsAnyAsync<Exception>(() => db.UserConsents.ExecuteDeleteAsync());
    }

    [Fact]
    public async Task Export_ContainsOnlyTheCallersData_AndNeedsARecentSignIn()
    {
        var me = await _client.SignInAsync(_factory, "export@example.com");
        await _client.SignInAsync(_factory, "not-me@example.com");
        await SendAsync(HttpMethod.Put, "/v1/users/me/profile", me.AccessToken, Profile());

        var response = await SendAsync(HttpMethod.Get, "/v1/users/me/export", me.AccessToken);
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Contains("attachment", response.Content.Headers.ContentDisposition?.ToString() ?? response.Headers.ToString());
        var json = await response.Content.ReadAsStringAsync();
        Assert.Contains("export@example.com", json);
        Assert.Contains("Amina", json);
        Assert.DoesNotContain("not-me@example.com", json);
        Assert.DoesNotContain("codeHash", json, StringComparison.OrdinalIgnoreCase);
        Assert.DoesNotContain("tokenHash", json, StringComparison.OrdinalIgnoreCase);

        // Eleven minutes later (and a refreshed token) the same session is no longer "recent".
        _factory.Time.Advance(TimeSpan.FromMinutes(11));
        var refreshed = (await (await _client.RefreshAsync(me.RefreshToken)).Content.ReadFromJsonAsync<Authentic.Api.Auth.TokenResponse>())!;
        var late = await SendAsync(HttpMethod.Get, "/v1/users/me/export", refreshed.AccessToken);
        Assert.Equal(HttpStatusCode.Forbidden, late.StatusCode);
        Assert.Equal("step_up_required", await late.ProblemCodeAsync());

        await using var db = _factory.CreateDbContext();
        Assert.Equal(1, await db.AuditEvents.CountAsync(e => e.Action == "data.exported"));
    }

    [Fact]
    public async Task Deletion_CanBeCancelled_ThenRunsAfterTheGracePeriod_AndKeepsTheAuditTrail()
    {
        var me = await _client.SignInAsync(_factory, "delete-me@example.com");
        await _client.SignInAsync(_factory, "stays@example.com");
        await SendAsync(HttpMethod.Put, "/v1/users/me/profile", me.AccessToken, Profile());
        await SendAsync(HttpMethod.Put, "/v1/users/me/consents", me.AccessToken,
            new { purpose = "analytics", granted = true, policyVersion = "2026-12" });
        var userId = await UserIdOf("delete-me@example.com");

        var first = await SendAsync(HttpMethod.Post, "/v1/users/me/deletion", me.AccessToken);
        Assert.Equal(HttpStatusCode.Accepted, first.StatusCode);
        var scheduled = (await first.Content.ReadFromJsonAsync<DeletionResponse>())!;
        Assert.Equal(30, (int)Math.Round((scheduled.ScheduledFor - scheduled.RequestedAt).TotalDays));
        Assert.Equal(HttpStatusCode.Conflict, (await SendAsync(HttpMethod.Post, "/v1/users/me/deletion", me.AccessToken)).StatusCode);

        // Cancel, then ask again.
        Assert.Equal(HttpStatusCode.NoContent, (await SendAsync(HttpMethod.Delete, "/v1/users/me/deletion", me.AccessToken)).StatusCode);
        Assert.Equal(HttpStatusCode.Accepted, (await SendAsync(HttpMethod.Post, "/v1/users/me/deletion", me.AccessToken)).StatusCode);

        // Nothing happens before the grace period ends.
        using (var scope = _factory.Services.CreateScope())
            Assert.Equal(0, await scope.ServiceProvider.GetRequiredService<AccountDeletion>().RunDueAsync());

        _factory.Time.Advance(TimeSpan.FromDays(31));
        using (var scope = _factory.Services.CreateScope())
        {
            Assert.Equal(1, await scope.ServiceProvider.GetRequiredService<AccountDeletion>().RunDueAsync());
            Assert.Equal(0, await scope.ServiceProvider.GetRequiredService<AccountDeletion>().RunDueAsync());
            Assert.Null(await scope.ServiceProvider.GetRequiredService<AuditLog>().VerifyChainAsync());
        }

        await using var db = _factory.CreateDbContext();
        Assert.Equal(UserStatus.Deleted, (await db.Users.SingleAsync(u => u.Id == userId)).Status);
        Assert.False(await db.UserEmails.AnyAsync(e => e.UserId == userId));
        Assert.False(await db.UserProfiles.AnyAsync(p => p.UserId == userId));
        Assert.False(await db.Sessions.AnyAsync(s => s.UserId == userId && s.RevokedAt == null));
        Assert.True(await db.AuditEvents.AnyAsync(e => e.UserId == userId && e.Action == "account.deleted"));
        Assert.True(await db.UserConsents.AnyAsync(c => c.UserId == userId)); // proof of consent is kept
        Assert.Equal(HttpStatusCode.Unauthorized, (await _client.RefreshAsync(me.RefreshToken)).StatusCode);

        // The other user is untouched.
        Assert.True(await db.UserEmails.AnyAsync(e => e.EmailNormalized == "stays@example.com"));
        var otherId = await UserIdOf("stays@example.com");
        Assert.True(await db.Sessions.AnyAsync(s => s.UserId == otherId && s.RevokedAt == null));
        Assert.Equal(UserStatus.Active, (await db.Users.SingleAsync(u => u.Id == otherId)).Status);

        // The same address can sign up again, as a new account.
        await _client.SignInAsync(_factory, "delete-me@example.com");
        Assert.NotEqual(userId, await UserIdOf("delete-me@example.com"));
    }

    [Fact]
    public async Task Deletion_OfOneUser_CannotBeSeenOrCancelledByAnother()
    {
        var a = await _client.SignInAsync(_factory, "leaving@example.com");
        var b = await _client.SignInAsync(_factory, "meddler@example.com");
        Assert.Equal(HttpStatusCode.Accepted, (await SendAsync(HttpMethod.Post, "/v1/users/me/deletion", a.AccessToken)).StatusCode);

        Assert.Equal(HttpStatusCode.NotFound, (await SendAsync(HttpMethod.Get, "/v1/users/me/deletion", b.AccessToken)).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await SendAsync(HttpMethod.Delete, "/v1/users/me/deletion", b.AccessToken)).StatusCode);

        var mine = await (await SendAsync(HttpMethod.Get, "/v1/users/me/deletion", a.AccessToken))
            .Content.ReadFromJsonAsync<DeletionResponse>();
        Assert.Equal(DeletionStatus.Pending, mine!.Status);
    }

    [Fact]
    public async Task Deletion_NeedsARecentSignIn()
    {
        var me = await _client.SignInAsync(_factory, "late-delete@example.com");
        _factory.Time.Advance(TimeSpan.FromMinutes(11));
        var refreshed = (await (await _client.RefreshAsync(me.RefreshToken)).Content.ReadFromJsonAsync<Authentic.Api.Auth.TokenResponse>())!;
        var response = await SendAsync(HttpMethod.Post, "/v1/users/me/deletion", refreshed.AccessToken);
        Assert.Equal(HttpStatusCode.Forbidden, response.StatusCode);
        Assert.Equal("step_up_required", await response.ProblemCodeAsync());
    }

    [Fact]
    public async Task LogoutEverywhere_EndsOtherSessions_AndKeepsThisOne()
    {
        var phone = await _client.SignInAsync(_factory, "everywhere@example.com");
        var laptop = await _client.SignInAsync(_factory, "everywhere@example.com");
        var tablet = await _client.SignInAsync(_factory, "everywhere@example.com");
        var stranger = await _client.SignInAsync(_factory, "stranger@example.com");

        var response = await SendAsync(HttpMethod.Delete, "/v1/sessions", phone.AccessToken);
        Assert.Equal(2, (await response.Content.ReadFromJsonAsync<LogoutEverywhereResponse>())!.RevokedSessions);

        Assert.Equal(HttpStatusCode.OK, (await _client.GetMeAsync(phone.AccessToken)).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await _client.GetMeAsync(laptop.AccessToken)).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await _client.RefreshAsync(tablet.RefreshToken)).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await _client.GetMeAsync(stranger.AccessToken)).StatusCode);

        // keepCurrent=false ends this one too.
        await SendAsync(HttpMethod.Delete, "/v1/sessions?keepCurrent=false", phone.AccessToken);
        Assert.Equal(HttpStatusCode.Unauthorized, (await _client.GetMeAsync(phone.AccessToken)).StatusCode);
    }
}

/// <summary>The field cipher on its own.</summary>
public sealed class FieldEncryptionTests
{
    private static FieldEncryption Create(Dictionary<string, string> keys, string active, string environment = "Production") =>
        new(Options.Create(new UserDataOptions { FieldKeys = keys, ActiveFieldKey = active }),
            new TestEnvironment(environment), NullLogger<FieldEncryption>.Instance);

    private static string Key() => Convert.ToBase64String(RandomNumberGenerator.GetBytes(32));

    [Fact]
    public void RoundTrips_AndBindsUserAndField()
    {
        var crypto = Create(new() { ["k1"] = Key() }, "k1");
        var user = Guid.NewGuid();
        var stored = crypto.Encrypt("Zoë 🌷", user, "first_name");
        Assert.Equal("Zoë 🌷", crypto.Decrypt(stored, user, "first_name"));
        Assert.Null(crypto.Encrypt(null, user, "first_name"));

        Assert.ThrowsAny<CryptographicException>(() => crypto.Decrypt(stored, Guid.NewGuid(), "first_name"));
        Assert.ThrowsAny<CryptographicException>(() => crypto.Decrypt(stored, user, "last_name"));

        var raw = Convert.FromBase64String(stored![3..]);
        raw[^1] ^= 1;
        Assert.ThrowsAny<CryptographicException>(() => crypto.Decrypt("k1:" + Convert.ToBase64String(raw), user, "first_name"));
    }

    [Fact]
    public void Rotation_KeepsOldValuesReadable_AndUnknownKeysFail()
    {
        var k1 = Key();
        var user = Guid.NewGuid();
        var old = Create(new() { ["k1"] = k1 }, "k1").Encrypt("Old", user, "f");
        var rotated = Create(new() { ["k1"] = k1, ["k2"] = Key() }, "k2");
        Assert.Equal("Old", rotated.Decrypt(old, user, "f"));
        Assert.StartsWith("k2:", rotated.Encrypt("New", user, "f"));
        Assert.ThrowsAny<CryptographicException>(() => Create(new() { ["k3"] = Key() }, "k3").Decrypt(old, user, "f"));
    }

    [Fact]
    public void Production_RefusesMissingWeakOrUnnamedKeys()
    {
        Assert.Throws<InvalidOperationException>(() => Create([], ""));
        Assert.Throws<InvalidOperationException>(() => Create(new() { ["k1"] = Convert.ToBase64String(new byte[16]) }, "k1"));
        Assert.Throws<InvalidOperationException>(() => Create(new() { ["k1"] = Key() }, "k2"));
        Assert.Throws<InvalidOperationException>(() => Create(new() { ["a:b"] = Key() }, "a:b"));
        // Development gets a throwaway key with a warning.
        Assert.NotNull(Create([], "", "Development").Encrypt("x", Guid.NewGuid(), "f"));
    }

    private sealed class TestEnvironment(string name) : IHostEnvironment
    {
        public string EnvironmentName { get; set; } = name;
        public string ApplicationName { get; set; } = "Authentic.Api";
        public string ContentRootPath { get; set; } = "/";
        public Microsoft.Extensions.FileProviders.IFileProvider ContentRootFileProvider { get; set; } =
            new Microsoft.Extensions.FileProviders.NullFileProvider();
    }
}
