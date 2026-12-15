using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using Authentic.Api.Audit;
using Authentic.Api.Auth;
using Authentic.Api.Tests.Infrastructure;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;

namespace Authentic.Api.Tests;

/// <summary>Active sessions ("trusted devices"), revoking them, and the user's own security log.</summary>
public sealed class AccountSecurityTests : IDisposable
{
    private readonly AuthenticApiFactory _factory = new();
    private readonly HttpClient _client;

    public AccountSecurityTests() => _client = _factory.CreateClientFrom("203.0.113.40");

    public void Dispose() => _factory.Dispose();

    private async Task<HttpResponseMessage> SendAsync(HttpMethod method, string path, string accessToken)
    {
        using var request = new HttpRequestMessage(method, path);
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", accessToken);
        return await _client.SendAsync(request);
    }

    private async Task<List<SessionResponse>> SessionsAsync(string accessToken)
    {
        var response = await SendAsync(HttpMethod.Get, "/v1/sessions", accessToken);
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        return (await response.Content.ReadFromJsonAsync<List<SessionResponse>>())!;
    }

    [Fact]
    public async Task Sessions_ListsOnlyTheCallersActiveSessions_AndMarksTheCurrentOne()
    {
        var phone = await _client.SignInAsync(_factory, "devices@example.com");
        var tablet = await _client.SignInAsync(_factory, "devices@example.com");
        await _client.SignInAsync(_factory, "someone-else@example.com");

        var sessions = await SessionsAsync(phone.AccessToken);
        Assert.Equal(2, sessions.Count);
        Assert.Single(sessions, s => s.Current);

        // Logging out removes it from the list.
        await _client.LogoutAsync(tablet.AccessToken);
        Assert.Single(await SessionsAsync(phone.AccessToken));
    }

    [Fact]
    public async Task RevokeSession_EndsThatDevice_AndIsAudited()
    {
        var phone = await _client.SignInAsync(_factory, "revoke@example.com");
        var lost = await _client.SignInAsync(_factory, "revoke@example.com");
        var lostId = (await SessionsAsync(lost.AccessToken)).Single(s => s.Current).Id;

        var response = await SendAsync(HttpMethod.Delete, $"/v1/sessions/{lostId}", phone.AccessToken);
        Assert.Equal(HttpStatusCode.NoContent, response.StatusCode);

        // The revoked device can no longer call the API or refresh.
        Assert.Equal(HttpStatusCode.Unauthorized, (await _client.GetMeAsync(lost.AccessToken)).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await _client.RefreshAsync(lost.RefreshToken)).StatusCode);
        // The device that revoked it still works.
        Assert.Equal(HttpStatusCode.OK, (await _client.GetMeAsync(phone.AccessToken)).StatusCode);

        // Revoking twice is a 404.
        Assert.Equal(HttpStatusCode.NotFound,
            (await SendAsync(HttpMethod.Delete, $"/v1/sessions/{lostId}", phone.AccessToken)).StatusCode);

        await using var db = _factory.CreateDbContext();
        Assert.Equal("revoked_by_user", (await db.Sessions.SingleAsync(s => s.Id == lostId)).RevokeReason);
        Assert.True(await db.AuditEvents.AnyAsync(e => e.Action == "session.revoked"));
        using var scope = _factory.Services.CreateScope();
        Assert.Null(await scope.ServiceProvider.GetRequiredService<AuditLog>().VerifyChainAsync());
    }

    [Fact]
    public async Task RevokeSession_OfAnotherUser_Is404_AndChangesNothing()
    {
        var mallory = await _client.SignInAsync(_factory, "mallory@example.com");
        var victim = await _client.SignInAsync(_factory, "victim@example.com");
        var victimSession = (await SessionsAsync(victim.AccessToken)).Single().Id;

        var response = await SendAsync(HttpMethod.Delete, $"/v1/sessions/{victimSession}", mallory.AccessToken);
        Assert.Equal(HttpStatusCode.NotFound, response.StatusCode);
        Assert.Equal("session_not_found", await response.ProblemCodeAsync());
        Assert.Equal(HttpStatusCode.OK, (await _client.GetMeAsync(victim.AccessToken)).StatusCode);
    }

    [Fact]
    public async Task Activity_ShowsOnlyTheCallersEvents_NewestFirst()
    {
        var first = await _client.SignInAsync(_factory, "log@example.com");
        var second = await _client.SignInAsync(_factory, "log@example.com");
        await _client.LogoutAsync(first.AccessToken);
        await _client.SignInAsync(_factory, "other-log@example.com");

        var response = await SendAsync(HttpMethod.Get, "/v1/me/activity", second.AccessToken);
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        var events = (await response.Content.ReadFromJsonAsync<List<ActivityResponse>>())!;

        Assert.Equal(["session.logout", "session.created", "session.created"], events.Select(e => e.Action));
        Assert.True(events.Select(e => e.Id).SequenceEqual(events.Select(e => e.Id).OrderDescending()));
        Assert.Single(events, e => e.CurrentSession);
        // Internal events (code sent, rate limits) are never shown.
        Assert.DoesNotContain(events, e => e.Action.StartsWith("auth.email."));

        var limited = await SendAsync(HttpMethod.Get, "/v1/me/activity?limit=1", second.AccessToken);
        Assert.Single((await limited.Content.ReadFromJsonAsync<List<ActivityResponse>>())!);
    }

    [Theory]
    [InlineData("GET", "/v1/sessions")]
    [InlineData("DELETE", "/v1/sessions/7f1b3a52-0000-4000-8000-000000000000")]
    [InlineData("GET", "/v1/me/activity")]
    public async Task Endpoints_RequireAToken(string method, string path)
    {
        var response = await _client.SendAsync(new HttpRequestMessage(new HttpMethod(method), path));
        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
    }
}
