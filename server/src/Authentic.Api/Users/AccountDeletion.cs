using Authentic.Api.Audit;
using Authentic.Api.Data;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;

namespace Authentic.Api.Users;

/// <summary>
/// Carries out deletion requests whose grace period has ended.
/// Erased: profile (names, date of birth), email addresses, passkeys and passkey ceremonies; every session,
/// refresh token and device key is switched off, so nothing can sign in as this user again.
/// Retained, without names or addresses: the user id, the hash-chained security log, consent records (proof of
/// what was agreed), identity-verification outcomes and payment/login approvals, because those can carry a legal
/// retention duty (AML, PSD2, GDPR art. 7(1)). How long they stay is a legal decision, see docs/PRIVACY.md.
/// </summary>
public sealed class AccountDeletion(AuthenticDbContext db, AuditLog audit, TimeProvider time)
{
    public const string RevokeReason = "account_deleted";

    /// <summary>Runs every due request. Safe to run on several servers at once: each request is claimed atomically.</summary>
    public async Task<int> RunDueAsync(CancellationToken ct = default)
    {
        var now = time.GetUtcNow();
        var due = await db.DeletionRequests.AsNoTracking()
            .Where(d => d.Status == DeletionStatus.Pending && d.ScheduledFor <= now)
            .OrderBy(d => d.ScheduledFor).Select(d => new { d.Id, d.UserId }).Take(100).ToListAsync(ct);

        var done = 0;
        foreach (var request in due)
        {
            await using var tx = await db.Database.BeginTransactionAsync(ct);
            var claimed = await db.DeletionRequests
                .Where(d => d.Id == request.Id && d.Status == DeletionStatus.Pending)
                .ExecuteUpdateAsync(s => s.SetProperty(d => d.Status, DeletionStatus.Completed).SetProperty(d => d.CompletedAt, now), ct);
            if (claimed == 0) continue;

            var userId = request.UserId;
            var sessionIds = await db.Sessions.Where(s => s.UserId == userId && s.RevokedAt == null).Select(s => s.Id).ToListAsync(ct);
            await RevokeSessionsAsync(db, sessionIds, RevokeReason, RevokeReason, now, ct);
            // Keys of sessions that had already ended are switched off too.
            await db.DeviceKeys.Where(k => k.UserId == userId && k.RevokedAt == null)
                .ExecuteUpdateAsync(s => s.SetProperty(k => k.RevokedAt, now).SetProperty(k => k.RevokeReason, RevokeReason), ct);
            await db.PasskeyCeremonies.Where(c => c.UserId == userId).ExecuteDeleteAsync(ct);
            await db.Passkeys.Where(p => p.UserId == userId).ExecuteDeleteAsync(ct);
            await db.RecoveryCodes.Where(c => c.UserId == userId).ExecuteDeleteAsync(ct);
            await db.UserProfiles.Where(p => p.UserId == userId).ExecuteDeleteAsync(ct);
            await db.GovAccess.Where(g => g.UserId == userId).ExecuteDeleteAsync(ct);
            await db.UserEmails.Where(e => e.UserId == userId).ExecuteDeleteAsync(ct);
            await db.Users.Where(u => u.Id == userId)
                .ExecuteUpdateAsync(s => s.SetProperty(u => u.Status, UserStatus.Deleted), ct);
            await audit.AppendAsync("account.deleted", userId, null, null, new { requestId = request.Id }, ct);
            await tx.CommitAsync(ct);
            done++;
        }
        return done;
    }

    /// <summary>Ends the given sessions with their refresh tokens and the device keys bound to them.</summary>
    public static async Task RevokeSessionsAsync(AuthenticDbContext db, IReadOnlyCollection<Guid> sessionIds, string sessionReason,
        string keyReason, DateTimeOffset now, CancellationToken ct)
    {
        if (sessionIds.Count == 0) return;
        await db.Sessions.Where(s => sessionIds.Contains(s.Id) && s.RevokedAt == null)
            .ExecuteUpdateAsync(s => s.SetProperty(x => x.RevokedAt, now).SetProperty(x => x.RevokeReason, sessionReason), ct);
        await db.RefreshTokens.Where(t => sessionIds.Contains(t.SessionId) && t.RevokedAt == null)
            .ExecuteUpdateAsync(s => s.SetProperty(t => t.RevokedAt, now), ct);
        await db.DeviceKeys.Where(k => k.SessionId != null && sessionIds.Contains(k.SessionId.Value) && k.RevokedAt == null)
            .ExecuteUpdateAsync(s => s.SetProperty(k => k.RevokedAt, now).SetProperty(k => k.RevokeReason, keyReason), ct);
    }
}

/// <summary>Runs <see cref="AccountDeletion"/> every few minutes.</summary>
public sealed class AccountDeletionWorker(IServiceScopeFactory scopes, IOptions<UserDataOptions> options,
    ILogger<AccountDeletionWorker> log) : BackgroundService
{
    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        if (!options.Value.RunDeletionWorker) return;
        using var timer = new PeriodicTimer(options.Value.DeletionWorkerInterval);
        do
        {
            try
            {
                using var scope = scopes.CreateScope();
                var count = await scope.ServiceProvider.GetRequiredService<AccountDeletion>().RunDueAsync(stoppingToken);
                if (count > 0) log.LogInformation("Deleted {Count} account(s) after their grace period.", count);
            }
            catch (Exception e) when (e is not OperationCanceledException)
            {
                log.LogError(e, "Account deletion run failed; it is retried on the next run.");
            }
        } while (await timer.WaitForNextTickAsync(stoppingToken));
    }
}
