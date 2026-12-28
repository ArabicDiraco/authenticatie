using System.Net.Http.Headers;
using System.Security.Claims;
using System.Security.Cryptography;
using System.Text;
using Authentic.Api.Audit;
using Authentic.Api.Auth;
using Authentic.Api.Data;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;
using QRCoder;

namespace Authentic.Api.Approvals;

// Relying party (service) side
public sealed record RequesterInfo(string? Ip, string? UserAgent, string? Location);
public sealed record TransactionInfo(decimal? Amount, string? Currency, string? Recipient);
/// <param name="Platform">Which of the client's registered platforms the user is logging in to, for a sign-in
/// server shared by several apps. AUTHENTIC shows that platform's name.</param>
public sealed record CreateLoginRequestBody(string? Channel, string? ReturnUrl, RequesterInfo? Requester, TransactionInfo? Transaction,
    string? Platform = null);
public sealed record CreatedLoginRequest(Guid Id, string Link, string AppLink, string Code, string DisplayCode,
    DateTimeOffset ExpiresAt, string QrSvg);
/// <param name="Channel">How the user got to the approval: "qr" (scanned the QR code on a web page with
/// the AUTHENTIC app) or "app" (tapped "Log in with AUTHENTIC" inside a mobile app, such as Diro).</param>
public sealed record LoginResult(string Subject, string? Email, DateTimeOffset ApprovedAt, string Authenticator,
    string Channel, string DeviceName, string SignedPayload, string Signature, string DevicePublicKey);
/// <summary>Who declined a request: their pairwise subject for this client (the same one an approval gives).</summary>
/// <param name="Signed">Whether the decision was signed with the person's device key.</param>
public sealed record DecidedBy(string Subject, DateTimeOffset DecidedAt, bool Signed);
/// <param name="DecidedBy">Set when the request was declined, so the service can count it against that account.</param>
public sealed record LoginRequestState(Guid Id, string Status, string Channel, DateTimeOffset ExpiresAt, LoginResult? Result,
    DecidedBy? DecidedBy = null);
/// <param name="Reason">3 to 40 of a-z and _, for example <c>wireless_blocked</c>.</param>
/// <param name="Reference">The service's own reference, such as its fraud case number (at most 64 characters).</param>
/// <param name="Until">When the flag ends on its own; at most (and by default) 30 days from now.</param>
public sealed record ReportBody(string? Reason, string? Reference, DateTimeOffset? Until);
public sealed record ReportResponse(bool Flagged, string Subject, DateTimeOffset ExpiresAt);
public sealed record ClearFlagsBody(string? Subject);
public sealed record ClearFlagsResponse(int Cleared);

// App side
public sealed record ClaimBody(string? Token);
public sealed record TransactionDetails(string Amount, string Currency, string Recipient);
public sealed record LoginRequestDetails(string Id, string ClientId, string ClientName, string? ClientDomain, string Channel,
    string Code, string DisplayCode, string Challenge, DateTimeOffset CreatedAt, DateTimeOffset ExpiresAt,
    string? RequesterIp, string? RequesterUserAgent, string? RequesterLocation, TransactionDetails? Transaction,
    string? ReturnUrl, string Status);
public sealed record DecisionBody(Guid? DeviceKeyId, string? Signature);
public sealed record RegisterDeviceKeyBody(string? PublicKey, string? Name, string? Signature);
/// <param name="PaymentsAllowedFrom">When this device may start approving payments (new-device delay).</param>
public sealed record DeviceKeyResponse(Guid Id, string Name, DateTimeOffset CreatedAt, DateTimeOffset? LastUsedAt,
    DateTimeOffset PaymentsAllowedFrom, bool ThisSession);

