using System.Net;
using System.Net.Http.Json;
using Authentic.Api.Audit;
using Authentic.Api.Auth;
using Authentic.Api.Tests.Infrastructure;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;

namespace Authentic.Api.Tests;

/// <summary>Token refresh, rotation, reuse detection, logout, expiry, audit log.</summary>
public sealed class SessionTests : IDisposable
{
    private readonly AuthenticApiFactory _factory = new();
    private readonly HttpClient _client;

    public SessionTests() => _client = _factory.CreateClientFrom("203.0.113.20");

    public void Dispose() => _factory.Dispose();

    [Fact]
    public async Task Refresh_RotatesTheRefreshToken()
    {
        var first = await _client.SignInAsync(_factory, "rotate@example.com");

        var response = await _client.RefreshAsync(first.RefreshToken);
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        var second = (await response.Content.ReadFromJsonAsync<TokenResponse>())!;

        Assert.NotEqual(first.RefreshToken, second.RefreshToken);
        Assert.Equal(HttpStatusCode.OK, (await _client.GetMeAsync(second.AccessToken)).StatusCode);

        // And the new token rotates again.
        Assert.Equal(HttpStatusCode.OK, (await _client.RefreshAsync(second.RefreshToken)).StatusCode);
    }

    [Fact]
    public async Task Refresh_ReusingARotatedToken_RevokesTheWholeSession()
    {
        var first = await _client.SignInAsync(_factory, "stolen@example.com");
        var second = (await (await _client.RefreshAsync(first.RefreshToken)).Content.ReadFromJsonAsync<TokenResponse>())!;

        // An attacker replays the old token.
        var replay = await _client.RefreshAsync(first.RefreshToken);
        Assert.Equal(HttpStatusCode.Unauthorized, replay.StatusCode);
        Assert.Equal("token_reused", await replay.ProblemCodeAsync());

        // The legitimate new token is now revoked too, and so is the access token.
        Assert.Equal(HttpStatusCode.Unauthorized, (await _client.RefreshAsync(second.RefreshToken)).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await _client.GetMeAsync(second.AccessToken)).StatusCode);

        await using var db = _factory.CreateDbContext();
        var session = await db.Sessions.SingleAsync();
        Assert.Equal("refresh_token_reuse", session.RevokeReason);
        Assert.True(await db.AuditEvents.AnyAsync(e => e.Action == "security.refresh_token_reuse"));
    }

    [Fact]
    public async Task Refresh_ParallelUseOfOneToken_OnlyOneSucceeds()
    {
        var tokens = await _client.SignInAsync(_factory, "parallel@example.com");

        var responses = await Task.WhenAll(Enumerable.Range(0, 5)
            .Select(_ => _factory.CreateClientFrom("203.0.113.20").RefreshAsync(tokens.RefreshToken)));

        Assert.Equal(1, responses.Count(r => r.StatusCode == HttpStatusCode.OK));
        Assert.Equal(4, responses.Count(r => r.StatusCode == HttpStatusCode.Unauthorized));
    }

    [Fact]
    public async Task Refresh_UnknownOrEmptyToken_IsRejected()
    {
        Assert.Equal(HttpStatusCode.Unauthorized, (await _client.RefreshAsync("does-not-exist")).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await _client.RefreshAsync("")).StatusCode);
    }

    [Fact]
    public async Task Refresh_ExpiredToken_IsRejected()
    {
        var tokens = await _client.SignInAsync(_factory, "old@example.com");
        _factory.Time.Advance(TimeSpan.FromDays(30) + TimeSpan.FromMinutes(1));
        Assert.Equal(HttpStatusCode.Unauthorized, (await _client.RefreshAsync(tokens.RefreshToken)).StatusCode);
    }

    [Fact]
    public async Task AccessToken_ExpiresAfterTenMinutes()
    {
        var tokens = await _client.SignInAsync(_factory, "short@example.com");
        Assert.Equal(HttpStatusCode.OK, (await _client.GetMeAsync(tokens.AccessToken)).StatusCode);

        _factory.Time.Advance(TimeSpan.FromMinutes(11));
        Assert.Equal(HttpStatusCode.Unauthorized, (await _client.GetMeAsync(tokens.AccessToken)).StatusCode);
    }

    [Fact]
    public async Task ProtectedEndpoints_RejectMissingOrTamperedTokens()
    {
        Assert.Equal(HttpStatusCode.Unauthorized, (await _client.GetAsync("/v1/me")).StatusCode);

        var tokens = await _client.SignInAsync(_factory, "tamper@example.com");
        var parts = tokens.AccessToken.Split('.');
        var tamperedPayload = parts[1][..^2] + (parts[1][^2] == 'A' ? "B" : "A") + parts[1][^1];
        var tampered = $"{parts[0]}.{tamperedPayload}.{parts[2]}";
        Assert.Equal(HttpStatusCode.Unauthorized, (await _client.GetMeAsync(tampered)).StatusCode);
    }

    [Fact]
    public async Task Logout_RevokesAccessAndRefreshTokens()
    {
        var tokens = await _client.SignInAsync(_factory, "bye@example.com");

        Assert.Equal(HttpStatusCode.NoContent, (await _client.LogoutAsync(tokens.AccessToken)).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await _client.GetMeAsync(tokens.AccessToken)).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await _client.RefreshAsync(tokens.RefreshToken)).StatusCode);
    }

    [Fact]
    public async Task Logout_OnlyAffectsThatSession()
    {
        var phone = await _client.SignInAsync(_factory, "two-devices@example.com");
        var tablet = await _client.SignInAsync(_factory, "two-devices@example.com");

        await _client.LogoutAsync(phone.AccessToken);

        Assert.Equal(HttpStatusCode.OK, (await _client.GetMeAsync(tablet.AccessToken)).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await _client.RefreshAsync(tablet.RefreshToken)).StatusCode);
    }

    [Fact]
    public async Task AuditLog_IsChained_AndTheDatabaseRejectsEdits()
    {
        var tokens = await _client.SignInAsync(_factory, "audit@example.com");
        await _client.RefreshAsync(tokens.RefreshToken);
        await _client.LogoutAsync(tokens.AccessToken);

        using (var scope = _factory.Services.CreateScope())
        {
            var audit = scope.ServiceProvider.GetRequiredService<AuditLog>();
            Assert.Null(await audit.VerifyChainAsync());
        }

        await using var db = _factory.CreateDbContext();
        var actions = await db.AuditEvents.OrderBy(e => e.Id).Select(e => e.Action).ToListAsync();
        Assert.Equal(["auth.email.code_sent", "user.created", "session.created", "session.logout"], actions);

        await Assert.ThrowsAnyAsync<Exception>(() =>
            db.Database.ExecuteSqlRawAsync("UPDATE audit.audit_events SET action = 'tampered'"));
        await Assert.ThrowsAnyAsync<Exception>(() =>
            db.Database.ExecuteSqlRawAsync("DELETE FROM audit.audit_events"));
    }

    [Fact]
    public async Task OpenApiDocument_DescribesTheAuthEndpoints()
    {
        var json = await _client.GetStringAsync("/openapi/v1.json");
        Assert.Contains("/v1/auth/email/start", json);
        Assert.Contains("/v1/auth/email/verify", json);
        Assert.Contains("/v1/auth/token/refresh", json);
        Assert.Contains("/v1/auth/logout", json);
    }
}
