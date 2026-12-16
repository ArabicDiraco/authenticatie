using Authentic.Api.Passkeys;
using System.Text.Json;
using System.Data;
using System.Security.Claims;
using Authentic.Api.Audit;
using Authentic.Api.Data;
using Authentic.Api.Email;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;

namespace Authentic.Api.Auth;

public sealed record EmailStartRequest(string? Email, bool PreferEmailContact);
public sealed record EmailVerifyRequest(string? Email, string? Code);
public sealed record RefreshRequest(string? RefreshToken);
public sealed record TokenResponse(string AccessToken, string RefreshToken, int ExpiresIn, string TokenType = "Bearer",
    bool PasskeySetupRequired = false);
/// <summary>The email code was right and the account has a passkey: sign-in finishes at /v1/auth/passkey.</summary>
public sealed record PasskeyRequiredResponse(Guid Ticket, System.Text.Json.JsonElement Options, string Status = "passkey_required");
/// <param name="Flags">Services that paused payment approvals for this account while they review a security alert.</param>
public sealed record MeResponse(Guid UserId, string? Email, Guid SessionId, IReadOnlyList<MeFlag>? Flags = null);
public sealed record MeFlag(string ClientId, string ClientName, string Reason, DateTimeOffset Since, DateTimeOffset Until);

/// <summary>
/// Email one-time-code sign-in, token refresh with rotation, logout.
/// Error statuses match the iOS client: 400 invalid input or code, 401 invalid token,
/// 410 code expired, 429 rate limited / too many attempts.
/// </summary>
public static class AuthEndpoints
{
    public static void MapAuthEndpoints(this IEndpointRouteBuilder app)
    {
        var auth = app.MapGroup("/v1/auth").WithTags("Authentication");
        auth.MapPost("/email/start", StartEmail)
            .Produces(StatusCodes.Status202Accepted).ProducesProblem(400).ProducesProblem(429);
        auth.MapPost("/email/verify", VerifyEmail)
            .Produces<TokenResponse>().ProducesProblem(400).ProducesProblem(403).ProducesProblem(410).ProducesProblem(429);
        auth.MapPost("/token/refresh", Refresh)
            .Produces<TokenResponse>().ProducesProblem(400).ProducesProblem(401);
        auth.MapPost("/logout", Logout).RequireAuthorization()
            .Produces(StatusCodes.Status204NoContent).ProducesProblem(401);

        app.MapGet("/v1/me", Me).RequireAuthorization().WithTags("Identity")
            .Produces<MeResponse>().ProducesProblem(401);
    }

    // POST /v1/auth/email/start
    private static async Task<IResult> StartEmail(
        EmailStartRequest request, HttpContext http, AuthenticDbContext db, AuthKeys keys,
        IOptions<AuthOptions> options, IEmailSender email, AuditLog audit, TimeProvider time,
        ILoggerFactory loggers, CancellationToken ct)
    {
        var o = options.Value;
        var normalized = AuthCrypto.NormalizeEmail(request.Email);
        if (normalized is null)
            return Problems.Of(400, "invalid_email", "Enter a valid email address.");

        var now = time.GetUtcNow();
        var ip = ClientIp(http);
        var destinationHash = AuthCrypto.Hmac(keys.OtpPepper, AuthCrypto.DestinationKey(OtpChannel.Email, normalized));
        var hourAgo = now.AddHours(-1);

        await using var tx = await db.Database.BeginTransactionAsync(IsolationLevel.ReadCommitted, ct);

        var sentToDestination = await db.OtpChallenges.CountAsync(c => c.DestinationHash == destinationHash && c.CreatedAt > hourAgo, ct);
        var sentFromIp = ip is null ? 0 : await db.OtpChallenges.CountAsync(c => c.RequestIp == ip && c.CreatedAt > hourAgo, ct);
        if (sentToDestination >= o.MaxSendsPerDestinationPerHour || sentFromIp >= o.MaxSendsPerIpPerHour)
        {
            await audit.AppendAsync("auth.email.rate_limited", ip: ip, details: new { destinationHash }, ct: ct);
            await tx.CommitAsync(ct);
            http.Response.Headers.RetryAfter = "3600";
            return Problems.Of(429, "rate_limited", "Too many codes requested. Please try again later.");
        }

        // A new code replaces any earlier one.
        await db.OtpChallenges
            .Where(c => c.DestinationHash == destinationHash && c.ConsumedAt == null)
            .ExecuteUpdateAsync(s => s.SetProperty(c => c.ConsumedAt, now), ct);

        var code = AuthCrypto.GenerateNumericCode(o.CodeLength);
        db.OtpChallenges.Add(new OtpChallenge
        {
            Id = Guid.NewGuid(),
            Channel = OtpChannel.Email,
            DestinationHash = destinationHash,
            CodeHash = AuthCrypto.Hmac(keys.OtpPepper, AuthCrypto.CodeKey(OtpChannel.Email, normalized, code)),
            PrefersContact = request.PreferEmailContact,
            MaxAttempts = o.MaxAttemptsPerCode,
            CreatedAt = now,
            ExpiresAt = now.Add(o.CodeLifetime),
            RequestIp = ip,
        });
        await db.SaveChangesAsync(ct);
        await audit.AppendAsync("auth.email.code_sent", ip: ip, details: new { destinationHash }, ct: ct);
        await tx.CommitAsync(ct);

        try
        {
            await email.SendVerificationCodeAsync(normalized, code, o.CodeLifetime, ct);
        }
        catch (Exception ex)
        {
            loggers.CreateLogger("Auth").LogError(ex, "Sending the verification email failed.");
            return Problems.Of(503, "email_unavailable", "We couldn't send the email right now. Please try again.");
        }

        // Same response whether or not an account exists for this address.
        return Results.Accepted();
    }