/// <summary>
/// "Log in with AUTHENTIC" and payment approvals.
/// <list type="number">
/// <item>The service's backend creates a request (client id + secret) and shows the QR / opens the app link.</item>
/// <item>The AUTHENTIC app claims it with the link's one-time token and shows exactly what is asked.</item>
/// <item>The user approves with Face ID: the Secure Enclave signs the request's canonical payload.</item>
/// <item>The service polls the request and receives the result once approved.</item>
/// </list>
/// </summary>
public static class ApprovalEndpoints
{
    public static void MapApprovalEndpoints(this IEndpointRouteBuilder app)
    {
        var rp = app.MapGroup("/v1/login-requests").WithTags("Login with AUTHENTIC (services)");
        rp.MapPost("/", Create).Produces<CreatedLoginRequest>(201).ProducesProblem(400).ProducesProblem(401);
        rp.MapGet("/{id:guid}", State).Produces<LoginRequestState>().ProducesProblem(401).ProducesProblem(404);
        rp.MapPost("/{id:guid}/report", Report).Produces<ReportResponse>().ProducesProblem(400).ProducesProblem(401)
            .ProducesProblem(404).ProducesProblem(409);
        app.MapPost("/v1/flags/clear", ClearFlags).Produces<ClearFlagsResponse>().ProducesProblem(400).ProducesProblem(401)
            .WithTags("Login with AUTHENTIC (services)");

        var user = app.MapGroup("/v1/login-requests/{id:guid}").RequireAuthorization().WithTags("Login with AUTHENTIC (app)");
        user.MapPost("/claim", Claim).Produces<LoginRequestDetails>().ProducesProblem(404).ProducesProblem(409).ProducesProblem(410);
        user.MapPost("/approve", Approve).Produces<LoginRequestDetails>().ProducesProblem(400).ProducesProblem(403).ProducesProblem(409).ProducesProblem(410);
        user.MapPost("/reject", Reject).Produces<LoginRequestDetails>().ProducesProblem(409).ProducesProblem(410);

        var keys = app.MapGroup("/v1/device-keys").RequireAuthorization().WithTags("Login with AUTHENTIC (app)");
        keys.MapPost("/", RegisterKey).Produces<DeviceKeyResponse>(201).Produces<DeviceKeyResponse>(200).ProducesProblem(400).ProducesProblem(409);
        keys.MapGet("/", ListKeys).Produces<DeviceKeyResponse[]>();
        keys.MapDelete("/{keyId:guid}", RevokeKey).Produces(204).ProducesProblem(404);
    }

    // ---------- Services ----------

    /// <summary>HTTP Basic client_id:client_secret, compared against the configured SHA-256 in constant time.</summary>
    private static RelyingPartyOptions? AuthenticateClient(HttpContext http, ApprovalOptions options)
    {
        if (!AuthenticationHeaderValue.TryParse(http.Request.Headers.Authorization, out var header) ||
            !string.Equals(header.Scheme, "Basic", StringComparison.OrdinalIgnoreCase) || header.Parameter is null)
            return null;
        string decoded;
        try
        {
            decoded = Encoding.UTF8.GetString(Convert.FromBase64String(header.Parameter));
        }
        catch (FormatException)
        {
            return null;
        }
        var colon = decoded.IndexOf(':');
        if (colon <= 0) return null;
        var (id, secret) = (decoded[..colon], decoded[(colon + 1)..]);
        var client = options.Clients.FirstOrDefault(c => c.Id == id);
        // Hash even when the client is unknown, so timing doesn't reveal valid ids.
        var presented = AuthCrypto.Sha256Hex(secret);
        var expected = client?.SecretSha256.ToLowerInvariant() ?? new string('0', 64);
        return client is not null && expected.Length == 64 && AuthCrypto.HexEquals(presented, expected) ? client : null;
    }

    private static IResult ClientUnauthorized() =>
        Problems.Of(401, "invalid_client", "Unknown client or wrong client secret.");

