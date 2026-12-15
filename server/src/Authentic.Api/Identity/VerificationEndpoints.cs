using System.Security.Claims;
using Authentic.Api.Audit;
using Authentic.Api.Auth;
using Authentic.Api.Data;
using Microsoft.EntityFrameworkCore;

namespace Authentic.Api.Identity;

public sealed record StartVerificationRequest(string? DocumentType);
public sealed record VerificationCheckResponse(string Name, string Result);
public sealed record VerificationResponse(Guid Id, string DocumentType, string Status, DateTimeOffset CreatedAt,
    DateTimeOffset UpdatedAt, DateTimeOffset? DecidedAt, VerificationCheckResponse[] Checks);

/// <summary>
/// The user side of identity verification: open a case and read its status. There is deliberately no
/// endpoint here that changes a status: decisions come from document processing and reviewers,
/// which need staff authentication and are not built yet.
/// </summary>
public static class VerificationEndpoints
{
    public static void MapVerificationEndpoints(this IEndpointRouteBuilder app)
    {
        var group = app.MapGroup("/v1/identity/verifications").RequireAuthorization().WithTags("Identity verification");
        group.MapPost("/", Start).Produces<VerificationResponse>(201).ProducesProblem(400).ProducesProblem(409);
        group.MapGet("/current", Current).Produces<VerificationResponse>().ProducesProblem(404);
    }

    private static async Task<IResult> Start(StartVerificationRequest body, ClaimsPrincipal principal, HttpContext http,
        AuthenticDbContext db, AuditLog audit, TimeProvider time, CancellationToken ct)
    {
        if (!AuthEndpoints.TryGetIds(principal, out var userId, out var sessionId))
            return Problems.Of(401, "invalid_token", "Please sign in again.");
        var type = body.DocumentType?.Trim().ToLowerInvariant();
        if (type is null || !DocumentTypes.All.Contains(type))
            return Problems.Of(400, "invalid_document_type", $"Choose one of: {string.Join(", ", DocumentTypes.All)}.");

        await using var tx = await db.Database.BeginTransactionAsync(ct);
        var hasOpen = await db.VerificationCases.AnyAsync(c => c.UserId == userId &&
            (c.Status == VerificationStatus.Pending || c.Status == VerificationStatus.ManualReview), ct);
        if (hasOpen)
            return Problems.Of(409, "verification_in_progress", "You already have a verification in progress.");

        var vc = VerificationRules.NewCase(userId, type, time.GetUtcNow());
        db.VerificationCases.Add(vc);
        try
        {
            await db.SaveChangesAsync(ct);
        }
        catch (DbUpdateException e) when (e.InnerException is Npgsql.PostgresException { SqlState: "23505" })
        {
            // A parallel request opened a case first (unique index on open cases).
            return Problems.Of(409, "verification_in_progress", "You already have a verification in progress.");
        }
        await audit.AppendAsync("identity.verification_started", userId, sessionId,
            http.Connection.RemoteIpAddress?.ToString(), new { caseId = vc.Id, documentType = type }, ct);
        await tx.CommitAsync(ct);
        return Results.Created($"/v1/identity/verifications/{vc.Id}", ToResponse(vc));
    }

    private static async Task<IResult> Current(ClaimsPrincipal principal, AuthenticDbContext db, CancellationToken ct)
    {
        if (!AuthEndpoints.TryGetIds(principal, out var userId, out _))
            return Problems.Of(401, "invalid_token", "Please sign in again.");
        var vc = await db.VerificationCases.Include(c => c.Checks)
            .Where(c => c.UserId == userId).OrderByDescending(c => c.CreatedAt).FirstOrDefaultAsync(ct);
        return vc is null
            ? Problems.Of(404, "no_verification", "You haven't started an identity verification.")
            : Results.Ok(ToResponse(vc));
    }

    private static VerificationResponse ToResponse(VerificationCase c) =>
        new(c.Id, c.DocumentType, c.Status, c.CreatedAt, c.UpdatedAt, c.DecidedAt,
            c.Checks.OrderBy(x => Array.IndexOf(VerificationRules.RequiredChecks, x.Name))
                .Select(x => new VerificationCheckResponse(x.Name, x.Result)).ToArray());
}