    // POST /v1/auth/email/verify
    private static async Task<IResult> VerifyEmail(
        EmailVerifyRequest request, HttpContext http, AuthenticDbContext db, AuthKeys keys,
        IOptions<AuthOptions> options, TokenService tokens, AuditLog audit, PasskeyService passkeys, TimeProvider time,
        CancellationToken ct)
    {
        var o = options.Value;
        var normalized = AuthCrypto.NormalizeEmail(request.Email);
        if (normalized is null)
            return Problems.Of(400, "invalid_email", "Enter a valid email address.");
        if (!AuthCrypto.IsNumericCode(request.Code, o.CodeLength))
            return Problems.Of(400, "invalid_code", "That code isn't right.");

        var now = time.GetUtcNow();
        var ip = ClientIp(http);
        var destinationHash = AuthCrypto.Hmac(keys.OtpPepper, AuthCrypto.DestinationKey(OtpChannel.Email, normalized));

        await using var tx = await db.Database.BeginTransactionAsync(IsolationLevel.ReadCommitted, ct);

        // Row lock: parallel guesses are serialised, so the attempt limit can't be raced.
        var challenge = (await db.OtpChallenges
            .FromSqlInterpolated($"""
                SELECT * FROM auth.otp_challenges
                WHERE destination_hash = {destinationHash} AND consumed_at IS NULL
                ORDER BY created_at DESC LIMIT 1
                FOR UPDATE
                """)
            .ToListAsync(ct)).FirstOrDefault();

        if (challenge is null)
            return Problems.Of(410, "code_expired", "This code has expired. Request a new one.");

        if (challenge.ExpiresAt <= now)
        {
            challenge.ConsumedAt = now;
            await db.SaveChangesAsync(ct);
            await tx.CommitAsync(ct);
            return Problems.Of(410, "code_expired", "This code has expired. Request a new one.");
        }

        var expected = AuthCrypto.Hmac(keys.OtpPepper, AuthCrypto.CodeKey(OtpChannel.Email, normalized, request.Code!));
        if (!AuthCrypto.HexEquals(expected, challenge.CodeHash))
        {
            challenge.Attempts++;
            var lockedOut = challenge.Attempts >= challenge.MaxAttempts;
            if (lockedOut) challenge.ConsumedAt = now;
            await db.SaveChangesAsync(ct);
            await audit.AppendAsync(lockedOut ? "auth.email.locked_out" : "auth.email.wrong_code",
                ip: ip, details: new { destinationHash, attempts = challenge.Attempts }, ct: ct);
            await tx.CommitAsync(ct);
            return lockedOut
                ? Problems.Of(429, "too_many_attempts", "Too many attempts. Request a new code.")
                : Problems.Of(400, "invalid_code", "That code isn't right.");
        }

        challenge.ConsumedAt = now;

        var emailRow = await db.UserEmails.Include(e => e.User).FirstOrDefaultAsync(e => e.EmailNormalized == normalized, ct);
        var isNewUser = emailRow is null;
        if (emailRow is null)
        {
            var user = new User { Id = Guid.NewGuid(), CreatedAt = now };
            emailRow = new UserEmail
            {
                Id = Guid.NewGuid(), User = user, UserId = user.Id, EmailNormalized = normalized,
                IsPrimary = true, PrefersContact = challenge.PrefersContact, VerifiedAt = now, CreatedAt = now,
            };
            db.Users.Add(user);
            db.UserEmails.Add(emailRow);
        }
        else
        {
            emailRow.VerifiedAt ??= now;
            if (challenge.PrefersContact) emailRow.PrefersContact = true;
        }

        if (emailRow.User.Status != UserStatus.Active)
        {
            await db.SaveChangesAsync(ct);
            await audit.AppendAsync("auth.blocked_user_attempt", emailRow.UserId, ip: ip, ct: ct);
            await tx.CommitAsync(ct);
            return Problems.Of(403, "account_blocked", "This account is blocked. Contact support.");
        }

        // Second factor: an account with a passkey only gets a session after the passkey answers.
        if (!isNewUser && await db.Passkeys.AnyAsync(p => p.UserId == emailRow.UserId && p.RevokedAt == null, ct))
        {
            var ticket = await passkeys.CreateSignInCeremonyAsync(emailRow.UserId, ip, now, ct);
            await db.SaveChangesAsync(ct);
            await audit.AppendAsync("auth.email.verified", emailRow.UserId, ip: ip,
                details: new { next = "passkey" }, ct: ct);
            await tx.CommitAsync(ct);
            return Results.Ok(new PasskeyRequiredResponse(ticket.Id, JsonSerializer.Deserialize<JsonElement>(ticket.OptionsJson)));
        }

        var (session, response) = CreateSession(db, tokens, emailRow.UserId, http, now, o, passkeySetupRequired: true);
        await db.SaveChangesAsync(ct);

        await audit.AppendAsync(isNewUser ? "user.created" : "auth.email.verified", emailRow.UserId, session.Id, ip, ct: ct);
        await audit.AppendAsync("session.created", emailRow.UserId, session.Id, ip, ct: ct);
        await tx.CommitAsync(ct);

        return Results.Ok(response);
    }