    // POST /v1/login-requests
    private static async Task<IResult> Create(CreateLoginRequestBody body, HttpContext http, AuthenticDbContext db,
        IOptions<ApprovalOptions> options, TimeProvider time, CancellationToken ct)
    {
        var o = options.Value;
        var client = AuthenticateClient(http, o);
        if (client is null) return ClientUnauthorized();

        var channel = body.Channel?.Trim().ToLowerInvariant() ?? LoginChannel.Qr;
        if (!LoginChannel.All.Contains(channel))
            return Problems.Of(400, "invalid_channel", "Channel must be 'qr' or 'app'.");
        if (body.ReturnUrl is not null && !client.ReturnUrls.Contains(body.ReturnUrl))
            return Problems.Of(400, "invalid_return_url", "This return URL is not registered for the client.");
        // Refused, not ignored: falling back to the client's name would show the wrong platform.
        if (body.Platform is not null && !client.Platforms.Any(p => p.Id == body.Platform))
            return Problems.Of(400, "unknown_platform", "This platform is not registered for the client.");

        var r = body.Requester;
        if (!ApprovalRules.IsPlainText(r?.Ip, 64) || !ApprovalRules.IsPlainText(r?.UserAgent, 200) ||
            !ApprovalRules.IsPlainText(r?.Location, 100))
            return Problems.Of(400, "invalid_requester", "Requester details must be short plain text.");

        var t = body.Transaction;
        if (t is not null)
        {
            if (t.Amount is null or <= 0 || decimal.Round(t.Amount.Value, 2) != t.Amount.Value || t.Amount > 1_000_000_000m)
                return Problems.Of(400, "invalid_amount", "Amount must be positive with at most two decimals.");
            if (t.Currency is null || t.Currency.Length != 3 || !t.Currency.All(char.IsAsciiLetterUpper))
                return Problems.Of(400, "invalid_currency", "Currency must be an ISO 4217 code such as EUR.");
            if (string.IsNullOrWhiteSpace(t.Recipient) || !ApprovalRules.IsPlainText(t.Recipient, 140))
                return Problems.Of(400, "invalid_recipient", "Recipient must be plain text of at most 140 characters.");
        }

        var now = time.GetUtcNow();
        var token = AuthCrypto.NewOpaqueToken();
        var request = new LoginRequest
        {
            Id = Guid.NewGuid(),
            ClientId = client.Id,
            Platform = body.Platform,
            Channel = channel,
            ScanTokenHash = AuthCrypto.Sha256Hex(token),
            Code = ApprovalRules.NewCode(),
            Challenge = AuthCrypto.NewOpaqueToken(),
            Status = LoginStatus.Pending,
            CreatedAt = now,
            ExpiresAt = now + o.RequestLifetime,
            RequesterIp = r?.Ip,
            RequesterUserAgent = r?.UserAgent,
            RequesterLocation = r?.Location,
            Amount = t?.Amount,
            Currency = t?.Currency,
            Recipient = t?.Recipient?.Trim(),
            ReturnUrl = body.ReturnUrl,
        };
        db.LoginRequests.Add(request);
        await db.SaveChangesAsync(ct);

        var hash = ApprovalRules.LinkHash(request.Id, token, request.Code);
        var link = ApprovalRules.Link(o.LinkBase, hash, request.Id, token, request.Code);
        using var qrData = QRCodeGenerator.GenerateQrCode(link, QRCodeGenerator.ECCLevel.M);
        var svg = new SvgQRCode(qrData).GetGraphic(8, "#112E40", "#FFFFFF", drawQuietZones: true);

        return Results.Created($"/v1/login-requests/{request.Id}", new CreatedLoginRequest(request.Id, link,
            ApprovalRules.AppLink(o.AppScheme, hash, request.Id, token, request.Code),
            request.Code, ApprovalRules.DisplayCode(request.Code), request.ExpiresAt, svg));
    }

    // GET /v1/login-requests/{id}
    private static async Task<IResult> State(Guid id, HttpContext http, AuthenticDbContext db, AuthKeys keys,
        IOptions<ApprovalOptions> options, TimeProvider time, CancellationToken ct)
    {
        var client = AuthenticateClient(http, options.Value);
        if (client is null) return ClientUnauthorized();

        // Another client's request answers like a missing one.
        var request = await db.LoginRequests.AsNoTracking().FirstOrDefaultAsync(x => x.Id == id && x.ClientId == client.Id, ct);
        if (request is null) return Problems.Of(404, "login_request_not_found", "No such login request.");

        var status = EffectiveStatus(request, time.GetUtcNow());
        LoginResult? result = null;
        if (status == LoginStatus.Approved && request.UserId is { } userId && request.DeviceKeyId is { } keyId)
        {
            var email = await db.UserEmails.Where(e => e.UserId == userId && e.IsPrimary)
                .Select(e => e.EmailNormalized).FirstOrDefaultAsync(ct);
            var key = await db.DeviceKeys.AsNoTracking().FirstAsync(k => k.Id == keyId, ct);
            result = new LoginResult(ApprovalRules.PairwiseSubject(keys.OtpPepper, client.Id, userId), email,
                request.DecidedAt!.Value, "AUTHENTIC", request.Channel, key.Name, ApprovalRules.Payload(request, "approve"),
                request.Signature!, Convert.ToBase64String(key.PublicKey));
        }
        DecidedBy? decidedBy = null;
        if (status == LoginStatus.Rejected && request.UserId is { } rejectedBy && request.DecidedAt is { } decidedAt)
            decidedBy = new DecidedBy(ApprovalRules.PairwiseSubject(keys.OtpPepper, client.Id, rejectedBy), decidedAt, request.Signature is not null);
        return Results.Ok(new LoginRequestState(request.Id, status, request.Channel, request.ExpiresAt, result, decidedBy));
    }

