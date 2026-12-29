using System.Data;
using System.Security.Claims;
using System.Security.Cryptography;
using Authentic.Api.Audit;
using Authentic.Api.Auth;
using Authentic.Api.Data;
using Authentic.Api.Users;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;

namespace Authentic.Api.Passkeys;

/// <summary>One single-use recovery code. Only its keyed hash is stored; a new set replaces the old one.</summary>
public sealed class RecoveryCode
{
    public Guid Id { get; set; }
    public Guid UserId { get; set; }
    public string CodeHash { get; set; } = "";
    public DateTimeOffset CreatedAt { get; set; }
    public DateTimeOffset? UsedAt { get; set; }
}

public sealed record RecoveryCodesStatus(int Remaining, DateTimeOffset? CreatedAt);
/// <summary>The codes in plain text. Returned once, never again.</summary>
public sealed record RecoveryCodesCreated(string[] Codes, DateTimeOffset CreatedAt);
public sealed record RecoverySignInRequest(Guid Ticket, string? Code);

/// <summary>"K7Q4M-2XW9P": 10 characters of Crockford base32 (50 random bits), without I, L, O and U.</summary>
public static class RecoveryCodeFormat
{
    public const int CodesPerSet = 10;
    private const int Length = 10;
    private const string Alphabet = "0123456789ABCDEFGHJKMNPQRSTVWXYZ";

    public static string Generate()
    {
        var c = RandomNumberGenerator.GetString(Alphabet, Length);
        return $"{c[..5]}-{c[5..]}";
    }

    /// <summary>Forgives lower case, spaces, dashes and look-alikes; null when it can't be a code.</summary>
    public static string? Normalize(string? input)
    {
        if (input is null || input.Length > 40) return null;
        var c = new string(input.ToUpperInvariant().Where(x => x != '-' && !char.IsWhiteSpace(x))
            .Select(x => x switch { 'O' => '0', 'I' or 'L' => '1', _ => x }).ToArray());
        return c.Length == Length && c.All(Alphabet.Contains) ? c : null;
    }

    /// <summary>Keyed with the server's pepper and bound to the user.</summary>
    public static string Hash(byte[] pepper, Guid userId, string normalized) =>
        AuthCrypto.Hmac(pepper, $"recovery|{userId:N}|{normalized}");
}

/// <summary>
/// For someone who lost every passkey: a recovery code takes the passkey's place once, after the email code.
/// Payments then wait as if every phone were new (<c>Approvals:NewDevicePaymentDelay</c>, 24 hours).
/// </summary>
public static class RecoveryEndpoints
{
    public static void MapRecoveryEndpoints(this IEndpointRouteBuilder app)
    {
        app.MapPost("/v1/auth/recovery", SignIn).WithTags("Authentication")
            .WithSummary("Second sign-in step without a passkey: a single-use recovery code")
            .Produces<TokenResponse>().ProducesProblem(401).ProducesProblem(403).ProducesProblem(410).ProducesProblem(429);

        var codes = app.MapGroup("/v1/recovery/codes").RequireAuthorization().WithTags("Passkeys");
        codes.MapGet("/", Status).WithSummary("How many recovery codes are left")
            .Produces<RecoveryCodesStatus>().ProducesProblem(401);
        codes.MapPost("/", Create).WithSummary("Create a new set of recovery codes; the old set stops working")
            .Produces<RecoveryCodesCreated>(201).ProducesProblem(401).ProducesProblem(403);
    }

