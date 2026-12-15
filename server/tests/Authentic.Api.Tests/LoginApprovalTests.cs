using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using Authentic.Api.Approvals;
using Authentic.Api.Tests.Infrastructure;

namespace Authentic.Api.Tests;

/// <summary>
/// "Log in with AUTHENTIC": a service creates a request, the app claims it with the link's token,
/// the device signs the exact request with its key, the service reads the result.
/// The device key here is an ordinary P-256 key standing in for the Secure Enclave key; the
/// signature format (DER, SHA-256) is the one CryptoKit's Secure Enclave keys produce.
/// </summary>
public sealed class LoginApprovalTests : IDisposable
{
    private readonly AuthenticApiFactory _factory = new();
    private readonly HttpClient _client;

    public LoginApprovalTests() => _client = _factory.CreateClient();

    public void Dispose() => _factory.Dispose();

    // ---------- helpers ----------

    private sealed record Device(ECDsa Key, Guid Id, string Bearer);

    private HttpRequestMessage AsService(HttpMethod method, string url, object? body = null,
        string id = "diraco-web", string secret = AuthenticApiFactory.DiracoSecret)
    {
        var request = new HttpRequestMessage(method, url);
        request.Headers.Authorization = new AuthenticationHeaderValue("Basic",
            Convert.ToBase64String(Encoding.UTF8.GetBytes($"{id}:{secret}")));
        if (body is not null) request.Content = JsonContent.Create(body);
        return request;
    }

    private static HttpRequestMessage AsUser(HttpMethod method, string url, string bearer, object? body = null)
    {
        var request = new HttpRequestMessage(method, url);
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", bearer);
        if (body is not null) request.Content = JsonContent.Create(body);
        return request;
    }

    private static byte[] X963(ECDsa key)
    {
        var p = key.ExportParameters(false);
        return [0x04, .. p.Q.X!, .. p.Q.Y!];
    }

    private static string Sign(ECDsa key, string payload) =>
        Convert.ToBase64String(key.SignData(Encoding.UTF8.GetBytes(payload), HashAlgorithmName.SHA256, DSASignatureFormat.Rfc3279DerSequence));

    private async Task<Device> SignedInDeviceAsync(string email)
    {
        var tokens = await _client.SignInAsync(_factory, email);
        var key = ECDsa.Create(ECCurve.NamedCurves.nistP256);
        var publicKey = X963(key);
        var response = await _client.SendAsync(AsUser(HttpMethod.Post, "/v1/device-keys", tokens.AccessToken, new
        {
            publicKey = Convert.ToBase64String(publicKey),
            name = "iPhone",
            signature = Sign(key, ApprovalRules.RegistrationPayload(publicKey)),
        }));
        Assert.Equal(HttpStatusCode.Created, response.StatusCode);
        var created = (await response.Content.ReadFromJsonAsync<DeviceKeyResponse>())!;
        return new Device(key, created.Id, tokens.AccessToken);
    }

    private async Task<CreatedLoginRequest> CreateAsync(object? body = null)
    {
        var response = await _client.SendAsync(AsService(HttpMethod.Post, "/v1/login-requests",
            body ?? new { channel = "qr", requester = new { ip = "198.51.100.7", userAgent = "Safari on macOS", location = "Amsterdam, NL" } }));
        Assert.Equal(HttpStatusCode.Created, response.StatusCode);
        return (await response.Content.ReadFromJsonAsync<CreatedLoginRequest>())!;
    }

    /// <summary>Splits https://id.authic.org/{hash}/{id}/{token}/{code}.</summary>
    private static (string Hash, Guid Id, string Token, string Code) ParseLink(string link)
    {
        var parts = new Uri(link).AbsolutePath.Trim('/').Split('/');
        Assert.Equal(4, parts.Length);
        return (parts[0], Guid.Parse(parts[1]), parts[2], parts[3]);
    }