    private static readonly System.Text.RegularExpressions.Regex FlagReason = new("^[a-z_]{3,40}$");
    private static readonly TimeSpan FlagMaxAge = TimeSpan.FromDays(30);

    /// <summary>
    /// POST /v1/login-requests/{id}/report — the service flags the account that approved or declined this request,
    /// after a security event on its side (for example: Wireless blocked after repeated failed pairings). While the
    /// flag is active that person can't approve payments for this service. Repeating it extends the end date.
    /// </summary>
    private static async Task<IResult> Report(Guid id, ReportBody body, HttpContext http, AuthenticDbContext db, AuthKeys keys,
        AuditLog audit, IOptions<ApprovalOptions> options, TimeProvider time, CancellationToken ct)
    {
        var client = AuthenticateClient(http, options.Value);
        if (client is null) return ClientUnauthorized();
        var reason = (body.Reason ?? "").Trim();
        if (!FlagReason.IsMatch(reason))
            return Problems.Of(400, "invalid_reason", "Give a reason of 3 to 40 lowercase letters or underscores.");
        var reference = string.IsNullOrWhiteSpace(body.Reference) ? null : body.Reference.Trim();
        if (reference is { Length: > 64 }) return Problems.Of(400, "invalid_reference", "The reference is at most 64 characters.");

        var request = await db.LoginRequests.AsNoTracking().FirstOrDefaultAsync(x => x.Id == id && x.ClientId == client.Id, ct);
        if (request is null) return Problems.Of(404, "login_request_not_found", "No such login request.");
        if (request.UserId is not { } userId || request.Status is not (LoginStatus.Approved or LoginStatus.Rejected))
            return Problems.Of(409, "login_request_undecided", "Only a request someone approved or declined can be reported.");

        var now = time.GetUtcNow();
        var until = body.Until is { } u && u < now + FlagMaxAge ? u : now + FlagMaxAge;
        if (until <= now) return Problems.Of(400, "invalid_until", "The end date must be in the future.");
        var subject = ApprovalRules.PairwiseSubject(keys.OtpPepper, client.Id, userId);
        await using var tx = await db.Database.BeginTransactionAsync(ct);
        var flag = await db.ClientFlags.FirstOrDefaultAsync(f => f.ClientId == client.Id && f.UserId == userId
            && f.ClearedAt == null && f.ExpiresAt > now, ct);
        if (flag is null)
        {
            flag = new ClientFlag
            {
                Id = Guid.NewGuid(), ClientId = client.Id, UserId = userId, Subject = subject, Reason = reason,
                Reference = reference, LoginRequestId = id, CreatedAt = now, ExpiresAt = until,
            };
            db.ClientFlags.Add(flag);
        }
        else if (until > flag.ExpiresAt)
        {
            flag.ExpiresAt = until;
        }
        await db.SaveChangesAsync(ct);
        await audit.AppendAsync("account.flagged_by_service", userId, null, http.Connection.RemoteIpAddress?.ToString(),
            new { clientId = client.Id, clientName = client.Name, reason, reference, requestId = id, expiresAt = flag.ExpiresAt }, ct);
        await tx.CommitAsync(ct);
        return Results.Ok(new ReportResponse(true, subject, flag.ExpiresAt));
    }

    /// <summary>POST /v1/flags/clear — the service lifts its flags on the account with this pairwise subject.</summary>
    private static async Task<IResult> ClearFlags(ClearFlagsBody body, HttpContext http, AuthenticDbContext db, AuditLog audit,
        IOptions<ApprovalOptions> options, TimeProvider time, CancellationToken ct)
    {
        var client = AuthenticateClient(http, options.Value);
        if (client is null) return ClientUnauthorized();
        var subject = (body.Subject ?? "").Trim();
        if (subject.Length is 0 or > 64) return Problems.Of(400, "invalid_subject", "Give the account's subject.");
        var now = time.GetUtcNow();
        await using var tx = await db.Database.BeginTransactionAsync(ct);
        var flags = await db.ClientFlags.Where(f => f.ClientId == client.Id && f.Subject == subject && f.ClearedAt == null)
            .ToListAsync(ct);
        foreach (var f in flags) f.ClearedAt = now;
        await db.SaveChangesAsync(ct);
        foreach (var userId in flags.Select(f => f.UserId).Distinct())
            await audit.AppendAsync("account.flag_cleared_by_service", userId, null, http.Connection.RemoteIpAddress?.ToString(),
                new { clientId = client.Id, clientName = client.Name, cleared = flags.Count }, ct);
        await tx.CommitAsync(ct);
        return Results.Ok(new ClearFlagsResponse(flags.Count));
    }

