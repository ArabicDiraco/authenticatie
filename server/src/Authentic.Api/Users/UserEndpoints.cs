using System.Globalization;
using System.Security.Claims;
using System.Security.Cryptography;
using System.Text.RegularExpressions;
using Authentic.Api.Audit;
using Authentic.Api.Auth;
using Authentic.Api.Data;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;

namespace Authentic.Api.Users;

public sealed record ProfileResponse(string? FirstName, string? MiddleName, string? LastName, DateOnly? DateOfBirth,
    string? PreferredLanguage, string? TimeZone, DateTimeOffset? UpdatedAt);

/// <summary>Replaces the whole profile: a missing or null field is cleared.</summary>
public sealed record ProfileUpdate(string? FirstName, string? MiddleName, string? LastName, DateOnly? DateOfBirth,
    string? PreferredLanguage, string? TimeZone);

public sealed record ContactResponse(string Type, string Value, bool Primary, bool Verified, bool PrefersContact);

public sealed record ConsentResponse(string Purpose, bool Granted, string? PolicyVersion, DateTimeOffset? RecordedAt);

public sealed record ConsentUpdate(string Purpose, bool Granted, string PolicyVersion);

public sealed record DeletionResponse(Guid Id, string Status, DateTimeOffset RequestedAt, DateTimeOffset ScheduledFor,
    DateTimeOffset? CancelledAt);

public sealed record LogoutEverywhereResponse(int RevokedSessions);

/// <summary>
/// The signed-in user's own data: profile, contact details, consents, data export and account deletion.
/// Every route works on the user id from the verified access token only; no route takes a user id from
/// the client, so one user can never read or change another user's data.
/// Export and deletion are sensitive and need a recent sign-in (step-up, <see cref="UserDataOptions.StepUpWindow"/>).
/// </summary>
public static partial class UserEndpoints
{
    public static void MapUserEndpoints(this IEndpointRouteBuilder app)
    {
        var me = app.MapGroup("/v1/users/me").RequireAuthorization().WithTags("User data");
        me.MapGet("/profile", GetProfile).Produces<ProfileResponse>().ProducesProblem(401);
        me.MapPut("/profile", PutProfile).Produces<ProfileResponse>().ProducesProblem(400).ProducesProblem(401);
        me.MapGet("/contacts", GetContacts).Produces<ContactResponse[]>().ProducesProblem(401);
        me.MapGet("/consents", GetConsents).Produces<ConsentResponse[]>().ProducesProblem(401);
        me.MapPut("/consents", PutConsent).Produces<ConsentResponse>().ProducesProblem(400).ProducesProblem(401);
        me.MapGet("/export", Export).ProducesProblem(401).ProducesProblem(403);
        me.MapGet("/deletion", GetDeletion).Produces<DeletionResponse>().ProducesProblem(401).ProducesProblem(404);
        me.MapPost("/deletion", RequestDeletion).Produces<DeletionResponse>(202)
            .ProducesProblem(401).ProducesProblem(403).ProducesProblem(409);
        me.MapDelete("/deletion", CancelDeletion).Produces(204).ProducesProblem(401).ProducesProblem(404);

        app.MapDelete("/v1/sessions", LogoutEverywhere).RequireAuthorization().WithTags("Account security")
            .Produces<LogoutEverywhereResponse>().ProducesProblem(401);
    }

    internal static IResult SignInAgain() => Problems.Of(401, "invalid_token", "Please sign in again.");

    internal static IResult StepUpRequired(TimeSpan window) => Problems.Of(403, "step_up_required",
        $"For your safety, sign in again (within {(int)window.TotalMinutes} minutes) before doing this.");

    /// <summary>True when the caller's session was opened (email code, and passkey where set up) recently enough.</summary>
    internal static Task<bool> IsRecentSignInAsync(AuthenticDbContext db, Guid sessionId, DateTimeOffset now, TimeSpan window,
        CancellationToken ct) =>
        db.Sessions.AnyAsync(s => s.Id == sessionId && s.RevokedAt == null && s.CreatedAt >= now - window, ct);

    private static string? Ip(HttpContext http) => http.Connection.RemoteIpAddress?.ToString();

