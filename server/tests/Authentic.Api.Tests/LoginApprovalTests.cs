using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using Authentic.Api.Approvals;
using Authentic.Api.Auth;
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
        await TrustDeviceSinceAsync(device.Id, TimeSpan.FromDays(2)); // an established device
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

        var ok = await _client.SendAsync(AsUser(HttpMethod.Post, $"/v1/login-requests/{id}/approve", device.Bearer,
            new { deviceKeyId = device.Id, signature = Sign(device.Key, PayloadFrom(details, "approve")) }));
        Assert.Equal(HttpStatusCode.OK, ok.StatusCode);
        var again = await _client.SendAsync(AsUser(HttpMethod.Post, $"/v1/login-requests/{id}/approve", device.Bearer,
            new { deviceKeyId = device.Id, signature = Sign(device.Key, PayloadFrom(details, "approve")) }));
        Assert.Equal(HttpStatusCode.Conflict, again.StatusCode);

        // The service learns the approval came from its own app's button, not a QR scan.
        var paid = await (await _client.SendAsync(AsService(HttpMethod.Get, $"/v1/login-requests/{id}")))
            .Content.ReadFromJsonAsync<LoginRequestState>();
        Assert.Equal("app", paid!.Channel);
        Assert.Equal("app", paid.Result!.Channel);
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

    // ---------- Bank-grade device rules ----------

    private async Task TrustDeviceSinceAsync(Guid keyId, TimeSpan ago)
    {
        await using var db = _factory.CreateDbContext();
        var key = await db.DeviceKeys.FindAsync(keyId);
        key!.TrustedSince = _factory.Time.GetUtcNow() - ago;
        await db.SaveChangesAsync();
    }

    private Task<HttpResponseMessage> RegisterAsync(ECDsa key, string bearer)
    {
        var publicKey = X963(key);
        return _client.SendAsync(AsUser(HttpMethod.Post, "/v1/device-keys", bearer, new
        {
            publicKey = Convert.ToBase64String(publicKey), name = "iPhone",
            signature = Sign(key, ApprovalRules.RegistrationPayload(publicKey)),
        }));
    }

    private async Task<LoginRequestDetails> ClaimedPaymentAsync(Device device)
    {
        var created = await CreateAsync(new { channel = "app", returnUrl = "diro://authentic/return",
            transaction = new { amount = 950.00m, currency = "EUR", recipient = "NL02 RABO 0123 4567 89 · New payee" } });
        var (_, id, token, _) = ParseLink(created.Link);
        return (await (await ClaimAsync(device, id, token)).Content.ReadFromJsonAsync<LoginRequestDetails>())!;
    }

    private Task<HttpResponseMessage> ApproveAsync(Device device, LoginRequestDetails details) =>
        _client.SendAsync(AsUser(HttpMethod.Post, $"/v1/login-requests/{details.Id}/approve", device.Bearer,
            new { deviceKeyId = device.Id, signature = Sign(device.Key, PayloadFrom(details, "approve")) }));

    // ---------- Declined requests and service flags ----------

    private async Task<LoginRequestState> StateAsync(Guid id) =>
        (await (await _client.SendAsync(AsService(HttpMethod.Get, $"/v1/login-requests/{id}"))).Content.ReadFromJsonAsync<LoginRequestState>())!;

    private async Task<(Guid Id, LoginRequestDetails Details)> ClaimedLoginAsync(Device device)
    {
        var created = await CreateAsync();
        var (_, id, token, _) = ParseLink(created.Link);
        return (id, (await (await ClaimAsync(device, id, token)).Content.ReadFromJsonAsync<LoginRequestDetails>())!);
    }

    private Task<HttpResponseMessage> ReportAsync(Guid id, object body, string client = "diraco-web", string secret = AuthenticApiFactory.DiracoSecret) =>
        _client.SendAsync(AsService(HttpMethod.Post, $"/v1/login-requests/{id}/report", body, client, secret));

    [Fact]
    public async Task Declined_State_NamesWhoDeclined_WithTheSubjectAnApprovalGives()
    {
        var device = await SignedInDeviceAsync("decline@example.com");
        var (approvedId, approved) = await ClaimedLoginAsync(device);
        Assert.Equal(HttpStatusCode.OK, (await ApproveAsync(device, approved)).StatusCode);
        var subject = (await StateAsync(approvedId)).Result!.Subject;

        var (declinedId, declined) = await ClaimedLoginAsync(device);
        var reject = await _client.SendAsync(AsUser(HttpMethod.Post, $"/v1/login-requests/{declinedId}/reject", device.Bearer,
            new { deviceKeyId = device.Id, signature = Sign(device.Key, PayloadFrom(declined, "reject")) }));
        Assert.Equal(HttpStatusCode.OK, reject.StatusCode);
        var state = await StateAsync(declinedId);
        Assert.Equal("rejected", state.Status);
        Assert.Null(state.Result);
        Assert.Equal(subject, state.DecidedBy!.Subject);
        Assert.True(state.DecidedBy.Signed);

        // A request nobody answered names no one; an approval carries the subject in its result instead.
        var (openId, _) = await ClaimedLoginAsync(device);
        Assert.Null((await StateAsync(openId)).DecidedBy);
        Assert.Null((await StateAsync(approvedId)).DecidedBy);
    }

    [Fact]
    public async Task ServiceFlag_PausesPaymentApprovals_UntilTheServiceClearsIt()
    {
        var device = await SignedInDeviceAsync("flagged@example.com");
        await TrustDeviceSinceAsync(device.Id, TimeSpan.FromDays(2));
        var (loginId, login) = await ClaimedLoginAsync(device);

        var undecided = await ReportAsync(loginId, new { reason = "wireless_blocked" });
        Assert.Equal(HttpStatusCode.Conflict, undecided.StatusCode);
        Assert.Equal("login_request_undecided", await undecided.ProblemCodeAsync());
        Assert.Equal(HttpStatusCode.OK, (await ApproveAsync(device, login)).StatusCode);

        // Another service can't report this service's request, and needs its own credentials anyway.
        Assert.Equal(HttpStatusCode.NotFound, (await ReportAsync(loginId, new { reason = "wireless_blocked" }, "other-service", AuthenticApiFactory.OtherSecret)).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await ReportAsync(loginId, new { reason = "wireless_blocked" }, "diraco-web", "wrong-secret")).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await ReportAsync(loginId, new { reason = "Not A Reason!" })).StatusCode);

        var report = await ReportAsync(loginId, new { reason = "wireless_blocked", reference = "FC-20261216-ABCDE" });
        Assert.Equal(HttpStatusCode.OK, report.StatusCode);
        var flag = (await report.Content.ReadFromJsonAsync<ReportResponse>())!;
        Assert.Equal((await StateAsync(loginId)).Result!.Subject, flag.Subject);
        Assert.Equal(_factory.Time.GetUtcNow().AddDays(30), flag.ExpiresAt, TimeSpan.FromSeconds(5));

        // Logins still work; payments are paused, and the payment stays open so it can still be declined.
        var (_, login2) = await ClaimedLoginAsync(device);
        Assert.Equal(HttpStatusCode.OK, (await ApproveAsync(device, login2)).StatusCode);
        var payment = await ClaimedPaymentAsync(device);
        var blocked = await ApproveAsync(device, payment);
        Assert.Equal(HttpStatusCode.Forbidden, blocked.StatusCode);
        Assert.Equal("account_flagged", await blocked.ProblemCodeAsync());

        // The AUTHENTIC app can say why.
        var me = await (await _client.SendAsync(AsUser(HttpMethod.Get, "/v1/me", device.Bearer))).Content.ReadFromJsonAsync<MeResponse>();
        var shown = Assert.Single(me!.Flags!);
        Assert.Equal("wireless_blocked", shown.Reason);
        Assert.Equal("Arabic Diraco", shown.ClientName);

        // Another service's flag list is its own: clearing there changes nothing here.
        var otherClear = await _client.SendAsync(AsService(HttpMethod.Post, "/v1/flags/clear", new { subject = flag.Subject }, "other-service", AuthenticApiFactory.OtherSecret));
        Assert.Equal(0, (await otherClear.Content.ReadFromJsonAsync<ClearFlagsResponse>())!.Cleared);

        var clear = await _client.SendAsync(AsService(HttpMethod.Post, "/v1/flags/clear", new { subject = flag.Subject }));
        Assert.Equal(1, (await clear.Content.ReadFromJsonAsync<ClearFlagsResponse>())!.Cleared);
        Assert.Equal(HttpStatusCode.OK, (await ApproveAsync(device, payment)).StatusCode);
    }

    [Fact]
    public async Task ServiceFlag_EndsOnItsOwn_AndNeverLastsLongerThan30Days()
    {
        var device = await SignedInDeviceAsync("expiring-flag@example.com");
        await TrustDeviceSinceAsync(device.Id, TimeSpan.FromDays(2));
        var (loginId, login) = await ClaimedLoginAsync(device);
        Assert.Equal(HttpStatusCode.OK, (await ApproveAsync(device, login)).StatusCode);

        var shortFlag = await ReportAsync(loginId, new { reason = "wireless_blocked", until = _factory.Time.GetUtcNow().AddMinutes(5) });
        Assert.Equal(_factory.Time.GetUtcNow().AddMinutes(5), (await shortFlag.Content.ReadFromJsonAsync<ReportResponse>())!.ExpiresAt, TimeSpan.FromSeconds(1));
        var blocked = await ApproveAsync(device, await ClaimedPaymentAsync(device));
        Assert.Equal("account_flagged", await blocked.ProblemCodeAsync());

        // Once the end date passes, payments work again without anyone clearing it.
        _factory.Time.Advance(TimeSpan.FromMinutes(5) + TimeSpan.FromSeconds(1));
        Assert.Equal(HttpStatusCode.OK, (await ApproveAsync(device, await ClaimedPaymentAsync(device))).StatusCode);

        // A service can't ask for more than 30 days.
        var tooLong = await ReportAsync(loginId, new { reason = "wireless_blocked", until = _factory.Time.GetUtcNow().AddDays(90) });
        Assert.Equal(_factory.Time.GetUtcNow().AddDays(30), (await tooLong.Content.ReadFromJsonAsync<ReportResponse>())!.ExpiresAt, TimeSpan.FromSeconds(5));
        var past = await ReportAsync(loginId, new { reason = "wireless_blocked", until = _factory.Time.GetUtcNow().AddMinutes(-1) });
        Assert.Equal("invalid_until", await past.ProblemCodeAsync());
    }

    [Fact]
    public async Task NewDevice_CanApproveLogins_ButNotPayments_ForTheFirst24Hours()
    {
        var device = await SignedInDeviceAsync("fresh@example.com");

        var payment = await ClaimedPaymentAsync(device);
        var blocked = await ApproveAsync(device, payment);
        Assert.Equal(HttpStatusCode.Forbidden, blocked.StatusCode);
        Assert.Equal("device_too_new", await blocked.ProblemCodeAsync());
        // The payment wasn't approved, and the user can still say no.
        var state = await (await _client.SendAsync(AsService(HttpMethod.Get, $"/v1/login-requests/{payment.Id}")))
            .Content.ReadFromJsonAsync<LoginRequestState>();
        Assert.Equal("claimed", state!.Status);
        var reject = await _client.SendAsync(AsUser(HttpMethod.Post, $"/v1/login-requests/{payment.Id}/reject", device.Bearer,
            new { deviceKeyId = device.Id, signature = Sign(device.Key, PayloadFrom(payment, "reject")) }));
        Assert.Equal(HttpStatusCode.OK, reject.StatusCode);

        // A plain login works at once.
        var login = await CreateAsync();
        var (_, loginId, loginToken, _) = ParseLink(login.Link);
        var loginDetails = (await (await ClaimAsync(device, loginId, loginToken)).Content.ReadFromJsonAsync<LoginRequestDetails>())!;
        Assert.Equal(HttpStatusCode.OK, (await ApproveAsync(device, loginDetails)).StatusCode);

        // The key list tells the app when payments become possible.
        var keys = await (await _client.SendAsync(AsUser(HttpMethod.Get, "/v1/device-keys", device.Bearer)))
            .Content.ReadFromJsonAsync<DeviceKeyResponse[]>();
        var mine = Assert.Single(keys!);
        Assert.True(mine.ThisSession);
        Assert.Equal(_factory.Time.GetUtcNow().AddHours(24), mine.PaymentsAllowedFrom, TimeSpan.FromSeconds(5));

        // After 24 hours the same device can approve payments.
        await TrustDeviceSinceAsync(device.Id, TimeSpan.FromHours(24) + TimeSpan.FromMinutes(1));
        Assert.Equal(HttpStatusCode.OK, (await ApproveAsync(device, await ClaimedPaymentAsync(device))).StatusCode);
    }

    [Fact]
    public async Task Key_WorksOnlyInItsOwnSession_AndKeepsTrustAfterLogoutOnTheSamePhone()
    {
        var device = await SignedInDeviceAsync("relogin@example.com");
        await TrustDeviceSinceAsync(device.Id, TimeSpan.FromDays(10));

        // Log out, sign in again on the same iPhone: the old key id no longer works in the new session...
        await _client.SendAsync(AsUser(HttpMethod.Post, "/v1/auth/logout", device.Bearer));
        var again = await _client.SignInAsync(_factory, "relogin@example.com");
        var stale = device with { Bearer = again.AccessToken };
        var login = await CreateAsync();
        var (_, id, token, _) = ParseLink(login.Link);
        var details = (await (await ClaimAsync(stale, id, token)).Content.ReadFromJsonAsync<LoginRequestDetails>())!;
        var refused = await ApproveAsync(stale, details);
        Assert.Equal("unknown_device_key", await refused.ProblemCodeAsync());

        // ...until the app binds the SAME Secure Enclave key again: same id, trust kept, payments still fine.
        var rebound = await RegisterAsync(device.Key, again.AccessToken);
        Assert.Equal(HttpStatusCode.OK, rebound.StatusCode);
        var key = (await rebound.Content.ReadFromJsonAsync<DeviceKeyResponse>())!;
        Assert.Equal(device.Id, key.Id);
        Assert.True(key.PaymentsAllowedFrom < _factory.Time.GetUtcNow());
        Assert.Equal(HttpStatusCode.OK, (await ApproveAsync(stale, details)).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await ApproveAsync(stale, await ClaimedPaymentAsync(stale))).StatusCode);
    }

    [Fact]
    public async Task RemovedDevice_LosesItsKey_AndStartsOverIfItComesBack()
    {
        var phone = await SignedInDeviceAsync("lost@example.com");
        await TrustDeviceSinceAsync(phone.Id, TimeSpan.FromDays(30));
        var laptopOwner = await _client.SignInAsync(_factory, "lost@example.com");

        // The user removes the lost phone from another device.
        var me = await (await _client.SendAsync(AsUser(HttpMethod.Get, "/v1/me", phone.Bearer))).Content.ReadFromJsonAsync<JsonElement>();
        var phoneSession = me.GetProperty("sessionId").GetGuid();
        Assert.Equal(HttpStatusCode.NoContent,
            (await _client.SendAsync(AsUser(HttpMethod.Delete, $"/v1/sessions/{phoneSession}", laptopOwner.AccessToken))).StatusCode);
        var keys = await (await _client.SendAsync(AsUser(HttpMethod.Get, "/v1/device-keys", laptopOwner.AccessToken)))
            .Content.ReadFromJsonAsync<DeviceKeyResponse[]>();
        Assert.Empty(keys!);

        // If that phone is signed in again (e.g. found, or by a thief who got in), it is a NEW device for payments.
        var back = await _client.SignInAsync(_factory, "lost@example.com");
        var rebound = (await (await RegisterAsync(phone.Key, back.AccessToken)).Content.ReadFromJsonAsync<DeviceKeyResponse>())!;
        Assert.True(rebound.PaymentsAllowedFrom > _factory.Time.GetUtcNow().AddHours(23));
        var blocked = await ApproveAsync(phone with { Bearer = back.AccessToken }, await ClaimedPaymentAsync(phone with { Bearer = back.AccessToken }));
        Assert.Equal("device_too_new", await blocked.ProblemCodeAsync());
    }

    [Fact]
    public async Task Key_OfAnotherAccount_CannotBeRegistered_AndOneKeyPerSession()
    {
        var ana = await SignedInDeviceAsync("ana2@example.com");
        var bob = await _client.SignInAsync(_factory, "bob2@example.com");
        var taken = await RegisterAsync(ana.Key, bob.AccessToken);
        Assert.Equal(HttpStatusCode.Conflict, taken.StatusCode);
        Assert.Equal("device_key_exists", await taken.ProblemCodeAsync());

        // A second key in Ana's session replaces the first one.
        using var second = ECDsa.Create(ECCurve.NamedCurves.nistP256);
        Assert.Equal(HttpStatusCode.Created, (await RegisterAsync(second, ana.Bearer)).StatusCode);
        var keys = await (await _client.SendAsync(AsUser(HttpMethod.Get, "/v1/device-keys", ana.Bearer)))
            .Content.ReadFromJsonAsync<DeviceKeyResponse[]>();
        Assert.Single(keys!);
        Assert.NotEqual(ana.Id, keys![0].Id);
    }

    [Fact]
    public async Task ActiveKey_CannotBeUsedFromAnotherSessionOfTheSameUser()
    {
        // Defence in depth: even while the phone's key is active, a second session (e.g. a stolen
        // access token on another device) can't approve with it, not even with a valid signature.
        var phone = await SignedInDeviceAsync("two@example.com");
        var other = await _client.SignInAsync(_factory, "two@example.com");
        var intruder = phone with { Bearer = other.AccessToken };
        var login = await CreateAsync();
        var (_, id, token, _) = ParseLink(login.Link);
        var details = (await (await ClaimAsync(intruder, id, token)).Content.ReadFromJsonAsync<LoginRequestDetails>())!;
        var refused = await ApproveAsync(intruder, details);
        Assert.Equal("unknown_device_key", await refused.ProblemCodeAsync());
    }

    [Theory]
    [InlineData("diraco-pay-web", "Diraco Pay", "pay.diraco.com")]
    [InlineData("insure", "DIRACO Insure", "diraco.com")] // no domain of its own: the client's
    [InlineData(null, "Arabic Diraco", "diraco.com")]
    public async Task Platform_IsShownInTheApp_AndInTheSecurityLog(string? platform, string name, string domain)
    {
        var device = await SignedInDeviceAsync("platform@example.com");
        var created = await CreateAsync(new { channel = "qr", platform });
        var (_, id, token, _) = ParseLink(created.Link);
        var details = (await (await ClaimAsync(device, id, token)).Content.ReadFromJsonAsync<LoginRequestDetails>())!;
        Assert.Equal(name, details.ClientName);
        Assert.Equal(domain, details.ClientDomain);
        Assert.Equal("diraco-web", details.ClientId); // signed text and subject stay those of the client

        Assert.Equal(HttpStatusCode.OK, (await ApproveAsync(device, details)).StatusCode);
        var log = await (await _client.SendAsync(AsUser(HttpMethod.Get, "/v1/me/activity", device.Bearer)))
            .Content.ReadFromJsonAsync<ActivityResponse[]>();
        Assert.Equal(name, log!.Single(e => e.Action == "login.approved").Service);
    }

    [Fact]
    public async Task Platform_NotRegisteredForThisClient_IsRefused()
    {
        var unknown = await _client.SendAsync(AsService(HttpMethod.Post, "/v1/login-requests", new { platform = "my-bank" }));
        Assert.Equal(HttpStatusCode.BadRequest, unknown.StatusCode);
        Assert.Equal("unknown_platform", await unknown.ProblemCodeAsync());

        // Registered, but for another client.
        var foreign = await _client.SendAsync(AsService(HttpMethod.Post, "/v1/login-requests", new { platform = "insure" },
            "other-service", AuthenticApiFactory.OtherSecret));
        Assert.Equal("unknown_platform", await foreign.ProblemCodeAsync());
    }
}