    /// <summary>Whether a service has flagged this account (payments for that service can't be approved).</summary>
    internal static Task<bool> IsFlaggedAsync(AuthenticDbContext db, string clientId, Guid userId, DateTimeOffset now, CancellationToken ct) =>
        db.ClientFlags.AnyAsync(f => f.ClientId == clientId && f.UserId == userId && f.ClearedAt == null && f.ExpiresAt > now, ct);

    private static string EffectiveStatus(LoginRequest r, DateTimeOffset now) =>
        r.Status is LoginStatus.Pending or LoginStatus.Claimed && now >= r.ExpiresAt ? LoginStatus.Expired : r.Status;

    // ---------- App ----------

    // POST /v1/login-requests/{id}/claim
    private static async Task<IResult> Claim(Guid id, ClaimBody body, ClaimsPrincipal principal, AuthenticDbContext db,
        IOptions<ApprovalOptions> options, TimeProvider time, CancellationToken ct)
    {
        if (!AuthEndpoints.TryGetIds(principal, out var userId, out _))
            return Problems.Of(401, "invalid_token", "Please sign in again.");

        var request = await db.LoginRequests.FirstOrDefaultAsync(x => x.Id == id, ct);
        // A wrong token answers like a missing request: the link is the only proof of having seen the QR.
        if (request is null || body.Token is null ||
            !AuthCrypto.HexEquals(AuthCrypto.Sha256Hex(body.Token), request.ScanTokenHash))
            return Problems.Of(404, "login_request_not_found", "This login request doesn't exist. Scan the code again.");

        var now = time.GetUtcNow();
        var status = EffectiveStatus(request, now);
        if (status == LoginStatus.Expired)
            return Problems.Of(410, "login_request_expired", "This request has expired. Start again on the other device.");
        if (request.UserId is { } owner && owner != userId)
            return Problems.Of(409, "login_request_claimed", "This request was already opened on another account.");
        if (status is LoginStatus.Approved or LoginStatus.Rejected && request.UserId == userId)
            return Results.Ok(Details(request, options.Value, status));
        if (status != LoginStatus.Pending && status != LoginStatus.Claimed)
            return Problems.Of(409, "login_request_decided", "This request was already answered.");

        if (status == LoginStatus.Pending)
        {
            // Conditional update: two phones scanning the same QR can't both claim it.
            var claimed = await db.LoginRequests
                .Where(x => x.Id == id && x.Status == LoginStatus.Pending && x.UserId == null)
                .ExecuteUpdateAsync(s => s.SetProperty(x => x.Status, LoginStatus.Claimed)
                    .SetProperty(x => x.UserId, userId).SetProperty(x => x.ClaimedAt, now), ct);
            if (claimed == 0)
                return Problems.Of(409, "login_request_claimed", "This request was already opened on another account.");
            request.Status = LoginStatus.Claimed;
            request.UserId = userId;
            request.ClaimedAt = now;
        }
        return Results.Ok(Details(request, options.Value, request.Status));
    }

    // POST /v1/login-requests/{id}/approve
    private static Task<IResult> Approve(Guid id, DecisionBody body, ClaimsPrincipal principal, HttpContext http,
        AuthenticDbContext db, AuditLog audit, IOptions<ApprovalOptions> options, TimeProvider time, CancellationToken ct) =>
        Decide(id, "approve", body, principal, http, db, audit, options.Value, time, ct);

    // POST /v1/login-requests/{id}/reject
    private static Task<IResult> Reject(Guid id, DecisionBody body, ClaimsPrincipal principal, HttpContext http,
        AuthenticDbContext db, AuditLog audit, IOptions<ApprovalOptions> options, TimeProvider time, CancellationToken ct) =>
        Decide(id, "reject", body, principal, http, db, audit, options.Value, time, ct);

