using System.Data;
using System.Security.Claims;
using System.Text.Json;
using Authentic.Api.Audit;
using Authentic.Api.Auth;
using Authentic.Api.Data;
using Fido2NetLib;
using Fido2NetLib.Objects;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;

namespace Authentic.Api.Passkeys;

public sealed record PasskeySignInRequest(Guid Ticket, AuthenticatorAssertionRawResponse? Credential);
public sealed record PasskeyRegistrationOptionsResponse(Guid CeremonyId, JsonElement Options);
public sealed record PasskeyRegisterRequest(Guid CeremonyId, AuthenticatorAttestationRawResponse? Credential, string? Name);
public sealed record PasskeyResponse(Guid Id, string Name, DateTimeOffset CreatedAt, DateTimeOffset? LastUsedAt, bool IsSynced);

/// <summary>Creates WebAuthn options and ceremonies. Verification happens in the endpoints.</summary>
public sealed class PasskeyService(AuthenticDbContext db, IFido2 fido2, IOptions<PasskeyOptions> options)
{
    /// <summary>Sign-in ceremony for a user whose email code was just accepted. The caller saves and commits.</summary>
    public async Task<PasskeyCeremony> CreateSignInCeremonyAsync(Guid userId, string? ip, DateTimeOffset now, CancellationToken ct)
    {
        var allowed = await db.Passkeys.Where(p => p.UserId == userId && p.RevokedAt == null)
            .Select(p => p.CredentialId).ToListAsync(ct);
        var assertion = fido2.GetAssertionOptions(new GetAssertionOptionsParams
        {
            AllowedCredentials = allowed.Select(id => new PublicKeyCredentialDescriptor(id)).ToList(),
            UserVerification = UserVerificationRequirement.Required,
        });
        var ceremony = new PasskeyCeremony
        {
            Id = Guid.NewGuid(), Kind = PasskeyCeremonyKind.SignIn, UserId = userId, OptionsJson = assertion.ToJson(),
            CreatedAt = now, ExpiresAt = now.Add(options.Value.CeremonyLifetime), Ip = ip,
        };
        db.PasskeyCeremonies.Add(ceremony);
        return ceremony;
    }
}

public static class PasskeyEndpoints
{
    public static void MapPasskeyEndpoints(this IEndpointRouteBuilder app)
    {
        app.MapPost("/v1/auth/passkey", SignIn).WithTags("Authentication")
            .WithSummary("Second sign-in step: answer the passkey challenge from /v1/auth/email/verify");

        var keys = app.MapGroup("/v1/passkeys").RequireAuthorization().WithTags("Passkeys");
        keys.MapPost("/register/options", RegistrationOptions).WithSummary("Start creating a passkey for this account");
        keys.MapPost("/register", Register).WithSummary("Store the new passkey");
        keys.MapGet("/", List).WithSummary("This account's passkeys");
        keys.MapDelete("/{id:guid}", Delete).WithSummary("Remove a passkey (never the last one)");
    }

    internal static IResult TicketExpired() =>
        Problems.Of(410, "passkey_ticket_expired", "This sign-in has expired. Start again with your email.");

    /// <summary>The open sign-in ticket, row-locked in the caller's transaction, or null. An expired one is closed.</summary>
    internal static async Task<PasskeyCeremony?> LockSignInTicketAsync(AuthenticDbContext db, Guid ticket, DateTimeOffset now,
        CancellationToken ct)
    {
        var ceremony = (await db.PasskeyCeremonies
            .FromSqlInterpolated($"""
                SELECT * FROM auth.passkey_ceremonies
                WHERE id = {ticket} AND kind = {PasskeyCeremonyKind.SignIn} AND consumed_at IS NULL
                FOR UPDATE
                """)
            .ToListAsync(ct)).FirstOrDefault();
        if (ceremony is null || ceremony.ExpiresAt > now) return ceremony;
        ceremony.ConsumedAt = now;
        await db.SaveChangesAsync(ct);
        return null;
    }

