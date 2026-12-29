using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Security.Cryptography;
using System.Text.Json;
using System.Text.Json.Nodes;
using Authentic.Api.Approvals;
using Authentic.Api.Auth;
using Authentic.Api.Data;
using Authentic.Api.Passkeys;
using Authentic.Api.Tests.Infrastructure;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;

namespace Authentic.Api.Tests;

/// <summary>Recovery codes: a single-use way back in for someone who lost every passkey.</summary>
public sealed class RecoveryCodeTests : IDisposable
{
    private readonly AuthenticApiFactory _factory = new();
    private readonly HttpClient _client;

    public RecoveryCodeTests() => _client = _factory.CreateClientFrom("203.0.113.31");

    public void Dispose() => _factory.Dispose();

    [Fact]
    public async Task ACode_SignsInOnce_AfterTheEmailCode()
    {
        var tokens = await EnrolAsync("lost@example.com");
        var codes = await CreateCodesAsync(tokens.AccessToken);
        Assert.Equal(10, codes.Distinct().Count());

        var response = await RecoverAsync(await TicketAsync("lost@example.com"), codes[0].ToLowerInvariant().Replace("-", " "));
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        var back = (await response.Content.ReadFromJsonAsync<TokenResponse>())!;
        Assert.True(back.PasskeySetupRequired);
        Assert.Equal(HttpStatusCode.OK, (await _client.GetMeAsync(back.AccessToken)).StatusCode);

        var status = await (await SendAsync(HttpMethod.Get, "/v1/recovery/codes", back.AccessToken)).Content.ReadFromJsonAsync<RecoveryCodesStatus>();
        Assert.Equal(9, status!.Remaining);
        Assert.Equal("recovery_code_failed", await (await RecoverAsync(await TicketAsync("lost@example.com"), codes[0])).ProblemCodeAsync());

        var log = await (await SendAsync(HttpMethod.Get, "/v1/me/activity", back.AccessToken)).Content.ReadFromJsonAsync<JsonElement>();
        var actions = log.EnumerateArray().Select(e => e.GetProperty("action").GetString()).ToList();
        Assert.Contains("auth.recovery.used", actions);
        Assert.Contains("recovery_codes.created", actions);
    }

    [Fact]
    public async Task ThreeWrongCodes_BurnTheTicket_EvenForTheRightCode()
    {
        var codes = await CreateCodesAsync((await EnrolAsync("guess@example.com")).AccessToken);
        var ticket = await TicketAsync("guess@example.com");
        Assert.Equal("recovery_code_failed", await (await RecoverAsync(ticket, "00000-00000")).ProblemCodeAsync());
        Assert.Equal("recovery_code_failed", await (await RecoverAsync(ticket, null)).ProblemCodeAsync());
        Assert.Equal(HttpStatusCode.TooManyRequests, (await RecoverAsync(ticket, "00000-00000")).StatusCode);
        Assert.Equal("passkey_ticket_expired", await (await RecoverAsync(ticket, codes[0])).ProblemCodeAsync());
        Assert.Equal(HttpStatusCode.OK, (await RecoverAsync(await TicketAsync("guess@example.com"), codes[0])).StatusCode);
    }

    [Fact]
    public async Task AnotherUsersCode_OrAnExpiredTicket_IsRefused()
    {
        var theirs = await CreateCodesAsync((await EnrolAsync("a@example.com")).AccessToken);
        var mine = await CreateCodesAsync((await EnrolAsync("b@example.com")).AccessToken);
        Assert.Equal("recovery_code_failed", await (await RecoverAsync(await TicketAsync("b@example.com"), theirs[0])).ProblemCodeAsync());

        var ticket = await TicketAsync("b@example.com");
        _factory.Time.Advance(TimeSpan.FromMinutes(6));
        Assert.Equal("passkey_ticket_expired", await (await RecoverAsync(ticket, mine[0])).ProblemCodeAsync());
    }

    [Fact]
    public async Task ANewSet_ReplacesTheOld_AndNeedsARecentSignIn()
    {
        var tokens = await EnrolAsync("again@example.com");
        var old = await CreateCodesAsync(tokens.AccessToken);
        var fresh = await CreateCodesAsync(tokens.AccessToken);
        Assert.Equal("recovery_code_failed", await (await RecoverAsync(await TicketAsync("again@example.com"), old[0])).ProblemCodeAsync());
        var back = await (await RecoverAsync(await TicketAsync("again@example.com"), fresh[0])).Content.ReadFromJsonAsync<TokenResponse>();

        _factory.Time.Advance(TimeSpan.FromMinutes(11));
        var refreshed = await (await _client.PostAsJsonAsync("/v1/auth/token/refresh", new { refreshToken = back!.RefreshToken }))
            .Content.ReadFromJsonAsync<TokenResponse>();
        Assert.Equal("step_up_required", await (await SendAsync(HttpMethod.Post, "/v1/recovery/codes", refreshed!.AccessToken)).ProblemCodeAsync());
        Assert.Equal(HttpStatusCode.Unauthorized, (await _client.PostAsync("/v1/recovery/codes", null)).StatusCode);
    }