    private static async Task<IResult> Decide(Guid id, string decision, DecisionBody body, ClaimsPrincipal principal,
        HttpContext http, AuthenticDbContext db, AuditLog audit, ApprovalOptions o, TimeProvider time, CancellationToken ct)
    {
        if (!AuthEndpoints.TryGetIds(principal, out var userId, out var sessionId))
            return Problems.Of(401, "invalid_token", "Please sign in again.");

        var now = time.GetUtcNow();
        await using var tx = await db.Database.BeginTransactionAsync(ct);
        var request = await db.LoginRequests.FirstOrDefaultAsync(x => x.Id == id && x.UserId == userId, ct);
        if (request is null) return Problems.Of(404, "login_request_not_found", "Open the request first.");
        var status = EffectiveStatus(request, now);
        if (status == LoginStatus.Expired)
            return Problems.Of(410, "login_request_expired", "This request has expired. Start again on the other device.");
        if (status != LoginStatus.Claimed)
            return Problems.Of(409, "login_request_decided", "This request was already answered.");

        DeviceKey? key = null;
        if (decision == "approve" || body.DeviceKeyId is not null)
        {
            // Approval always needs the Secure Enclave signature; a rejection may come without one.
            // The key must belong to THIS sign-in session: a removed or signed-out device can't approve.
            key = await db.DeviceKeys.FirstOrDefaultAsync(k => k.Id == body.DeviceKeyId && k.UserId == userId
                && k.SessionId == sessionId && k.RevokedAt == null, ct);
            if (key is null)
                return Problems.Of(400, "unknown_device_key", "This device isn't registered for approvals.");
            if (body.Signature is null || !ApprovalRules.Verify(key.PublicKey, ApprovalRules.Payload(request, decision), body.Signature))
                return Problems.Of(400, "invalid_signature", "The approval signature doesn't match this request.");
            var paymentsFrom = key.TrustedSince + o.NewDevicePaymentDelay;
            if (decision == "approve" && request.Amount is not null && now < paymentsFrom)
            {
                // Nothing changes except the audit trail; the request stays open so the user can still reject.
                await audit.AppendAsync("security.new_device_payment_blocked", userId, sessionId, http.Connection.RemoteIpAddress?.ToString(),
                    new { requestId = request.Id, clientId = request.ClientId, deviceKeyId = key.Id, paymentsFrom }, ct);
                await tx.CommitAsync(ct);
                return Problems.Of(403, "device_too_new",
                    $"For your safety, payments can't be approved from a newly added device until {paymentsFrom:yyyy-MM-dd HH:mm} UTC. Logins work right away.");
            }
            if (decision == "approve" && request.Amount is not null && await IsFlaggedAsync(db, request.ClientId, userId, now, ct))
            {
                // The service reported a security event on this account: no payment approvals until it has reviewed it.
                // The request stays open so the user can still decline it.
                await audit.AppendAsync("security.flagged_payment_blocked", userId, sessionId, http.Connection.RemoteIpAddress?.ToString(),
                    new { requestId = request.Id, clientId = request.ClientId }, ct);
                await tx.CommitAsync(ct);
                var flaggedBy = o.Clients.FirstOrDefault(c => c.Id == request.ClientId)?.Name ?? "This service";
                return Problems.Of(403, "account_flagged",
                    $"{flaggedBy} has paused payment approvals while its fraud team reviews a security alert on your account. They will contact you.");
            }
            key.LastUsedAt = now;
        }

        var newStatus = decision == "approve" ? LoginStatus.Approved : LoginStatus.Rejected;
        Guid? usedKeyId = key?.Id;
        var signature = key is null ? null : body.Signature;
        var updated = await db.LoginRequests
            .Where(x => x.Id == id && x.UserId == userId && x.Status == LoginStatus.Claimed)
            .ExecuteUpdateAsync(s => s.SetProperty(x => x.Status, newStatus).SetProperty(x => x.DecidedAt, (DateTimeOffset?)now)
                .SetProperty(x => x.DeviceKeyId, usedKeyId)
                .SetProperty(x => x.Signature, signature), ct);
        if (updated == 0) return Problems.Of(409, "login_request_decided", "This request was already answered.");
        await db.SaveChangesAsync(ct);

        await audit.AppendAsync(decision == "approve" ? "login.approved" : "login.rejected", userId, sessionId,
            http.Connection.RemoteIpAddress?.ToString(),
            new
            {
                requestId = request.Id,
                clientId = request.ClientId,
                clientName = ShownAs(request, o).Name,
                platform = request.Platform,
                channel = request.Channel,
                transaction = request.Amount is null ? null : $"{ApprovalRules.AmountString(request.Amount.Value)} {request.Currency} to {request.Recipient}",
            }, ct);
        await tx.CommitAsync(ct);

        request.Status = newStatus;
        request.DecidedAt = now;
        request.DeviceKeyId = usedKeyId;
        request.Signature = signature;
        return Results.Ok(Details(request, o, newStatus));
    }