    // GET /v1/users/me/profile
    private static async Task<IResult> GetProfile(ClaimsPrincipal principal, AuthenticDbContext db, FieldEncryption crypto,
        ILogger<FieldEncryption> log, CancellationToken ct)
    {
        if (!AuthEndpoints.TryGetIds(principal, out var userId, out _)) return SignInAgain();
        var profile = await db.UserProfiles.AsNoTracking().SingleOrDefaultAsync(p => p.UserId == userId, ct);
        try
        {
            return Results.Ok(ToResponse(profile, userId, crypto));
        }
        catch (CryptographicException e)
        {
            log.LogError(e, "Profile of user {UserId} could not be decrypted.", userId);
            return Problems.Of(503, "profile_unavailable", "Your profile can't be read right now. Please try again later.");
        }
    }

    // PUT /v1/users/me/profile
    private static async Task<IResult> PutProfile(ProfileUpdate body, ClaimsPrincipal principal, HttpContext http,
        AuthenticDbContext db, FieldEncryption crypto, AuditLog audit, TimeProvider time, CancellationToken ct)
    {
        if (!AuthEndpoints.TryGetIds(principal, out var userId, out var sessionId)) return SignInAgain();

        var now = time.GetUtcNow();
        var errors = new Dictionary<string, string[]>();
        var first = CleanName(body.FirstName, nameof(body.FirstName), errors);
        var middle = CleanName(body.MiddleName, nameof(body.MiddleName), errors);
        var last = CleanName(body.LastName, nameof(body.LastName), errors);
        if (body.DateOfBirth is { } dob &&
            (dob < new DateOnly(1900, 1, 1) || dob > DateOnly.FromDateTime(now.UtcDateTime)))
            errors["dateOfBirth"] = ["Enter a date between 1900 and today."];
        var language = body.PreferredLanguage?.Trim();
        if (string.IsNullOrEmpty(language)) language = null;
        else if (!LanguageTag().IsMatch(language)) errors["preferredLanguage"] = ["Use a language tag such as nl, en or ar-MA."];
        var timeZone = body.TimeZone?.Trim();
        if (string.IsNullOrEmpty(timeZone)) timeZone = null;
        else if (timeZone.Length > 64 || !TimeZoneInfo.TryFindSystemTimeZoneById(timeZone, out _))
            errors["timeZone"] = ["Use an IANA time zone such as Europe/Amsterdam."];
        if (errors.Count > 0)
            return Results.ValidationProblem(errors, title: "invalid profile",
                extensions: new Dictionary<string, object?> { ["code"] = "invalid_profile" });

        await using var tx = await db.Database.BeginTransactionAsync(ct);
        var profile = await db.UserProfiles.SingleOrDefaultAsync(p => p.UserId == userId, ct);
        var before = ToResponse(profile, userId, crypto);
        if (profile is null)
        {
            profile = new UserProfile { UserId = userId, CreatedAt = now };
            db.UserProfiles.Add(profile);
        }
        profile.FirstNameEnc = crypto.Encrypt(first, userId, "first_name");
        profile.MiddleNameEnc = crypto.Encrypt(middle, userId, "middle_name");
        profile.LastNameEnc = crypto.Encrypt(last, userId, "last_name");
        profile.DateOfBirthEnc = crypto.Encrypt(body.DateOfBirth?.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture),
            userId, "date_of_birth");
        profile.PreferredLanguage = language;
        profile.TimeZone = timeZone;
        profile.UpdatedAt = now;
        await db.SaveChangesAsync(ct);

