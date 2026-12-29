using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using System.Text.Json.Nodes;
using Authentic.Api.Auth;
using Authentic.Api.Tests.Infrastructure;

namespace Authentic.Api.Tests;

/// <summary>Email code, then passkey: the second sign-in factor, with a software authenticator.</summary>
public sealed class PasskeyTests : IDisposable
{
    private readonly AuthenticApiFactory _factory = new();
    private readonly HttpClient _client;

    public PasskeyTests() => _client = _factory.CreateClientFrom("203.0.113.30");

    public void Dispose() => _factory.Dispose();

    [Fact]
    public async Task NewAccount_GetsTokens_AndIsAskedToCreateAPasskey()
    {
        var tokens = await _client.SignInAsync(_factory, "first@example.com");
        Assert.True(tokens.PasskeySetupRequired);
        Assert.Equal(HttpStatusCode.OK, (await _client.GetMeAsync(tokens.AccessToken)).StatusCode);
    }

    [Fact]
    public async Task WithAPasskey_TheEmailCodeAloneGivesNoSession_ThePasskeyFinishesSignIn()
    {
        using var passkey = new SoftwarePasskey();
        await EnrolAsync("bank@example.com", passkey);

        var (ticket, options) = await EmailStepAsync("bank@example.com");
        var response = await AnswerAsync(ticket, passkey.Sign(options));

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        var tokens = (await response.Content.ReadFromJsonAsync<TokenResponse>())!;
        Assert.False(tokens.PasskeySetupRequired);
        Assert.Equal(HttpStatusCode.OK, (await _client.GetMeAsync(tokens.AccessToken)).StatusCode);

        // The ticket is single use.
        var again = await AnswerAsync(ticket, passkey.Sign(options));
        Assert.Equal("passkey_ticket_expired", await again.ProblemCodeAsync());
    }

    [Fact]
    public async Task AnUnknownPasskey_IsRefused_AndTheTicketBurnsAfterThreeTries()
    {
        using var passkey = new SoftwarePasskey();
        await EnrolAsync("guarded@example.com", passkey);
        using var stranger = new SoftwarePasskey();
        await EnrolAsync("stranger@example.com", stranger);

        var (ticket, options) = await EmailStepAsync("guarded@example.com");
        Assert.Equal("passkey_failed", await (await AnswerAsync(ticket, stranger.Sign(options))).ProblemCodeAsync());
        Assert.Equal("passkey_failed", await (await AnswerAsync(ticket, stranger.Sign(options))).ProblemCodeAsync());
        Assert.Equal("too_many_attempts", await (await AnswerAsync(ticket, stranger.Sign(options))).ProblemCodeAsync());

        // Burnt: even the right passkey can't use this ticket now.
        Assert.Equal("passkey_ticket_expired", await (await AnswerAsync(ticket, passkey.Sign(options))).ProblemCodeAsync());
    }

    [Fact]
    public async Task WithoutUserVerification_OrWithAReplayedCounter_SignInFails()
    {
        using var passkey = new SoftwarePasskey();
        await EnrolAsync("uv@example.com", passkey);

        var (ticket, options) = await EmailStepAsync("uv@example.com");
        Assert.Equal("passkey_failed", await (await AnswerAsync(ticket, passkey.Sign(options, userVerified: false))).ProblemCodeAsync());

        Assert.Equal(HttpStatusCode.OK, (await AnswerAsync(ticket, passkey.Sign(options))).StatusCode);

        // A cloned authenticator would repeat an old counter.
        var (ticket2, options2) = await EmailStepAsync("uv@example.com");
        passkey.Counter = 0;
        Assert.Equal("passkey_failed", await (await AnswerAsync(ticket2, passkey.Sign(options2))).ProblemCodeAsync());
    }

    [Fact]
    public async Task AnExpiredTicket_IsRefused()
    {
        using var passkey = new SoftwarePasskey();
        await EnrolAsync("slow@example.com", passkey);
        var (ticket, options) = await EmailStepAsync("slow@example.com");

        _factory.Time.Advance(TimeSpan.FromMinutes(6));

        Assert.Equal("passkey_ticket_expired", await (await AnswerAsync(ticket, passkey.Sign(options))).ProblemCodeAsync());
    }

    [Fact]
    public async Task Registration_FromAnotherOrigin_OrAnotherSession_IsRefused()
    {
        var tokens = await _client.SignInAsync(_factory, "phish@example.com");
        var (ceremony, options) = await RegistrationOptionsAsync(tokens.AccessToken);

        using var phishing = new SoftwarePasskey { Origin = "https://authic.org.evil.example" };
        var wrongOrigin = await SendAsync(HttpMethod.Post, "/v1/passkeys/register", tokens.AccessToken,
            new JsonObject { ["ceremonyId"] = ceremony, ["credential"] = phishing.Create(options) });
        Assert.Equal("passkey_invalid", await wrongOrigin.ProblemCodeAsync());

        // A ceremony started in one session can't be finished from another session of the same user.
        var (ceremony2, options2) = await RegistrationOptionsAsync(tokens.AccessToken);
        var other = await _client.SignInAsync(_factory, "phish@example.com");
        using var passkey = new SoftwarePasskey();
        var crossSession = await SendAsync(HttpMethod.Post, "/v1/passkeys/register", other.AccessToken,
            new JsonObject { ["ceremonyId"] = ceremony2, ["credential"] = passkey.Create(options2) });
        Assert.Equal("passkey_ceremony_expired", await crossSession.ProblemCodeAsync());
    }