    /// <summary>The name and domain the user sees: the platform's when the request names one, else the client's.</summary>
    private static (string Name, string? Domain) ShownAs(LoginRequest r, ApprovalOptions o)
    {
        var client = o.Clients.FirstOrDefault(c => c.Id == r.ClientId);
        var platform = r.Platform is null ? null : client?.Platforms.FirstOrDefault(p => p.Id == r.Platform);
        return (platform?.Name ?? client?.Name ?? r.ClientId, platform?.Domain ?? client?.Domain);
    }

    private static LoginRequestDetails Details(LoginRequest r, ApprovalOptions o, string status)
    {
        var (name, domain) = ShownAs(r, o);
        return new LoginRequestDetails(r.Id.ToString(), r.ClientId, name, domain, r.Channel,
            r.Code, ApprovalRules.DisplayCode(r.Code), r.Challenge, r.CreatedAt, r.ExpiresAt,
            r.RequesterIp, r.RequesterUserAgent, r.RequesterLocation,
            r.Amount is null ? null : new TransactionDetails(ApprovalRules.AmountString(r.Amount.Value), r.Currency!, r.Recipient!),
            r.ReturnUrl, status);
    }

    // ---------- Device keys ----------

    // POST /v1/device-keys
    private static async Task<IResult> RegisterKey(RegisterDeviceKeyBody body, ClaimsPrincipal principal, HttpContext http,
        AuthenticDbContext db, AuditLog audit, IOptions<ApprovalOptions> options, TimeProvider time, CancellationToken ct)
    {
        if (!AuthEndpoints.TryGetIds(principal, out var userId, out var sessionId))
            return Problems.Of(401, "invalid_token", "Please sign in again.");

        byte[] publicKey;
        try
        {
            publicKey = Convert.FromBase64String(body.PublicKey ?? "");
        }
        catch (FormatException)
        {
            return Problems.Of(400, "invalid_public_key", "Public key must be base64.");
        }
        using (var parsed = ApprovalRules.ImportPublicKey(publicKey))
        {
            if (parsed is null) return Problems.Of(400, "invalid_public_key", "Expected an uncompressed P-256 public key.");
        }
        if (body.Signature is null || !ApprovalRules.Verify(publicKey, ApprovalRules.RegistrationPayload(publicKey), body.Signature))
            return Problems.Of(400, "invalid_signature", "Prove possession of the key by signing the registration payload.");
        var name = string.IsNullOrWhiteSpace(body.Name) ? "iPhone" : body.Name.Trim();
        if (!ApprovalRules.IsPlainText(name, 64)) return Problems.Of(400, "invalid_name", "Name must be short plain text.");

        var now = time.GetUtcNow();
        var delay = options.Value.NewDevicePaymentDelay;
        await using var tx = await db.Database.BeginTransactionAsync(ct);
        var existing = await db.DeviceKeys.FirstOrDefaultAsync(k => k.PublicKey == publicKey, ct);
        if (existing is not null && existing.UserId != userId)
            return Problems.Of(409, "device_key_exists", "This key belongs to another account. Create a new one.");

        // One approval key per session: a previous key of this session steps aside.
        await db.DeviceKeys.Where(k => k.SessionId == sessionId && k.RevokedAt == null && k.PublicKey != publicKey)
            .ExecuteUpdateAsync(s => s.SetProperty(k => k.RevokedAt, now).SetProperty(k => k.RevokeReason, DeviceKeyRevocation.Replaced), ct);

        if (existing is not null)
        {
            // Same Secure Enclave key, same user (e.g. signed in again on the same iPhone): bind it to
            // this session. It keeps its trust only after a normal logout.
            var keepsTrust = existing.RevokedAt is null || DeviceKeyRevocation.KeepsTrust(existing.RevokeReason);
            existing.SessionId = sessionId;
            existing.RevokedAt = null;
            existing.RevokeReason = null;
            existing.Name = name;
            if (!keepsTrust) existing.TrustedSince = now;
            await db.SaveChangesAsync(ct);
            await audit.AppendAsync("device_key.rebound", userId, sessionId, http.Connection.RemoteIpAddress?.ToString(),
                new { deviceKeyId = existing.Id, name, keptTrust = keepsTrust }, ct);
            await tx.CommitAsync(ct);
            return Results.Ok(Response(existing, delay, sessionId));
        }

        var active = await db.DeviceKeys.CountAsync(k => k.UserId == userId && k.RevokedAt == null, ct);
        if (active >= options.Value.MaxDeviceKeysPerUser)
            return Problems.Of(409, "too_many_device_keys", "Remove an old device before adding another.");

        var key = new DeviceKey
        {
            Id = Guid.NewGuid(), UserId = userId, PublicKey = publicKey, Name = name, CreatedAt = now,
            TrustedSince = now, SessionId = sessionId,
        };
        db.DeviceKeys.Add(key);
        await db.SaveChangesAsync(ct);
        await audit.AppendAsync("device_key.registered", userId, sessionId, http.Connection.RemoteIpAddress?.ToString(),
            new { deviceKeyId = key.Id, name }, ct);
        await tx.CommitAsync(ct);
        return Results.Created($"/v1/device-keys/{key.Id}", Response(key, delay, sessionId));
    }

