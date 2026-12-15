using System.Text;
using System.Text.Json;
using Authentic.Api.Auth;
using Authentic.Api.Data;
using Microsoft.EntityFrameworkCore;

namespace Authentic.Api.Audit;

/// <summary>
/// Append-only security log. Each event stores the hash of the previous one, so any
/// later edit or deletion breaks the chain and is detected by <see cref="VerifyChainAsync"/>.
/// Must be called inside the caller's database transaction.
/// </summary>
public sealed class AuditLog(AuthenticDbContext db, TimeProvider time)
{
    // Serialises appends so the chain has a single order.
    private const long ChainLockKey = 0x41_55_54_48; // "AUTH"

    public async Task AppendAsync(string action, Guid? userId = null, Guid? sessionId = null,
        string? ip = null, object? details = null, CancellationToken ct = default)
    {
        if (db.Database.CurrentTransaction is null)
            throw new InvalidOperationException("Audit events must be written inside a transaction.");

        await db.Database.ExecuteSqlInterpolatedAsync($"SELECT pg_advisory_xact_lock({ChainLockKey})", ct);

        var prevHash = await db.AuditEvents
            .OrderByDescending(e => e.Id)
            .Select(e => e.Hash)
            .FirstOrDefaultAsync(ct) ?? "";

        var occurredAt = TruncateToMicroseconds(time.GetUtcNow());
        var detailsJson = details is null ? null : JsonSerializer.Serialize(details, JsonOptions);
        var detailsDoc = detailsJson is null ? null : JsonDocument.Parse(detailsJson);

        var evt = new AuditEvent
        {
            OccurredAt = occurredAt,
            Action = action,
            UserId = userId,
            SessionId = sessionId,
            Ip = ip,
            Details = detailsDoc,
            PrevHash = prevHash,
        };
        evt.Hash = ComputeHash(evt);
        db.AuditEvents.Add(evt);
        await db.SaveChangesAsync(ct);
    }

    /// <summary>Recomputes every hash. Returns the id of the first broken event, or null if the chain is intact.</summary>
    public async Task<long?> VerifyChainAsync(CancellationToken ct = default)
    {
        var prev = "";
        await foreach (var evt in db.AuditEvents.AsNoTracking().OrderBy(e => e.Id).AsAsyncEnumerable().WithCancellation(ct))
        {
            if (evt.PrevHash != prev || evt.Hash != ComputeHash(evt)) return evt.Id;
            prev = evt.Hash;
        }
        return null;
    }

    public static string ComputeHash(AuditEvent e)
    {
        var canonical = string.Join('|',
            e.PrevHash,
            e.OccurredAt.UtcTicks,
            e.Action,
            e.UserId?.ToString() ?? "",
            e.SessionId?.ToString() ?? "",
            e.Ip ?? "",
            e.Details is null ? "" : Canonicalize(e.Details.RootElement));
        return AuthCrypto.Sha256Hex(canonical);
    }

    /// <summary>JSON with sorted keys and no whitespace, so the hash survives PostgreSQL's jsonb re-ordering.</summary>
    public static string Canonicalize(JsonElement element)
    {
        var sb = new StringBuilder();
        Write(element);
        return sb.ToString();

        void Write(JsonElement el)
        {
            switch (el.ValueKind)
            {
                case JsonValueKind.Object:
                    sb.Append('{');
                    var first = true;
                    foreach (var p in el.EnumerateObject().OrderBy(p => p.Name, StringComparer.Ordinal))
                    {
                        if (!first) sb.Append(',');
                        first = false;
                        sb.Append(JsonSerializer.Serialize(p.Name)).Append(':');
                        Write(p.Value);
                    }
                    sb.Append('}');
                    break;
                case JsonValueKind.Array:
                    sb.Append('[');
                    var i = 0;
                    foreach (var item in el.EnumerateArray())
                    {
                        if (i++ > 0) sb.Append(',');
                        Write(item);
                    }
                    sb.Append(']');
                    break;
                case JsonValueKind.String:
                    sb.Append(JsonSerializer.Serialize(el.GetString()));
                    break;
                default:
                    sb.Append(el.GetRawText());
                    break;
            }
        }
    }

    // PostgreSQL stores microseconds; truncate so the hash matches after a round trip.
    private static DateTimeOffset TruncateToMicroseconds(DateTimeOffset t) =>
        new(t.UtcTicks - t.UtcTicks % 10, TimeSpan.Zero);

    private static readonly JsonSerializerOptions JsonOptions = new(JsonSerializerDefaults.Web);
}