    // POST /v1/auth/recovery
    private static async Task<IResult> SignIn(RecoverySignInRequest request, HttpContext http, AuthenticDbContext db,
        AuthKeys keys, IOptions<PasskeyOptions> passkeyOptions, IOptions<AuthOptions> authOptions, TokenService tokens,
        AuditLog audit, TimeProvider time, CancellationToken ct)
    {
        var now = time.GetUtcNow();
        var ip = http.Connection.RemoteIpAddress?.ToString();

        await using var tx = await db.Database.BeginTransactionAsync(IsolationLevel.ReadCommitted, ct);
        // The row lock serialises guesses. Passkey answers and recovery codes share one attempt limit.
        var ceremony = await PasskeyEndpoints.LockSignInTicketAsync(db, request.Ticket, now, ct);
        if (ceremony is null)
        {
            await tx.CommitAsync(ct);
            return PasskeyEndpoints.TicketExpired();
        }

        var used = 0;
        if (RecoveryCodeFormat.Normalize(request.Code) is { } code)
        {
            var hash = RecoveryCodeFormat.Hash(keys.OtpPepper, ceremony.UserId, code);
            // One atomic update, so a code can't be used twice through two tickets.
            used = await db.RecoveryCodes.Where(c => c.UserId == ceremony.UserId && c.CodeHash == hash && c.UsedAt == null)
                .ExecuteUpdateAsync(s => s.SetProperty(c => c.UsedAt, now), ct);
        }
        if (used == 0)
        {
            ceremony.Attempts++;
            var burnt = ceremony.Attempts >= passkeyOptions.Value.MaxAttemptsPerTicket;
            if (burnt) ceremony.ConsumedAt = now;
            await db.SaveChangesAsync(ct);
            await audit.AppendAsync("auth.recovery.failed", ceremony.UserId, ip: ip,
                details: new { attempts = ceremony.Attempts }, ct: ct);
            await tx.CommitAsync(ct);
            return burnt
                ? Problems.Of(429, "too_many_attempts", "Too many attempts. Start again with your email.")
                : Problems.Of(401, "recovery_code_failed", "That recovery code isn't right or was already used.");
        }

        ceremony.ConsumedAt = now;
        var user = await db.Users.FirstAsync(u => u.Id == ceremony.UserId, ct);
        if (user.Status != UserStatus.Active)
        {
            await db.SaveChangesAsync(ct);
            await audit.AppendAsync("auth.blocked_user_attempt", user.Id, ip: ip, ct: ct);
            await tx.CommitAsync(ct);
            return Problems.Of(403, "account_blocked", "This account is blocked. Contact support.");
        }

        // Every phone counts as new for payments, also signed-out ones that would keep their trust.
        await db.DeviceKeys.Where(k => k.UserId == user.Id)
            .ExecuteUpdateAsync(s => s.SetProperty(k => k.TrustedSince, now), ct);

        var (session, response) = AuthEndpoints.CreateSession(db, tokens, user.Id, http, now, authOptions.Value,
            passkeySetupRequired: true);
        await db.SaveChangesAsync(ct);
        var remaining = await db.RecoveryCodes.CountAsync(c => c.UserId == user.Id && c.UsedAt == null, ct);
        await audit.AppendAsync("auth.recovery.used", user.Id, session.Id, ip, new { remaining }, ct);
        await audit.AppendAsync("session.created", user.Id, session.Id, ip, ct: ct);
        await tx.CommitAsync(ct);
        return Results.Ok(response);
    }

    // GET /v1/recovery/codes
    private static async Task<IResult> Status(ClaimsPrincipal principal, AuthenticDbContext db, CancellationToken ct)
    {
        if (!AuthEndpoints.TryGetIds(principal, out var userId, out _)) return UserEndpoints.SignInAgain();
        var codes = await db.RecoveryCodes.AsNoTracking().Where(c => c.UserId == userId)
            .Select(c => new { c.CreatedAt, c.UsedAt }).ToListAsync(ct);
        return Results.Ok(new RecoveryCodesStatus(codes.Count(c => c.UsedAt is null), codes.FirstOrDefault()?.CreatedAt));
    }

    // POST /v1/recovery/codes. Step-up: an unlocked phone someone picked up must not hand out a way back in.
    private static async Task<IResult> Create(ClaimsPrincipal principal, HttpContext http, AuthenticDbContext db,
        AuthKeys keys, AuditLog audit, TimeProvider time, IOptions<UserDataOptions> options, CancellationToken ct)
    {
        if (!AuthEndpoints.TryGetIds(principal, out var userId, out var sessionId)) return UserEndpoints.SignInAgain();
        var now = time.GetUtcNow();
        var window = options.Value.StepUpWindow;
        if (!await UserEndpoints.IsRecentSignInAsync(db, sessionId, now, window, ct)) return UserEndpoints.StepUpRequired(window);

        var codes = new HashSet<string>();
        while (codes.Count < RecoveryCodeFormat.CodesPerSet) codes.Add(RecoveryCodeFormat.Generate());

        await using var tx = await db.Database.BeginTransactionAsync(ct);
        // Lock the user, so two requests at once can't leave two valid sets.
        await db.Database.ExecuteSqlInterpolatedAsync($"SELECT 1 FROM identity.users WHERE id = {userId} FOR UPDATE", ct);
        await db.RecoveryCodes.Where(c => c.UserId == userId).ExecuteDeleteAsync(ct);
        db.RecoveryCodes.AddRange(codes.Select(code => new RecoveryCode
        {
            Id = Guid.NewGuid(), UserId = userId, CreatedAt = now,
            CodeHash = RecoveryCodeFormat.Hash(keys.OtpPepper, userId, RecoveryCodeFormat.Normalize(code)!),
        }));
        await db.SaveChangesAsync(ct);
        await audit.AppendAsync("recovery_codes.created", userId, sessionId, http.Connection.RemoteIpAddress?.ToString(), ct: ct);
        await tx.CommitAsync(ct);
        http.Response.Headers.CacheControl = "no-store";
        return Results.Created("/v1/recovery/codes", new RecoveryCodesCreated([.. codes], now));
    }
}