    /// <summary>A new session with its first refresh token. The caller saves, audits and commits.</summary>
    internal static (Session Session, TokenResponse Response) CreateSession(AuthenticDbContext db, TokenService tokens,
        Guid userId, HttpContext http, DateTimeOffset now, AuthOptions o, bool passkeySetupRequired)
    {
        var session = new Session
        {
            Id = Guid.NewGuid(), UserId = userId, CreatedAt = now, LastSeenAt = now,
            Ip = ClientIp(http), UserAgent = Truncate(http.Request.Headers.UserAgent.ToString(), 512),
        };
        db.Sessions.Add(session);
        var refresh = NewRefreshToken(session.Id, Guid.NewGuid(), parentId: null, now, o);
        db.RefreshTokens.Add(refresh.Entity);
        return (session, new TokenResponse(tokens.CreateAccessToken(userId, session.Id), refresh.Token,
            (int)o.AccessTokenLifetime.TotalSeconds, PasskeySetupRequired: passkeySetupRequired));
    }

    // POST /v1/auth/token/refresh
    private static async Task<IResult> Refresh(
        RefreshRequest request, HttpContext http, AuthenticDbContext db, IOptions<AuthOptions> options,
        TokenService tokens, AuditLog audit, TimeProvider time, CancellationToken ct)
    {
        var o = options.Value;
        if (string.IsNullOrWhiteSpace(request.RefreshToken) || request.RefreshToken.Length > 128)
            return Problems.Of(400, "invalid_request", "A refresh token is required.");

        var now = time.GetUtcNow();
        var ip = ClientIp(http);
        var hash = AuthCrypto.Sha256Hex(request.RefreshToken);

        await using var tx = await db.Database.BeginTransactionAsync(IsolationLevel.ReadCommitted, ct);

        var token = (await db.RefreshTokens
            .FromSqlInterpolated($"SELECT * FROM auth.refresh_tokens WHERE token_hash = {hash} FOR UPDATE")
            .ToListAsync(ct)).FirstOrDefault();
        if (token is null)
            return Problems.Of(401, "invalid_token", "Please sign in again.");

        var session = await db.Sessions.FirstAsync(s => s.Id == token.SessionId, ct);

        if (token.UsedAt is not null)
        {
            // Reuse of a rotated token: assume theft. Revoke the whole family and the session.
            await db.RefreshTokens.Where(t => t.FamilyId == token.FamilyId && t.RevokedAt == null)
                .ExecuteUpdateAsync(s => s.SetProperty(t => t.RevokedAt, now), ct);
            if (session.RevokedAt is null)
            {
                session.RevokedAt = now;
                session.RevokeReason = "refresh_token_reuse";
            }
            // Possible token theft: this session's approval key stops too, and loses its trust.
            await Approvals.ApprovalEndpoints.RevokeKeysOfSessionAsync(db, session.Id, Approvals.DeviceKeyRevocation.RefreshTokenReuse, now, ct);
            await db.SaveChangesAsync(ct);
            await audit.AppendAsync("security.refresh_token_reuse", session.UserId, session.Id, ip,
                new { familyId = token.FamilyId }, ct);
            await tx.CommitAsync(ct);
            return Problems.Of(401, "token_reused", "For your security you have been signed out. Please sign in again.");
        }

        if (token.RevokedAt is not null || session.RevokedAt is not null || token.ExpiresAt <= now)
            return Problems.Of(401, "invalid_token", "Please sign in again.");

        var user = await db.Users.FirstAsync(u => u.Id == session.UserId, ct);
        if (user.Status != UserStatus.Active)
            return Problems.Of(401, "invalid_token", "Please sign in again.");

        token.UsedAt = now;
        session.LastSeenAt = now;
        var next = NewRefreshToken(session.Id, token.FamilyId, token.Id, now, o);
        db.RefreshTokens.Add(next.Entity);
        await db.SaveChangesAsync(ct);
        await tx.CommitAsync(ct);

        return Results.Ok(new TokenResponse(tokens.CreateAccessToken(session.UserId, session.Id), next.Token,
            (int)o.AccessTokenLifetime.TotalSeconds));
    }