    [Fact]
    public async Task TheLastPasskey_CannotBeRemoved()
    {
        using var first = new SoftwarePasskey();
        var tokens = await EnrolAsync("keys@example.com", first);

        var list = await (await SendAsync(HttpMethod.Get, "/v1/passkeys", tokens.AccessToken)).Content.ReadFromJsonAsync<JsonElement>();
        var firstId = list[0].GetProperty("id").GetString();
        Assert.Equal("last_passkey", await (await SendAsync(HttpMethod.Delete, $"/v1/passkeys/{firstId}", tokens.AccessToken)).ProblemCodeAsync());

        using var second = new SoftwarePasskey();
        var (ceremony, options) = await RegistrationOptionsAsync(tokens.AccessToken);
        var added = await SendAsync(HttpMethod.Post, "/v1/passkeys/register", tokens.AccessToken,
            new JsonObject { ["ceremonyId"] = ceremony, ["credential"] = second.Create(options), ["name"] = "iPad" });
        Assert.Equal(HttpStatusCode.Created, added.StatusCode);

        Assert.Equal(HttpStatusCode.NoContent, (await SendAsync(HttpMethod.Delete, $"/v1/passkeys/{firstId}", tokens.AccessToken)).StatusCode);

        // The owner sees both changes in their own security log.
        var log = await (await SendAsync(HttpMethod.Get, "/v1/me/activity", tokens.AccessToken)).Content.ReadFromJsonAsync<JsonElement>();
        var actions = log.EnumerateArray().Select(e => e.GetProperty("action").GetString()).ToList();
        Assert.Contains("passkey.created", actions);
        Assert.Contains("passkey.removed", actions);

        // The removed passkey no longer signs in; the remaining one does.
        var (ticket, signIn) = await EmailStepAsync("keys@example.com");
        Assert.Equal("passkey_failed", await (await AnswerAsync(ticket, first.Sign(signIn))).ProblemCodeAsync());
        Assert.Equal(HttpStatusCode.OK, (await AnswerAsync(ticket, second.Sign(signIn))).StatusCode);
    }

    [Fact]
    public async Task APasskeyRemovedWhileATicketIsOpen_CanNoLongerFinishThatSignIn()
    {
        using var lost = new SoftwarePasskey();
        var tokens = await EnrolAsync("stolen@example.com", lost);
        using var spare = new SoftwarePasskey();
        var (ceremony, options) = await RegistrationOptionsAsync(tokens.AccessToken);
        Assert.Equal(HttpStatusCode.Created, (await SendAsync(HttpMethod.Post, "/v1/passkeys/register", tokens.AccessToken,
            new JsonObject { ["ceremonyId"] = ceremony, ["credential"] = spare.Create(options) })).StatusCode);

        // The ticket lists both passkeys; then the owner removes the lost one.
        var (ticket, signIn) = await EmailStepAsync("stolen@example.com");
        var list = await (await SendAsync(HttpMethod.Get, "/v1/passkeys", tokens.AccessToken)).Content.ReadFromJsonAsync<JsonElement>();
        var lostId = list[0].GetProperty("id").GetString();
        Assert.Equal(HttpStatusCode.NoContent, (await SendAsync(HttpMethod.Delete, $"/v1/passkeys/{lostId}", tokens.AccessToken)).StatusCode);

        Assert.Equal("passkey_failed", await (await AnswerAsync(ticket, lost.Sign(signIn))).ProblemCodeAsync());
    }

    // Helpers

    private async Task<TokenResponse> EnrolAsync(string email, SoftwarePasskey passkey)
    {
        var tokens = await _client.SignInAsync(_factory, email);
        var (ceremony, options) = await RegistrationOptionsAsync(tokens.AccessToken);
        var response = await SendAsync(HttpMethod.Post, "/v1/passkeys/register", tokens.AccessToken,
            new JsonObject { ["ceremonyId"] = ceremony, ["credential"] = passkey.Create(options) });
        Assert.Equal(HttpStatusCode.Created, response.StatusCode);
        return tokens;
    }

    private async Task<(string Ceremony, JsonElement Options)> RegistrationOptionsAsync(string accessToken)
    {
        var body = await (await SendAsync(HttpMethod.Post, "/v1/passkeys/register/options", accessToken))
            .Content.ReadFromJsonAsync<JsonElement>();
        return (body.GetProperty("ceremonyId").GetString()!, body.GetProperty("options"));
    }

    private async Task<(string Ticket, JsonElement Options)> EmailStepAsync(string email)
    {
        (await _client.StartAsync(email)).EnsureSuccessStatusCode();
        var response = await _client.VerifyAsync(email, _factory.Emails.LastCodeFor(email));
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        var body = await response.Content.ReadFromJsonAsync<JsonElement>();
        Assert.Equal("passkey_required", body.GetProperty("status").GetString());
        Assert.False(body.TryGetProperty("accessToken", out _));
        return (body.GetProperty("ticket").GetString()!, body.GetProperty("options"));
    }

    private Task<HttpResponseMessage> AnswerAsync(string ticket, JsonObject credential) =>
        _client.PostAsJsonAsync("/v1/auth/passkey", new JsonObject { ["ticket"] = ticket, ["credential"] = credential });

    private async Task<HttpResponseMessage> SendAsync(HttpMethod method, string url, string accessToken, JsonObject? body = null)
    {
        using var request = new HttpRequestMessage(method, url);
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", accessToken);
        if (body is not null) request.Content = JsonContent.Create(body);
        return await _client.SendAsync(request);
    }
}