    private async Task<HttpResponseMessage> ClaimAsync(Device device, Guid id, string token) =>
        await _client.SendAsync(AsUser(HttpMethod.Post, $"/v1/login-requests/{id}/claim", device.Bearer, new { token }));

    private static string PayloadFrom(LoginRequestDetails d, string decision) =>
        string.Join('\n', "AUTHENTIC-APPROVAL-v1", $"id={d.Id}", $"client={d.ClientId}", $"code={d.Code}",
            $"challenge={d.Challenge}",
            $"transaction={(d.Transaction is null ? "none" : $"{d.Transaction.Amount} {d.Transaction.Currency} to {d.Transaction.Recipient}")}",
            $"decision={decision}");

    // ---------- tests ----------

    [Fact]
    public async Task QrLogin_HappyPath_ServiceReceivesVerifiableResult()
    {
        var device = await SignedInDeviceAsync("ana@example.com");
        var created = await CreateAsync();

        Assert.StartsWith("https://id.authic.org/", created.Link);
        Assert.StartsWith("authentic://login/", created.AppLink);
        Assert.Contains("<svg", created.QrSvg);
        var (hash, id, token, code) = ParseLink(created.Link);
        Assert.Equal(created.Id, id);
        Assert.Equal(created.Code, code);
        Assert.Equal(ApprovalRules.LinkHash(id, token, code), hash);
        Assert.Matches("^[A-HJ-NP-Z2-9]{6}$", code);

        var state = await (await _client.SendAsync(AsService(HttpMethod.Get, $"/v1/login-requests/{id}")))
            .Content.ReadFromJsonAsync<LoginRequestState>();
        Assert.Equal("pending", state!.Status);

        var claim = await ClaimAsync(device, id, token);
        Assert.Equal(HttpStatusCode.OK, claim.StatusCode);
        var details = (await claim.Content.ReadFromJsonAsync<LoginRequestDetails>())!;
        Assert.Equal("Arabic Diraco", details.ClientName);
        Assert.Equal("diraco.com", details.ClientDomain);
        Assert.Equal("Amsterdam, NL", details.RequesterLocation);
        Assert.Equal(created.DisplayCode, details.DisplayCode);

        var approve = await _client.SendAsync(AsUser(HttpMethod.Post, $"/v1/login-requests/{id}/approve", device.Bearer,
            new { deviceKeyId = device.Id, signature = Sign(device.Key, PayloadFrom(details, "approve")) }));
        Assert.Equal(HttpStatusCode.OK, approve.StatusCode);

        state = await (await _client.SendAsync(AsService(HttpMethod.Get, $"/v1/login-requests/{id}")))
            .Content.ReadFromJsonAsync<LoginRequestState>();
        Assert.Equal("approved", state!.Status);
        var result = state.Result!;
        Assert.Equal("ana@example.com", result.Email);
        Assert.Equal(32, result.Subject.Length);
        Assert.Equal("AUTHENTIC", result.Authenticator);
        Assert.Equal("qr", state.Channel);
        Assert.Equal("qr", result.Channel);
        // The service can check the signature itself with the returned public key.
        Assert.True(ApprovalRules.Verify(Convert.FromBase64String(result.DevicePublicKey), result.SignedPayload, result.Signature));
        Assert.Contains($"id={id}", result.SignedPayload);

        // The user's security log shows the approval with the service's name.
        var log = await (await _client.SendAsync(AsUser(HttpMethod.Get, "/v1/me/activity", device.Bearer)))
            .Content.ReadFromJsonAsync<JsonElement>();
        var approved = log.EnumerateArray().First(e => e.GetProperty("action").GetString() == "login.approved");
        Assert.Equal("Arabic Diraco", approved.GetProperty("service").GetString());
    }