        // The log names the fields that changed, never their values.
        var changed = new List<string>();
        if (before.FirstName != first) changed.Add("firstName");
        if (before.MiddleName != middle) changed.Add("middleName");
        if (before.LastName != last) changed.Add("lastName");
        if (before.DateOfBirth != body.DateOfBirth) changed.Add("dateOfBirth");
        if (before.PreferredLanguage != language) changed.Add("preferredLanguage");
        if (before.TimeZone != timeZone) changed.Add("timeZone");
        await audit.AppendAsync("profile.updated", userId, sessionId, Ip(http), new { fields = changed }, ct);
        await tx.CommitAsync(ct);
        return Results.Ok(ToResponse(profile, userId, crypto));
    }

    private static ProfileResponse ToResponse(UserProfile? p, Guid userId, FieldEncryption crypto) => p is null
        ? new ProfileResponse(null, null, null, null, null, null, null)
        : new ProfileResponse(
            crypto.Decrypt(p.FirstNameEnc, userId, "first_name"),
            crypto.Decrypt(p.MiddleNameEnc, userId, "middle_name"),
            crypto.Decrypt(p.LastNameEnc, userId, "last_name"),
            crypto.Decrypt(p.DateOfBirthEnc, userId, "date_of_birth") is { } d
                ? DateOnly.ParseExact(d, "yyyy-MM-dd", CultureInfo.InvariantCulture) : null,
            p.PreferredLanguage, p.TimeZone, p.UpdatedAt);

    private static string? CleanName(string? value, string field, Dictionary<string, string[]> errors)
    {
        var v = value?.Normalize(System.Text.NormalizationForm.FormC).Trim();
        if (string.IsNullOrEmpty(v)) return null;
        var key = char.ToLowerInvariant(field[0]) + field[1..];
        if (v.Length > 100) errors[key] = ["At most 100 characters."];
        else if (v.Any(c => char.IsControl(c) || char.GetUnicodeCategory(c) is UnicodeCategory.Format))
            errors[key] = ["This contains characters that aren't allowed in a name."];
        return v;
    }

    [GeneratedRegex("^[A-Za-z]{2,3}(-[A-Za-z0-9]{2,8}){0,3}$")]
    private static partial Regex LanguageTag();

    // GET /v1/users/me/contacts
    private static async Task<IResult> GetContacts(ClaimsPrincipal principal, AuthenticDbContext db, CancellationToken ct)
    {
        if (!AuthEndpoints.TryGetIds(principal, out var userId, out _)) return SignInAgain();
        var emails = await db.UserEmails.AsNoTracking().Where(e => e.UserId == userId)
            .OrderByDescending(e => e.IsPrimary).ThenBy(e => e.CreatedAt)
            .Select(e => new ContactResponse("email", e.EmailNormalized, e.IsPrimary, e.VerifiedAt != null, e.PrefersContact))
            .ToListAsync(ct);
        return Results.Ok(emails);
    }

    // GET /v1/users/me/consents
    private static async Task<IResult> GetConsents(ClaimsPrincipal principal, AuthenticDbContext db, CancellationToken ct)
    {
        if (!AuthEndpoints.TryGetIds(principal, out var userId, out _)) return SignInAgain();
        return Results.Ok(await CurrentConsentsAsync(db, userId, ct));
    }

    private static async Task<List<ConsentResponse>> CurrentConsentsAsync(AuthenticDbContext db, Guid userId, CancellationToken ct)
    {
        var rows = await db.UserConsents.AsNoTracking().Where(c => c.UserId == userId)
            .OrderBy(c => c.Id).ToListAsync(ct);
        // No record means not granted: consent is never assumed.
        return ConsentPurpose.All.Select(purpose => rows.LastOrDefault(r => r.Purpose == purpose) is { } r
            ? new ConsentResponse(purpose, r.Granted, r.PolicyVersion, r.RecordedAt)
            : new ConsentResponse(purpose, false, null, null)).ToList();
    }

    // PUT /v1/users/me/consents
    private static async Task<IResult> PutConsent(ConsentUpdate body, ClaimsPrincipal principal, HttpContext http,
        AuthenticDbContext db, AuditLog audit, TimeProvider time, CancellationToken ct)
    {
        if (!AuthEndpoints.TryGetIds(principal, out var userId, out var sessionId)) return SignInAgain();
        if (!ConsentPurpose.All.Contains(body.Purpose))
            return Problems.Of(400, "unknown_purpose", $"Purpose must be one of: {string.Join(", ", ConsentPurpose.All)}.");
        var version = body.PolicyVersion?.Trim() ?? "";
        if (version.Length is 0 or > 32 || version.Any(char.IsControl))
            return Problems.Of(400, "invalid_policy_version", "Send the version of the policy the user saw (1–32 characters).");

        var now = time.GetUtcNow();
        await using var tx = await db.Database.BeginTransactionAsync(ct);
        db.UserConsents.Add(new UserConsent
        {
            UserId = userId, Purpose = body.Purpose, Granted = body.Granted, PolicyVersion = version,
            RecordedAt = now, Ip = Ip(http),
        });
        await db.SaveChangesAsync(ct);
        await audit.AppendAsync("consent.changed", userId, sessionId, Ip(http),
            new { purpose = body.Purpose, granted = body.Granted, policyVersion = version }, ct);
        await tx.CommitAsync(ct);
        return Results.Ok(new ConsentResponse(body.Purpose, body.Granted, version, now));
    }

    // GET /v1/users/me/export  (GDPR art. 15 and 20)
    private static async Task<IResult> Export(ClaimsPrincipal principal, HttpContext http, AuthenticDbContext db,
        FieldEncryption crypto, AuditLog audit, TimeProvider time, IOptions<UserDataOptions> options, CancellationToken ct)
    {
        if (!AuthEndpoints.TryGetIds(principal, out var userId, out var sessionId)) return SignInAgain();
        var now = time.GetUtcNow();
        var window = options.Value.StepUpWindow;
        if (!await IsRecentSignInAsync(db, sessionId, now, window, ct)) return StepUpRequired(window);

        var user = await db.Users.AsNoTracking().SingleAsync(u => u.Id == userId, ct);
        var profile = await db.UserProfiles.AsNoTracking().SingleOrDefaultAsync(p => p.UserId == userId, ct);
        var export = new
        {
            exportedAt = now,
            user = new { id = user.Id, status = user.Status, createdAt = user.CreatedAt },
            profile = ToResponse(profile, userId, crypto),
            contacts = await db.UserEmails.AsNoTracking().Where(e => e.UserId == userId)
                .Select(e => new { type = "email", value = e.EmailNormalized, primary = e.IsPrimary, verifiedAt = e.VerifiedAt,
                    prefersContact = e.PrefersContact, createdAt = e.CreatedAt }).ToListAsync(ct),
            consentHistory = await db.UserConsents.AsNoTracking().Where(c => c.UserId == userId).OrderBy(c => c.Id)
                .Select(c => new { c.Purpose, c.Granted, c.PolicyVersion, c.RecordedAt, c.Ip }).ToListAsync(ct),
            sessions = await db.Sessions.AsNoTracking().Where(s => s.UserId == userId).OrderBy(s => s.CreatedAt)
                .Select(s => new { s.Id, s.CreatedAt, s.LastSeenAt, s.Ip, s.UserAgent, s.RevokedAt, s.RevokeReason })
                .ToListAsync(ct),
            passkeys = await db.Passkeys.AsNoTracking().Where(p => p.UserId == userId)
                .Select(p => new { p.Id, p.Name, p.CreatedAt, p.LastUsedAt, p.RevokedAt, p.IsBackedUp }).ToListAsync(ct),
            recoveryCodes = await db.RecoveryCodes.AsNoTracking().Where(c => c.UserId == userId)
                .Select(c => new { c.CreatedAt, c.UsedAt }).ToListAsync(ct),
            deviceKeys = await db.DeviceKeys.AsNoTracking().Where(k => k.UserId == userId)
                .Select(k => new { k.Id, k.Name, k.CreatedAt, k.LastUsedAt, k.RevokedAt, k.RevokeReason }).ToListAsync(ct),
            identityVerifications = await db.VerificationCases.AsNoTracking().Where(c => c.UserId == userId)
                .Select(c => new { c.Id, c.DocumentType, c.Status, c.CreatedAt, c.DecidedAt, c.DecisionReason }).ToListAsync(ct),
            approvals = await db.LoginRequests.AsNoTracking().Where(r => r.UserId == userId).OrderBy(r => r.CreatedAt)
                .Select(r => new { r.Id, r.ClientId, r.Channel, r.Status, r.CreatedAt, r.DecidedAt, r.Amount, r.Currency,
                    r.Recipient, r.RequesterIp, r.RequesterLocation }).ToListAsync(ct),
            securityLog = await db.AuditEvents.AsNoTracking().Where(e => e.UserId == userId).OrderBy(e => e.Id)
                .Select(e => new { e.OccurredAt, e.Action, e.Ip }).ToListAsync(ct),
            deletionRequests = await db.DeletionRequests.AsNoTracking().Where(d => d.UserId == userId)
                .Select(d => new { d.Id, d.Status, d.RequestedAt, d.ScheduledFor, d.CancelledAt, d.CompletedAt }).ToListAsync(ct),
        };

        await using var tx = await db.Database.BeginTransactionAsync(ct);
        await audit.AppendAsync("data.exported", userId, sessionId, Ip(http), null, ct);
        await tx.CommitAsync(ct);
        http.Response.Headers.ContentDisposition = "attachment; filename=\"authentic-export.json\"";
        return Results.Ok(export);
    }

    // GET /v1/users/me/deletion
    private static async Task<IResult> GetDeletion(ClaimsPrincipal principal, AuthenticDbContext db, CancellationToken ct)
    {
        if (!AuthEndpoints.TryGetIds(principal, out var userId, out _)) return SignInAgain();
        var request = await db.DeletionRequests.AsNoTracking().Where(d => d.UserId == userId)
            .OrderByDescending(d => d.RequestedAt).FirstOrDefaultAsync(ct);
        return request is null
            ? Problems.Of(404, "no_deletion_request", "There is no deletion request for this account.")
            : Results.Ok(ToResponse(request));
    }

    // POST /v1/users/me/deletion
    private static async Task<IResult> RequestDeletion(ClaimsPrincipal principal, HttpContext http, AuthenticDbContext db,
        AuditLog audit, TimeProvider time, IOptions<UserDataOptions> options, CancellationToken ct)
    {
        if (!AuthEndpoints.TryGetIds(principal, out var userId, out var sessionId)) return SignInAgain();
        var now = time.GetUtcNow();
        var o = options.Value;
        if (!await IsRecentSignInAsync(db, sessionId, now, o.StepUpWindow, ct)) return StepUpRequired(o.StepUpWindow);

        await using var tx = await db.Database.BeginTransactionAsync(ct);
        if (await db.DeletionRequests.AnyAsync(d => d.UserId == userId && d.Status == DeletionStatus.Pending, ct))
            return Problems.Of(409, "deletion_already_requested", "Deleting this account is already scheduled.");
        var request = new DeletionRequest
        {
            Id = Guid.NewGuid(), UserId = userId, Status = DeletionStatus.Pending, RequestedAt = now,
            ScheduledFor = now.AddDays(o.DeletionGraceDays),
        };
        db.DeletionRequests.Add(request);
        try
        {
            await db.SaveChangesAsync(ct);
        }
        catch (DbUpdateException e) when (e.InnerException is Npgsql.PostgresException { SqlState: "23505" })
        {
            return Problems.Of(409, "deletion_already_requested", "Deleting this account is already scheduled.");
        }
        await audit.AppendAsync("deletion.requested", userId, sessionId, Ip(http),
            new { requestId = request.Id, scheduledFor = request.ScheduledFor }, ct);
        await tx.CommitAsync(ct);
        return Results.Accepted("/v1/users/me/deletion", ToResponse(request));
    }

    // DELETE /v1/users/me/deletion
    private static async Task<IResult> CancelDeletion(ClaimsPrincipal principal, HttpContext http, AuthenticDbContext db,
        AuditLog audit, TimeProvider time, CancellationToken ct)
    {
        if (!AuthEndpoints.TryGetIds(principal, out var userId, out var sessionId)) return SignInAgain();
        var now = time.GetUtcNow();
        await using var tx = await db.Database.BeginTransactionAsync(ct);
        var cancelled = await db.DeletionRequests
            .Where(d => d.UserId == userId && d.Status == DeletionStatus.Pending && d.ScheduledFor > now)
            .ExecuteUpdateAsync(s => s.SetProperty(d => d.Status, DeletionStatus.Cancelled).SetProperty(d => d.CancelledAt, now), ct);
        if (cancelled == 0)
            return Problems.Of(404, "no_deletion_request", "There is no pending deletion request to cancel.");
        await audit.AppendAsync("deletion.cancelled", userId, sessionId, Ip(http), null, ct);
        await tx.CommitAsync(ct);
        return Results.NoContent();
    }

    private static DeletionResponse ToResponse(DeletionRequest d) =>
        new(d.Id, d.Status, d.RequestedAt, d.ScheduledFor, d.CancelledAt);

    // DELETE /v1/sessions?keepCurrent=true  ("log out everywhere")
    private static async Task<IResult> LogoutEverywhere(ClaimsPrincipal principal, HttpContext http, AuthenticDbContext db,
        AuditLog audit, TimeProvider time, bool? keepCurrent, CancellationToken ct)
    {
        if (!AuthEndpoints.TryGetIds(principal, out var userId, out var currentId)) return SignInAgain();
        var keep = keepCurrent ?? true;
        var now = time.GetUtcNow();
        await using var tx = await db.Database.BeginTransactionAsync(ct);
        var ids = await db.Sessions.Where(s => s.UserId == userId && s.RevokedAt == null && (!keep || s.Id != currentId))
            .Select(s => s.Id).ToListAsync(ct);
        await AccountDeletion.RevokeSessionsAsync(db, ids, "logout_everywhere", Approvals.DeviceKeyRevocation.SessionRevoked, now, ct);
        await audit.AppendAsync("sessions.revoked_all", userId, currentId, Ip(http),
            new { count = ids.Count, keptCurrent = keep }, ct);
        await tx.CommitAsync(ct);
        return Results.Ok(new LogoutEverywhereResponse(ids.Count));
    }
}