    private static DeviceKeyResponse Response(DeviceKey k, TimeSpan delay, Guid sessionId) =>
        new(k.Id, k.Name, k.CreatedAt, k.LastUsedAt, k.TrustedSince + delay, k.SessionId == sessionId);

    // GET /v1/device-keys
    private static async Task<IResult> ListKeys(ClaimsPrincipal principal, AuthenticDbContext db, IOptions<ApprovalOptions> options,
        CancellationToken ct)
    {
        if (!AuthEndpoints.TryGetIds(principal, out var userId, out var sessionId))
            return Problems.Of(401, "invalid_token", "Please sign in again.");
        var keys = await db.DeviceKeys.AsNoTracking().Where(k => k.UserId == userId && k.RevokedAt == null)
            .OrderBy(k => k.CreatedAt).ToListAsync(ct);
        return Results.Ok(keys.Select(k => Response(k, options.Value.NewDevicePaymentDelay, sessionId)));
    }

    /// <summary>Switches off the approval keys of a session that ended. Call inside the caller's transaction.</summary>
    public static Task<int> RevokeKeysOfSessionAsync(AuthenticDbContext db, Guid sessionId, string reason, DateTimeOffset now,
        CancellationToken ct) =>
        db.DeviceKeys.Where(k => k.SessionId == sessionId && k.RevokedAt == null)
            .ExecuteUpdateAsync(s => s.SetProperty(k => k.RevokedAt, now).SetProperty(k => k.RevokeReason, reason), ct);

    // DELETE /v1/device-keys/{keyId}
    private static async Task<IResult> RevokeKey(Guid keyId, ClaimsPrincipal principal, HttpContext http, AuthenticDbContext db,
        AuditLog audit, TimeProvider time, CancellationToken ct)
    {
        if (!AuthEndpoints.TryGetIds(principal, out var userId, out var sessionId))
            return Problems.Of(401, "invalid_token", "Please sign in again.");
        var now = time.GetUtcNow();
        await using var tx = await db.Database.BeginTransactionAsync(ct);
        var revoked = await db.DeviceKeys.Where(k => k.Id == keyId && k.UserId == userId && k.RevokedAt == null)
            .ExecuteUpdateAsync(s => s.SetProperty(k => k.RevokedAt, now).SetProperty(k => k.RevokeReason, DeviceKeyRevocation.Removed), ct);
        if (revoked == 0) return Problems.Of(404, "device_key_not_found", "No such device key.");
        await audit.AppendAsync("device_key.revoked", userId, sessionId, http.Connection.RemoteIpAddress?.ToString(),
            new { deviceKeyId = keyId }, ct);
        await tx.CommitAsync(ct);
        return Results.NoContent();
    }
}