    // POST /v1/auth/passkey
    private static async Task<IResult> SignIn(PasskeySignInRequest request, HttpContext http, AuthenticDbContext db,
        IFido2 fido2, IOptions<PasskeyOptions> passkeyOptions, IOptions<AuthOptions> authOptions, TokenService tokens,
        AuditLog audit, TimeProvider time, CancellationToken ct)
    {
        if (request.Credential is null)
            return Problems.Of(400, "invalid_passkey", "The passkey answer is missing.");
        var now = time.GetUtcNow();
        var ip = http.Connection.RemoteIpAddress?.ToString();

        await using var tx = await db.Database.BeginTransactionAsync(IsolationLevel.ReadCommitted, ct);
        var ceremony = await LockSignInTicketAsync(db, request.Ticket, now, ct);
        if (ceremony is null)
        {
            await tx.CommitAsync(ct);
            return TicketExpired();
        }

        var credentialId = request.Credential.RawId;
        var passkey = await db.Passkeys.FirstOrDefaultAsync(p => p.CredentialId == credentialId, ct);
        if (passkey is null || passkey.UserId != ceremony.UserId || passkey.RevokedAt is not null)
            return await FailAsync("unknown passkey");

        try
        {
            var result = await fido2.MakeAssertionAsync(new MakeAssertionParams
            {
                AssertionResponse = request.Credential,
                OriginalOptions = AssertionOptions.FromJson(ceremony.OptionsJson),
                StoredPublicKey = passkey.PublicKey,
                StoredSignatureCounter = (uint)passkey.SignCount,
                IsUserHandleOwnerOfCredentialIdCallback = (args, _) =>
                    Task.FromResult(args.UserHandle.AsSpan().SequenceEqual(passkey.UserId.ToByteArray())),
            }, ct);
            passkey.SignCount = result.SignCount;
            passkey.IsBackedUp = result.IsBackedUp;
            passkey.LastUsedAt = now;
        }
        catch (Fido2VerificationException)
        {
            return await FailAsync("verification failed");
        }

        var user = await db.Users.FirstAsync(u => u.Id == ceremony.UserId, ct);
        if (user.Status != UserStatus.Active)
        {
            ceremony.ConsumedAt = now;
            await db.SaveChangesAsync(ct);
            await audit.AppendAsync("auth.blocked_user_attempt", user.Id, ip: ip, ct: ct);
            await tx.CommitAsync(ct);
            return Problems.Of(403, "account_blocked", "This account is blocked. Contact support.");
        }

        ceremony.ConsumedAt = now;
        var (session, response) = AuthEndpoints.CreateSession(db, tokens, user.Id, http, now, authOptions.Value,
            passkeySetupRequired: false);
        await db.SaveChangesAsync(ct);
        await audit.AppendAsync("auth.passkey.verified", user.Id, session.Id, ip, new { passkey = passkey.Id }, ct);
        await audit.AppendAsync("session.created", user.Id, session.Id, ip, ct: ct);
        await tx.CommitAsync(ct);
        return Results.Ok(response);

        async Task<IResult> FailAsync(string reason)
        {
            ceremony.Attempts++;
            var burnt = ceremony.Attempts >= passkeyOptions.Value.MaxAttemptsPerTicket;
            if (burnt) ceremony.ConsumedAt = now;
            await db.SaveChangesAsync(ct);
            await audit.AppendAsync("auth.passkey.failed", ceremony.UserId, ip: ip,
                details: new { reason, attempts = ceremony.Attempts }, ct: ct);
            await tx.CommitAsync(ct);
            return burnt
                ? Problems.Of(429, "too_many_attempts", "Too many attempts. Start again with your email.")
                : Problems.Of(401, "passkey_failed", "That passkey didn't work for this account.");
        }
    }

    // POST /v1/passkeys/register/options
    private static async Task<IResult> RegistrationOptions(ClaimsPrincipal principal, HttpContext http, AuthenticDbContext db,
        IFido2 fido2, IOptions<PasskeyOptions> options, TimeProvider time, CancellationToken ct)
    {
        if (!AuthEndpoints.TryGetIds(principal, out var userId, out var sessionId)) return Results.Unauthorized();
        var o = options.Value;
        var existing = await db.Passkeys.Where(p => p.UserId == userId && p.RevokedAt == null)
            .Select(p => p.CredentialId).ToListAsync(ct);
        if (existing.Count >= o.MaxPasskeysPerUser)
            return Problems.Of(409, "too_many_passkeys", $"An account can have at most {o.MaxPasskeysPerUser} passkeys.");

        var email = await db.UserEmails.Where(e => e.UserId == userId && e.IsPrimary)
            .Select(e => e.EmailNormalized).FirstOrDefaultAsync(ct) ?? "AUTHENTIC account";
        var create = fido2.RequestNewCredential(new RequestNewCredentialParams
        {
            User = new Fido2User { Id = userId.ToByteArray(), Name = email, DisplayName = email },
            ExcludeCredentials = existing.Select(id => new PublicKeyCredentialDescriptor(id)).ToList(),
            AuthenticatorSelection = new AuthenticatorSelection
            {
                ResidentKey = ResidentKeyRequirement.Required,
                UserVerification = UserVerificationRequirement.Required,
                AuthenticatorAttachment = AuthenticatorAttachment.Platform,
            },
            AttestationPreference = AttestationConveyancePreference.None,
        });

        var now = time.GetUtcNow();
        var ceremony = new PasskeyCeremony
        {
            Id = Guid.NewGuid(), Kind = PasskeyCeremonyKind.Register, UserId = userId, SessionId = sessionId,
            OptionsJson = create.ToJson(), CreatedAt = now, ExpiresAt = now.Add(o.CeremonyLifetime),
            Ip = http.Connection.RemoteIpAddress?.ToString(),
        };
        db.PasskeyCeremonies.Add(ceremony);
        await db.SaveChangesAsync(ct);
        return Results.Ok(new PasskeyRegistrationOptionsResponse(ceremony.Id, JsonSerializer.Deserialize<JsonElement>(ceremony.OptionsJson)));
    }

