using Authentic.Api.Audit;
using Authentic.Api.Data;
using Microsoft.EntityFrameworkCore;
using System.Security.Claims;

namespace Authentic.Api.Auth;

public sealed record SessionResponse(Guid Id, DateTimeOffset CreatedAt, DateTimeOffset LastSeenAt,
    string? UserAgent, string? Ip, bool Current);

/// <param name="Service">For approvals: the service the user logged in to or rejected ("Arabic Diraco").</param>
public sealed record ActivityResponse(long Id, DateTimeOffset OccurredAt, string Action, string? Ip, bool CurrentSession,
    string? Service = null);

/// <summary>
/// The signed-in user's own security surface: active sessions ("trusted devices"),
/// revoking one, and their security log. Every query is scoped to the caller's user id.
/// </summary>
public static class AccountEndpoints
{
    /// <summary>Audit actions a user sees in their own log. Internal events stay internal.</summary>
    public static readonly string[] UserVisibleActions =
        ["session.created", "session.logout", "session.revoked", "security.refresh_token_reuse", "auth.blocked_user_attempt",
         "login.approved", "login.rejected", "device_key.registered", "device_key.revoked",
         "profile.updated", "consent.changed", "data.exported", "deletion.requested", "deletion.cancelled",
         "sessions.revoked_all", "passkey.created", "passkey.removed",
         "auth.recovery.used", "recovery_codes.created"];

    public static void MapAccountEndpoints(this IEndpointRouteBuilder app)
    {
        var group = app.MapGroup("/v1").RequireAuthorization().WithTags("Account security");
        group.MapGet("/sessions", ListSessions).Produces<SessionResponse[]>().ProducesProblem(401);
        group.MapDelete("/sessions/{id:guid}", RevokeSession)
            .Produces(StatusCodes.Status204NoContent).ProducesProblem(401).ProducesProblem(404);
        group.MapGet("/me/activity", Activity).Produces<ActivityResponse[]>().ProducesProblem(401);
    }

    // GET /v1/sessions
    private static async Task<IResult> ListSessions(ClaimsPrincipal principal, AuthenticDbContext db, CancellationToken ct)
    {
        if (!AuthEndpoints.TryGetIds(principal, out var userId, out var currentId))
            return Problems.Of(401, "invalid_token", "Please sign in again.");

        var sessions = await db.Sessions
            .Where(s => s.UserId == userId && s.RevokedAt == null)
            .OrderByDescending(s => s.LastSeenAt)
            .Select(s => new SessionResponse(s.Id, s.CreatedAt, s.LastSeenAt, s.UserAgent, s.Ip, s.Id == currentId))
            .ToListAsync(ct);
        return Results.Ok(sessions);
    }

    // DELETE /v1/sessions/{id}
    private static async Task<IResult> RevokeSession(Guid id, ClaimsPrincipal principal, HttpContext http,
        AuthenticDbContext db, AuditLog audit, TimeProvider time, CancellationToken ct)
    {
        if (!AuthEndpoints.TryGetIds(principal, out var userId, out var currentId))
            return Problems.Of(401, "invalid_token", "Please sign in again.");

        var now = time.GetUtcNow();
        await using var tx = await db.Database.BeginTransactionAsync(ct);
        // Another user's session answers exactly like a missing one: no information leak.
        var revoked = await db.Sessions.Where(s => s.Id == id && s.UserId == userId && s.RevokedAt == null)
            .ExecuteUpdateAsync(s => s.SetProperty(x => x.RevokedAt, now).SetProperty(x => x.RevokeReason, "revoked_by_user"), ct);
        if (revoked == 0)
            return Problems.Of(404, "session_not_found", "This session doesn't exist or has already ended.");

        await db.RefreshTokens.Where(t => t.SessionId == id && t.RevokedAt == null)
            .ExecuteUpdateAsync(s => s.SetProperty(t => t.RevokedAt, now), ct);
        await Approvals.ApprovalEndpoints.RevokeKeysOfSessionAsync(db, id, Approvals.DeviceKeyRevocation.SessionRevoked, now, ct);
        await audit.AppendAsync("session.revoked", userId, currentId, http.Connection.RemoteIpAddress?.ToString(),
            new { revokedSessionId = id }, ct);
        await tx.CommitAsync(ct);
        return Results.NoContent();
    }

    // GET /v1/me/activity?limit=50
    private static async Task<IResult> Activity(ClaimsPrincipal principal, AuthenticDbContext db, int? limit, CancellationToken ct)
    {
        if (!AuthEndpoints.TryGetIds(principal, out var userId, out var currentId))
            return Problems.Of(401, "invalid_token", "Please sign in again.");

        var take = Math.Clamp(limit ?? 50, 1, 200);
        var events = await db.AuditEvents
            .Where(e => e.UserId == userId && UserVisibleActions.Contains(e.Action))
            .OrderByDescending(e => e.Id)
            .Take(take)
            .Select(e => new { e.Id, e.OccurredAt, e.Action, e.Ip, Current = e.SessionId == currentId, e.Details })
            .ToListAsync(ct);
        return Results.Ok(events.Select(e => new ActivityResponse(e.Id, e.OccurredAt, e.Action, e.Ip, e.Current,
            e.Details is not null && e.Details.RootElement.TryGetProperty("clientName", out var name) &&
            name.ValueKind == System.Text.Json.JsonValueKind.String ? name.GetString() : null)));
    }
}