    [Fact]
    public async Task Recovery_MakesPaymentsWait24Hours_OnTrustedPhonesToo()
    {
        var tokens = await EnrolAsync("payer@example.com");
        var codes = await CreateCodesAsync(tokens.AccessToken);
        using var key = ECDsa.Create(ECCurve.NamedCurves.nistP256);
        var p = key.ExportParameters(false);
        byte[] publicKey = [4, .. p.Q.X!, .. p.Q.Y!];
        var proof = key.SignData(System.Text.Encoding.UTF8.GetBytes(ApprovalRules.RegistrationPayload(publicKey)),
            HashAlgorithmName.SHA256, DSASignatureFormat.Rfc3279DerSequence);
        var body = new JsonObject
        {
            ["publicKey"] = Convert.ToBase64String(publicKey), ["name"] = "iPhone", ["signature"] = Convert.ToBase64String(proof),
        };
        Assert.Equal(HttpStatusCode.Created, (await SendAsync(HttpMethod.Post, "/v1/device-keys", tokens.AccessToken, body)).StatusCode);
        using (var scope = _factory.Services.CreateScope())
        {
            var db = scope.ServiceProvider.GetRequiredService<AuthenticDbContext>();
            var longAgo = _factory.Time.GetUtcNow().AddDays(-30);
            await db.DeviceKeys.ExecuteUpdateAsync(s => s.SetProperty(k => k.TrustedSince, longAgo));
        }

        var back = await (await RecoverAsync(await TicketAsync("payer@example.com"), codes[0])).Content.ReadFromJsonAsync<TokenResponse>();

        // The trusted phone waits, and signing it in again after the recovery doesn't bring its trust back.
        var rebound = await (await SendAsync(HttpMethod.Post, "/v1/device-keys", back!.AccessToken, body.DeepClone().AsObject()))
            .Content.ReadFromJsonAsync<DeviceKeyResponse>();
        Assert.Equal(_factory.Time.GetUtcNow().AddHours(24), rebound!.PaymentsAllowedFrom, TimeSpan.FromSeconds(5));
    }

    [Fact]
    public async Task OnlyHashesAreStored()
    {
        var codes = await CreateCodesAsync((await EnrolAsync("hash@example.com")).AccessToken);
        using var scope = _factory.Services.CreateScope();
        var stored = await scope.ServiceProvider.GetRequiredService<AuthenticDbContext>().RecoveryCodes.Select(c => c.CodeHash).ToListAsync();
        Assert.Equal(10, stored.Count);
        Assert.All(stored, h => Assert.Equal(64, h.Length));
        Assert.DoesNotContain(stored, h => codes.Any(c => h.Contains(c.Replace("-", ""), StringComparison.OrdinalIgnoreCase)));
    }

    [Theory]
    [InlineData("k7q4m-2xw9p", "K7Q4M2XW9P")]
    [InlineData(" O1L4M 2XW9P ", "0114M2XW9P")]
    [InlineData("K7Q4M-2XW9", null)]
    [InlineData("K7Q4M-2XW9U", null)]
    [InlineData(null, null)]
    public void Normalize_ForgivesTypingButNotWrongCodes(string? input, string? expected) =>
        Assert.Equal(expected, RecoveryCodeFormat.Normalize(input));

    // Helpers

    private async Task<TokenResponse> EnrolAsync(string email)
    {
        using var passkey = new SoftwarePasskey();
        var tokens = await _client.SignInAsync(_factory, email);
        var start = await (await SendAsync(HttpMethod.Post, "/v1/passkeys/register/options", tokens.AccessToken)).Content.ReadFromJsonAsync<JsonElement>();
        var response = await SendAsync(HttpMethod.Post, "/v1/passkeys/register", tokens.AccessToken, new JsonObject
        {
            ["ceremonyId"] = start.GetProperty("ceremonyId").GetString(), ["credential"] = passkey.Create(start.GetProperty("options")),
        });
        Assert.Equal(HttpStatusCode.Created, response.StatusCode);
        return tokens;
    }

    private async Task<string[]> CreateCodesAsync(string bearer)
    {
        var response = await SendAsync(HttpMethod.Post, "/v1/recovery/codes", bearer);
        Assert.Equal(HttpStatusCode.Created, response.StatusCode);
        return (await response.Content.ReadFromJsonAsync<RecoveryCodesCreated>())!.Codes;
    }

    private async Task<string> TicketAsync(string email)
    {
        _factory.Time.Advance(TimeSpan.FromMinutes(1)); // past the resend cooldown
        (await _client.StartAsync(email)).EnsureSuccessStatusCode();
        var body = await (await _client.VerifyAsync(email, _factory.Emails.LastCodeFor(email))).Content.ReadFromJsonAsync<JsonElement>();
        return body.GetProperty("ticket").GetString()!;
    }

    private Task<HttpResponseMessage> RecoverAsync(string ticket, string? code) =>
        _client.PostAsJsonAsync("/v1/auth/recovery", new { ticket, code });

    private async Task<HttpResponseMessage> SendAsync(HttpMethod method, string url, string bearer, JsonObject? body = null)
    {
        using var request = new HttpRequestMessage(method, url);
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", bearer);
        if (body is not null) request.Content = JsonContent.Create(body);
        return await _client.SendAsync(request);
    }
}