    // POST /v1/auth/logout
    private static async Task<IResult> Logout(ClaimsPrincipal principal, HttpContext http, AuthenticDbContext db,
        AuditLog audit, TimeProvider time, CancellationToken ct)
    {
        if (!TryGetIds(principal, out var userId, out var sessionId))
            return Problems.Of(401, "invalid_token", "Please sign in again.");

        var now = time.GetUtcNow();
        await using var tx = await db.Database.BeginTransactionAsync(ct);
        await db.Sessions.Where(s => s.Id == sessionId && s.RevokedAt == null)
            .ExecuteUpdateAsync(s => s.SetProperty(x => x.RevokedAt, now).SetProperty(x => x.RevokeReason, "logout"), ct);
        await db.RefreshTokens.Where(t => t.SessionId == sessionId && t.RevokedAt == null)
            .ExecuteUpdateAsync(s => s.SetProperty(t => t.RevokedAt, now), ct);
        await Approvals.ApprovalEndpoints.RevokeKeysOfSessionAsync(db, sessionId, Approvals.DeviceKeyRevocation.Logout, now, ct);
        await audit.AppendAsync("session.logout", userId, sessionId, ClientIp(http), ct: ct);
        await tx.CommitAsync(ct);
        return Results.NoContent();
    }

    // GET /v1/me
    private static async Task<IResult> Me(ClaimsPrincipal principal, AuthenticDbContext db,
        Microsoft.Extensions.Options.IOptions<Approvals.ApprovalOptions> approvals, TimeProvider time, CancellationToken ct)
    {
        if (!TryGetIds(principal, out var userId, out var sessionId))
            return Problems.Of(401, "invalid_token", "Please sign in again.");
        var email = await db.UserEmails.Where(e => e.UserId == userId && e.IsPrimary)
            .Select(e => e.EmailNormalized).FirstOrDefaultAsync(ct);
        var now = time.GetUtcNow();
        var flags = (await db.ClientFlags.AsNoTracking()
                .Where(f => f.UserId == userId && f.ClearedAt == null && f.ExpiresAt > now)
                .ToListAsync(ct))
            .Select(f => new MeFlag(f.ClientId, approvals.Value.Clients.FirstOrDefault(c => c.Id == f.ClientId)?.Name ?? f.ClientId,
                f.Reason, f.CreatedAt, f.ExpiresAt))
            .ToList();
        return Results.Ok(new MeResponse(userId, email, sessionId, flags));
    }

    internal static bool TryGetIds(ClaimsPrincipal principal, out Guid userId, out Guid sessionId)
    {
        sessionId = Guid.Empty;
        return Guid.TryParse(principal.FindFirstValue("sub") ?? principal.FindFirstValue(ClaimTypes.NameIdentifier), out userId)
               & Guid.TryParse(principal.FindFirstValue("sid"), out sessionId);
    }

    private static (RefreshToken Entity, string Token) NewRefreshToken(Guid sessionId, Guid familyId, Guid? parentId,
        DateTimeOffset now, AuthOptions o)
    {
        var token = AuthCrypto.NewOpaqueToken();
        return (new RefreshToken
        {
            Id = Guid.NewGuid(), SessionId = sessionId, FamilyId = familyId, ParentId = parentId,
            TokenHash = AuthCrypto.Sha256Hex(token), CreatedAt = now, ExpiresAt = now.Add(o.RefreshTokenLifetime),
        }, token);
    }

    private static string? ClientIp(HttpContext http) => http.Connection.RemoteIpAddress?.ToString();

    private static string? Truncate(string? value, int max) =>
        string.IsNullOrEmpty(value) ? null : value.Length <= max ? value : value[..max];
}

/// <summary>RFC 9457 problem details with a stable machine-readable <c>code</c>. Never includes internals.</summary>
public static class Problems
{
    public static IResult Of(int status, string code, string detail) =>
        Results.Problem(statusCode: status, title: code.Replace('_', ' '), detail: detail,
            extensions: new Dictionary<string, object?> { ["code"] = code });
}