    // POST /v1/passkeys/register
    private static async Task<IResult> Register(PasskeyRegisterRequest request, ClaimsPrincipal principal, HttpContext http,
        AuthenticDbContext db, IFido2 fido2, IOptions<PasskeyOptions> options, AuditLog audit, TimeProvider time,
        CancellationToken ct)
    {
        if (!AuthEndpoints.TryGetIds(principal, out var userId, out var sessionId)) return Results.Unauthorized();
        if (request.Credential is null)
            return Problems.Of(400, "invalid_passkey", "The new passkey is missing.");
        var now = time.GetUtcNow();

        await using var tx = await db.Database.BeginTransactionAsync(IsolationLevel.ReadCommitted, ct);
        var ceremony = (await db.PasskeyCeremonies
            .FromSqlInterpolated($"""
                SELECT * FROM auth.passkey_ceremonies
                WHERE id = {request.CeremonyId} AND kind = {PasskeyCeremonyKind.Register} AND consumed_at IS NULL
                FOR UPDATE
                """)
            .ToListAsync(ct)).FirstOrDefault();
        if (ceremony is null || ceremony.UserId != userId || ceremony.SessionId != sessionId || ceremony.ExpiresAt <= now)
            return Problems.Of(410, "passkey_ceremony_expired", "Creating the passkey took too long. Try again.");
        ceremony.ConsumedAt = now;

        RegisteredPublicKeyCredential credential;
        try
        {
            credential = await fido2.MakeNewCredentialAsync(new MakeNewCredentialParams
            {
                AttestationResponse = request.Credential,
                OriginalOptions = CredentialCreateOptions.FromJson(ceremony.OptionsJson),
                IsCredentialIdUniqueToUserCallback = async (args, token) =>
                    !await db.Passkeys.AnyAsync(p => p.CredentialId == args.CredentialId, token),
            }, ct);
        }
        catch (Fido2VerificationException)
        {
            await db.SaveChangesAsync(ct);
            await audit.AppendAsync("passkey.register_failed", userId, sessionId, http.Connection.RemoteIpAddress?.ToString(), ct: ct);
            await tx.CommitAsync(ct);
            return Problems.Of(400, "passkey_invalid", "This passkey couldn't be verified. Try again.");
        }

        var name = string.IsNullOrWhiteSpace(request.Name) ? "iPhone" : request.Name.Trim();
        var passkey = new Passkey
        {
            Id = Guid.NewGuid(), UserId = userId, CredentialId = credential.Id, PublicKey = credential.PublicKey,
            SignCount = credential.SignCount, IsBackupEligible = credential.IsBackupEligible, IsBackedUp = credential.IsBackedUp,
            Transports = credential.Transports is { Length: > 0 } t ? string.Join(',', t.Select(x => x.ToString())) : null,
            Name = name.Length > 64 ? name[..64] : name, CreatedAt = now,
        };
        db.Passkeys.Add(passkey);
        await db.SaveChangesAsync(ct);
        await audit.AppendAsync("passkey.created", userId, sessionId, http.Connection.RemoteIpAddress?.ToString(),
            new { passkey = passkey.Id }, ct);
        await tx.CommitAsync(ct);
        return Results.Created($"/v1/passkeys/{passkey.Id}", ToResponse(passkey));
    }

    // GET /v1/passkeys
    private static async Task<IResult> List(ClaimsPrincipal principal, AuthenticDbContext db, CancellationToken ct)
    {
        if (!AuthEndpoints.TryGetIds(principal, out var userId, out _)) return Results.Unauthorized();
        var list = await db.Passkeys.Where(p => p.UserId == userId && p.RevokedAt == null)
            .OrderBy(p => p.CreatedAt).ToListAsync(ct);
        return Results.Ok(list.Select(ToResponse));
    }

    // DELETE /v1/passkeys/{id}
    private static async Task<IResult> Delete(Guid id, ClaimsPrincipal principal, HttpContext http, AuthenticDbContext db,
        AuditLog audit, TimeProvider time, CancellationToken ct)
    {
        if (!AuthEndpoints.TryGetIds(principal, out var userId, out var sessionId)) return Results.Unauthorized();
        await using var tx = await db.Database.BeginTransactionAsync(IsolationLevel.Serializable, ct);
        var active = await db.Passkeys.Where(p => p.UserId == userId && p.RevokedAt == null).ToListAsync(ct);
        var passkey = active.FirstOrDefault(p => p.Id == id);
        if (passkey is null) return Problems.Of(404, "not_found", "Passkey not found.");
        // Removing the last passkey would quietly drop the second sign-in factor.
        if (active.Count == 1)
            return Problems.Of(409, "last_passkey", "Add another passkey before removing this one.");
        passkey.RevokedAt = time.GetUtcNow();
        await db.SaveChangesAsync(ct);
        await audit.AppendAsync("passkey.removed", userId, sessionId, http.Connection.RemoteIpAddress?.ToString(),
            new { passkey = passkey.Id }, ct);
        await tx.CommitAsync(ct);
        return Results.NoContent();
    }

    private static PasskeyResponse ToResponse(Passkey p) => new(p.Id, p.Name, p.CreatedAt, p.LastUsedAt, p.IsBackedUp);
}