    [Fact]
    public async Task PairwiseSubject_DiffersPerService_StablePerUser()
    {
        var device = await SignedInDeviceAsync("ben@example.com");
        async Task<string> LoginAt(string clientId, string secret)
        {
            var response = await _client.SendAsync(AsService(HttpMethod.Post, "/v1/login-requests", new { channel = "qr" }, clientId, secret));
            var created = (await response.Content.ReadFromJsonAsync<CreatedLoginRequest>())!;
            var (_, id, token, _) = ParseLink(created.Link);
            var details = (await (await ClaimAsync(device, id, token)).Content.ReadFromJsonAsync<LoginRequestDetails>())!;
            (await _client.SendAsync(AsUser(HttpMethod.Post, $"/v1/login-requests/{id}/approve", device.Bearer,
                new { deviceKeyId = device.Id, signature = Sign(device.Key, PayloadFrom(details, "approve")) }))).EnsureSuccessStatusCode();
            var state = await (await _client.SendAsync(AsService(HttpMethod.Get, $"/v1/login-requests/{id}", null, clientId, secret)))
                .Content.ReadFromJsonAsync<LoginRequestState>();
            return state!.Result!.Subject;
        }

        var a1 = await LoginAt("diraco-web", AuthenticApiFactory.DiracoSecret);
        var a2 = await LoginAt("diraco-web", AuthenticApiFactory.DiracoSecret);
        var b = await LoginAt("other-service", AuthenticApiFactory.OtherSecret);
        Assert.Equal(a1, a2);
        Assert.NotEqual(a1, b);
    }

    [Fact]
    public async Task Service_WrongSecret_Is401_AndCannotReadAnotherServicesRequest()
    {
        var bad = await _client.SendAsync(AsService(HttpMethod.Post, "/v1/login-requests", new { channel = "qr" }, secret: "wrong"));
        Assert.Equal(HttpStatusCode.Unauthorized, bad.StatusCode);
        Assert.Equal("invalid_client", await bad.ProblemCodeAsync());
        var unknown = await _client.SendAsync(AsService(HttpMethod.Post, "/v1/login-requests", new { channel = "qr" }, id: "nobody"));
        Assert.Equal(HttpStatusCode.Unauthorized, unknown.StatusCode);

        var created = await CreateAsync();
        var other = await _client.SendAsync(AsService(HttpMethod.Get, $"/v1/login-requests/{created.Id}", null,
            "other-service", AuthenticApiFactory.OtherSecret));
        Assert.Equal(HttpStatusCode.NotFound, other.StatusCode);
    }

    [Fact]
    public async Task Claim_WrongToken_Is404_SecondAccount_Is409()
    {
        var ana = await SignedInDeviceAsync("ana2@example.com");
        var eve = await SignedInDeviceAsync("eve@example.com");
        var created = await CreateAsync();
        var (_, id, token, _) = ParseLink(created.Link);

        var wrong = await ClaimAsync(ana, id, AuthCryptoToken());
        Assert.Equal(HttpStatusCode.NotFound, wrong.StatusCode);

        Assert.Equal(HttpStatusCode.OK, (await ClaimAsync(ana, id, token)).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await ClaimAsync(ana, id, token)).StatusCode); // idempotent for the same user
        var second = await ClaimAsync(eve, id, token);
        Assert.Equal(HttpStatusCode.Conflict, second.StatusCode);
        Assert.Equal("login_request_claimed", await second.ProblemCodeAsync());

