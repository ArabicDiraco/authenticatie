using System.Security.Claims;
using System.Security.Cryptography;
using Authentic.Api.Auth;
using Authentic.Api.Data;
using Authentic.Api.Users;
using Microsoft.EntityFrameworkCore;

namespace Authentic.Api.Gov;

/// <summary>Gov status of the signed-in user. <c>FirstName</c> is from the profile (null if not set).</summary>
public sealed record GovStatusResponse(string Status, string IrpId, string? FirstName, DateTimeOffset GrantedAt);

/// <summary>
/// Gov Connect is for users with government status only. The app shows the Gov Connect screen only
/// after this endpoint answers 200; every other user gets 403 <c>gov_status_required</c>.
/// </summary>
public static class GovEndpoints
{
    public static void MapGovEndpoints(this IEndpointRouteBuilder app)
    {
        app.MapGet("/v1/gov/me", Me).RequireAuthorization().WithTags("Gov")
            .WithSummary("Gov status of the signed-in user")
            .Produces<GovStatusResponse>().ProducesProblem(401).ProducesProblem(403);
    }

    private static async Task<IResult> Me(ClaimsPrincipal principal, AuthenticDbContext db, FieldEncryption crypto,
        CancellationToken ct)
    {
        if (!AuthEndpoints.TryGetIds(principal, out var userId, out _))
            return Problems.Of(401, "invalid_token", "Please sign in again.");

        var access = await db.GovAccess.AsNoTracking()
            .SingleOrDefaultAsync(g => g.UserId == userId && g.RevokedAt == null, ct);
        var userActive = await db.Users.AnyAsync(u => u.Id == userId && u.Status == UserStatus.Active, ct);
        if (access is null || !userActive)
            return Problems.Of(403, "gov_status_required", "Gov Connect is only for accounts with government status.");

        string? firstName = null;
        var enc = await db.UserProfiles.Where(p => p.UserId == userId).Select(p => p.FirstNameEnc).SingleOrDefaultAsync(ct);
        try { firstName = crypto.Decrypt(enc, userId, "first_name"); }
        catch (CryptographicException) { /* the greeting falls back to no name */ }

        return Results.Ok(new GovStatusResponse("active", access.IrpId, firstName, access.GrantedAt));
    }
}
