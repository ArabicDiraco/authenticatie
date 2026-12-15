namespace Authentic.Api.Users;

/// <summary>
/// The user's own profile. Names and date of birth are stored encrypted with <see cref="FieldEncryption"/>;
/// language and time zone are not sensitive and stay readable for the server (emails, notifications).
/// </summary>
public sealed class UserProfile
{
    public Guid UserId { get; set; }
    public string? FirstNameEnc { get; set; }
    public string? MiddleNameEnc { get; set; }
    public string? LastNameEnc { get; set; }
    /// <summary>ISO 8601 date (yyyy-MM-dd), encrypted.</summary>
    public string? DateOfBirthEnc { get; set; }
    public string? PreferredLanguage { get; set; }
    public string? TimeZone { get; set; }
    public DateTimeOffset CreatedAt { get; set; }
    public DateTimeOffset UpdatedAt { get; set; }
}

/// <summary>
/// Append-only consent record: every change is a new row, so the history shows what the user agreed to,
/// under which policy version and when. The current state of a purpose is its latest row.
/// </summary>
public sealed class UserConsent
{
    public long Id { get; set; }
    public Guid UserId { get; set; }
    public string Purpose { get; set; } = "";
    public bool Granted { get; set; }
    public string PolicyVersion { get; set; } = "";
    public DateTimeOffset RecordedAt { get; set; }
    public string? Ip { get; set; }
}

public static class ConsentPurpose
{
    public const string Marketing = "marketing";
    public const string Analytics = "analytics";
    public const string DataSharingDiraco = "data_sharing_diraco";

    public static readonly string[] All = [Marketing, Analytics, DataSharingDiraco];
}

/// <summary>A request to delete the account, carried out after a grace period unless cancelled.</summary>
public sealed class DeletionRequest
{
    public Guid Id { get; set; }
    public Guid UserId { get; set; }
    public string Status { get; set; } = DeletionStatus.Pending;
    public DateTimeOffset RequestedAt { get; set; }
    public DateTimeOffset ScheduledFor { get; set; }
    public DateTimeOffset? CancelledAt { get; set; }
    public DateTimeOffset? CompletedAt { get; set; }
}

public static class DeletionStatus
{
    public const string Pending = "pending";
    public const string Cancelled = "cancelled";
    public const string Completed = "completed";
}