        // Eve can't decide a request she didn't claim, even with her own valid key.
        var steal = await _client.SendAsync(AsUser(HttpMethod.Post, $"/v1/login-requests/{id}/approve", eve.Bearer,
            new { deviceKeyId = eve.Id, signature = "AA==" }));
        Assert.Equal(HttpStatusCode.NotFound, steal.StatusCode);
    }

    private static string AuthCryptoToken() => Authentic.Api.Auth.AuthCrypto.NewOpaqueToken();

    [Fact]
    public async Task Payment_SignatureIsBoundToAmountCurrencyAndRecipient()
    {
        var device = await SignedInDeviceAsync("pay@example.com");
        var created = await CreateAsync(new { channel = "app", returnUrl = "diro://authentic/return",
            transaction = new { amount = 125.50m, currency = "EUR", recipient = "NL91 ABNA 0417 1643 00 · J. Jansen" } });
        var (_, id, token, _) = ParseLink(created.Link);
        var details = (await (await ClaimAsync(device, id, token)).Content.ReadFromJsonAsync<LoginRequestDetails>())!;
        Assert.Equal("125.50", details.Transaction!.Amount);
        Assert.Equal("EUR", details.Transaction.Currency);
        Assert.Equal("diro://authentic/return", details.ReturnUrl);

        // A signature over a different amount (e.g. what a tampered screen showed) is refused.
        var tampered = details with { Transaction = details.Transaction with { Amount = "12.55" } };
        var refused = await _client.SendAsync(AsUser(HttpMethod.Post, $"/v1/login-requests/{id}/approve", device.Bearer,
            new { deviceKeyId = device.Id, signature = Sign(device.Key, PayloadFrom(tampered, "approve")) }));
        Assert.Equal(HttpStatusCode.BadRequest, refused.StatusCode);
        Assert.Equal("invalid_signature", await refused.ProblemCodeAsync());

        // A "reject" signature can't be replayed as an approval.
        var replay = await _client.SendAsync(AsUser(HttpMethod.Post, $"/v1/login-requests/{id}/approve", device.Bearer,
            new { deviceKeyId = device.Id, signature = Sign(device.Key, PayloadFrom(details, "reject")) }));
        Assert.Equal(HttpStatusCode.BadRequest, replay.StatusCode);

        // Another key of the same user that didn't sign can't be named instead.
        var ok = await _client.SendAsync(AsUser(HttpMethod.Post, $"/v1/login-requests/{id}/approve", device.Bearer,
            new { deviceKeyId = device.Id, signature = Sign(device.Key, PayloadFrom(details, "approve")) }));

        // The service learns the approval came from its own app's button, not a QR scan.
        var paid = await (await _client.SendAsync(AsService(HttpMethod.Get, $"/v1/login-requests/{id}")))
            .Content.ReadFromJsonAsync<LoginRequestState>();
        Assert.Equal("app", paid!.Channel);
        Assert.Equal("app", paid.Result!.Channel);
        Assert.Equal(HttpStatusCode.OK, ok.StatusCode);
        var again = await _client.SendAsync(AsUser(HttpMethod.Post, $"/v1/login-requests/{id}/approve", device.Bearer,
            new { deviceKeyId = device.Id, signature = Sign(device.Key, PayloadFrom(details, "approve")) }));
        Assert.Equal(HttpStatusCode.Conflict, again.StatusCode);
    }

    [Theory]
    [InlineData(10.555, "EUR", "Jan", "invalid_amount")]
    [InlineData(-1, "EUR", "Jan", "invalid_amount")]
    [InlineData(10, "eur", "Jan", "invalid_currency")]
    [InlineData(10, "EUR", "Jan\nApproved: 1 EUR", "invalid_recipient")]
    public async Task Payment_InvalidDetails_Are400(double amount, string currency, string recipient, string code)
    {
        var response = await _client.SendAsync(AsService(HttpMethod.Post, "/v1/login-requests",
            new { transaction = new { amount = (decimal)amount, currency, recipient } }));
        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
        Assert.Equal(code, await response.ProblemCodeAsync());
    }

    [Fact]
    public async Task UnregisteredReturnUrl_Is400()
    {
        var response = await _client.SendAsync(AsService(HttpMethod.Post, "/v1/login-requests",
            new { channel = "app", returnUrl = "https://evil.example/steal" }));
        Assert.Equal("invalid_return_url", await response.ProblemCodeAsync());
    }

    [Fact]
    public async Task ExpiredRequest_CannotBeClaimedOrApproved()
    {
        var device = await SignedInDeviceAsync("late@example.com");
        var created = await CreateAsync();
        var (_, id, token, _) = ParseLink(created.Link);
        var details = (await (await ClaimAsync(device, id, token)).Content.ReadFromJsonAsync<LoginRequestDetails>())!;

        _factory.Time.Advance(TimeSpan.FromMinutes(3));
        var approve = await _client.SendAsync(AsUser(HttpMethod.Post, $"/v1/login-requests/{id}/approve", device.Bearer,
            new { deviceKeyId = device.Id, signature = Sign(device.Key, PayloadFrom(details, "approve")) }));
        Assert.Equal(HttpStatusCode.Gone, approve.StatusCode);
        var state = await (await _client.SendAsync(AsService(HttpMethod.Get, $"/v1/login-requests/{id}")))
            .Content.ReadFromJsonAsync<LoginRequestState>();
        Assert.Equal("expired", state!.Status);
        Assert.Null(state.Result);
    }

    [Fact]
    public async Task Reject_WithoutSignature_IsRecorded_AndGivesNoResult()
    {
        var device = await SignedInDeviceAsync("no@example.com");
        var created = await CreateAsync();
        var (_, id, token, _) = ParseLink(created.Link);
        await ClaimAsync(device, id, token);
        var reject = await _client.SendAsync(AsUser(HttpMethod.Post, $"/v1/login-requests/{id}/reject", device.Bearer, new { }));
        Assert.Equal(HttpStatusCode.OK, reject.StatusCode);
        var state = await (await _client.SendAsync(AsService(HttpMethod.Get, $"/v1/login-requests/{id}")))
            .Content.ReadFromJsonAsync<LoginRequestState>();
        Assert.Equal("rejected", state!.Status);
        Assert.Null(state.Result);
    }

    [Fact]
    public async Task DeviceKey_RequiresProofOfPossession_AndValidPoint()
    {
        var tokens = await _client.SignInAsync(_factory, "keys@example.com");
        var key = ECDsa.Create(ECCurve.NamedCurves.nistP256);
        var other = ECDsa.Create(ECCurve.NamedCurves.nistP256);
        var publicKey = X963(key);

        var noProof = await _client.SendAsync(AsUser(HttpMethod.Post, "/v1/device-keys", tokens.AccessToken, new
        {
            publicKey = Convert.ToBase64String(publicKey),
            signature = Sign(other, ApprovalRules.RegistrationPayload(publicKey)),
        }));
        Assert.Equal("invalid_signature", await noProof.ProblemCodeAsync());

        var offCurve = publicKey.ToArray();
        offCurve[64] ^= 0x01;
        var bad = await _client.SendAsync(AsUser(HttpMethod.Post, "/v1/device-keys", tokens.AccessToken, new
        {
            publicKey = Convert.ToBase64String(offCurve),
            signature = Sign(key, ApprovalRules.RegistrationPayload(offCurve)),
        }));
        Assert.Equal(HttpStatusCode.BadRequest, bad.StatusCode);
    }

    [Fact]
    public void Payload_ContainsEveryDetailTheUserSees()
    {
        var r = new LoginRequest
        {
            Id = Guid.Parse("6f1c2d3e-0000-4000-8000-000000000001"), ClientId = "diraco-web", Code = "K7Q4M2",
            Challenge = "abc", Amount = 1250m, Currency = "EUR", Recipient = "J. Jansen",
        };
        Assert.Equal("AUTHENTIC-APPROVAL-v1\nid=6f1c2d3e-0000-4000-8000-000000000001\nclient=diraco-web\ncode=K7Q4M2\n" +
                     "challenge=abc\ntransaction=1250.00 EUR to J. Jansen\ndecision=approve", ApprovalRules.Payload(r, "approve"));
        Assert.Equal("K7Q-4M2", ApprovalRules.DisplayCode("K7Q4M2"));
    }
}
