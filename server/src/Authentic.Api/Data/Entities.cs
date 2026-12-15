using System.Text.Json;

namespace Authentic.Api.Data;

// Identity module (schema "identity")

public sealed class User
{
    public Guid Id { get; set; }
    public string Status { get; set; } = UserStatus.Active;
    public DateTimeOffset CreatedAt { get; set; }
    public List<UserEmail> Emails { get; set; } = [];
}

public static class UserStatus
{
    public const string Active = "active";
    public const string Blocked = "blocked";
    /// <summary>Personal data erased after a deletion request; the id remains for retained records.</summary>
    public const string Deleted = "deleted";
}

public sealed class UserEmail
{
    public Guid Id { get; set; }
    public Guid UserId { get; set; }
    public User User { get; set; } = null!;
    /// <summary>Trimmed and lower-cased; unique.</summary>
    public string EmailNormalized { get; set; } = "";
    public bool IsPrimary { get; set; }
    public bool PrefersContact { get; set; }
    public DateTimeOffset? VerifiedAt { get; set; }
    public DateTimeOffset CreatedAt { get; set; }
}

// Authentication module (schema "auth")

/// <summary>A one-time code sent by email (later also SMS). The code itself is never stored.</summary>
public sealed class OtpChallenge
{
    public Guid Id { get; set; }
    public string Channel { get; set; } = OtpChannel.Email;
    /// <summary>HMAC of the destination, so challenges can be looked up without storing the address in plaintext.</summary>
    public string DestinationHash { get; set; } = "";
    /// <summary>HMAC of destination + code.</summary>
    public string CodeHash { get; set; } = "";
    public bool PrefersContact { get; set; }
    public int Attempts { get; set; }
    public int MaxAttempts { get; set; }
    public DateTimeOffset CreatedAt { get; set; }
    public DateTimeOffset ExpiresAt { get; set; }
    public DateTimeOffset? ConsumedAt { get; set; }
    public string? RequestIp { get; set; }
}

public static class OtpChannel
{
    public const string Email = "email";
}

public sealed class Session
{
    public Guid Id { get; set; }
    public Guid UserId { get; set; }
    public User User { get; set; } = null!;
    public DateTimeOffset CreatedAt { get; set; }
    public DateTimeOffset LastSeenAt { get; set; }
    public string? Ip { get; set; }
    public string? UserAgent { get; set; }
    public DateTimeOffset? RevokedAt { get; set; }
    public string? RevokeReason { get; set; }
}

/// <summary>
/// Opaque refresh token, stored only as a SHA-256 hash. Every use rotates it: the used token
/// gets <see cref="UsedAt"/> and a child is issued in the same family. Presenting a used
/// token again revokes the whole family and the session (reuse detection).
/// </summary>
public sealed class RefreshToken
{
    public Guid Id { get; set; }
    public Guid SessionId { get; set; }
    public Session Session { get; set; } = null!;
    public Guid FamilyId { get; set; }
    public Guid? ParentId { get; set; }
    public string TokenHash { get; set; } = "";
    public DateTimeOffset CreatedAt { get; set; }
    public DateTimeOffset ExpiresAt { get; set; }
    public DateTimeOffset? UsedAt { get; set; }
    public DateTimeOffset? RevokedAt { get; set; }
}

// Audit module (schema "audit")

/// <summary>Append-only, hash-chained security event.</summary>
public sealed class AuditEvent
{
    public long Id { get; set; }
    public DateTimeOffset OccurredAt { get; set; }
    public string Action { get; set; } = "";
    public Guid? UserId { get; set; }
    public Guid? SessionId { get; set; }
    public string? Ip { get; set; }
    public JsonDocument? Details { get; set; }
    public string PrevHash { get; set; } = "";
    public string Hash { get; set; } = "";
}
