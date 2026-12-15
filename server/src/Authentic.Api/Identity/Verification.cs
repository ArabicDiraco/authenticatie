namespace Authentic.Api.Identity;

/// <summary>
/// An identity-document verification for one user. The status starts at <c>pending</c> and can only
/// become <c>verified</c> through <see cref="VerificationRules.Decide"/>, which requires every
/// required check to have passed; the database enforces the same rule with a trigger.
/// OCR output alone never moves a case: it only fills in data for review.
/// </summary>
public sealed class VerificationCase
{
    public Guid Id { get; set; }
    public Guid UserId { get; set; }
    public string DocumentType { get; set; } = "";
    public string Status { get; set; } = VerificationStatus.Pending;
    public DateTimeOffset CreatedAt { get; set; }
    public DateTimeOffset UpdatedAt { get; set; }
    public DateTimeOffset? DecidedAt { get; set; }
    public string? DecisionReason { get; set; }
    public List<VerificationCheck> Checks { get; set; } = [];
}

public sealed class VerificationCheck
{
    public Guid Id { get; set; }
    public Guid CaseId { get; set; }
    public string Name { get; set; } = "";
    public string Result { get; set; } = CheckResult.Pending;
    public DateTimeOffset UpdatedAt { get; set; }
}

public static class VerificationStatus
{
    public const string Pending = "pending";
    public const string ManualReview = "manual_review";
    public const string Verified = "verified";
    public const string Rejected = "rejected";

    public static bool IsOpen(string status) => status is Pending or ManualReview;
}

public static class CheckResult
{
    public const string Pending = "pending";
    public const string Passed = "passed";
    public const string Failed = "failed";
}

public static class DocumentTypes
{
    public static readonly string[] All = ["passport", "uae_emirates_id", "european_id", "driving_licence", "residence_permit"];
}

public sealed class VerificationRuleException(string message) : InvalidOperationException(message);

public static class VerificationRules
{
    /// <summary>All of these must be <c>passed</c> before a case can be verified.</summary>
    public static readonly string[] RequiredChecks = ["document_authenticity", "data_consistency", "liveness", "face_match"];

    private static readonly Dictionary<string, string[]> AllowedTransitions = new()
    {
        [VerificationStatus.Pending] = [VerificationStatus.ManualReview, VerificationStatus.Rejected],
        [VerificationStatus.ManualReview] = [VerificationStatus.Verified, VerificationStatus.Rejected],
        [VerificationStatus.Verified] = [],
        [VerificationStatus.Rejected] = [],
    };

    public static VerificationCase NewCase(Guid userId, string documentType, DateTimeOffset now)
    {
        var id = Guid.NewGuid();
        return new VerificationCase
        {
            Id = id, UserId = userId, DocumentType = documentType, CreatedAt = now, UpdatedAt = now,
            Checks = RequiredChecks.Select(name => new VerificationCheck
            {
                Id = Guid.NewGuid(), CaseId = id, Name = name, UpdatedAt = now,
            }).ToList(),
        };
    }

    /// <summary>Moves a case to <paramref name="status"/>, or throws when the rules don't allow it.</summary>
    public static void Decide(VerificationCase c, string status, string? reason, DateTimeOffset now)
    {
        if (!AllowedTransitions.TryGetValue(c.Status, out var next) || !next.Contains(status))
            throw new VerificationRuleException($"A {c.Status} case cannot become {status}.");

        if (status == VerificationStatus.Verified)
        {
            var notPassed = RequiredChecks
                .Where(name => c.Checks.SingleOrDefault(x => x.Name == name)?.Result != CheckResult.Passed)
                .ToList();
            if (notPassed.Count > 0)
                throw new VerificationRuleException($"Cannot verify: {string.Join(", ", notPassed)} not passed.");
        }

        if (status == VerificationStatus.Rejected && string.IsNullOrWhiteSpace(reason))
            throw new VerificationRuleException("A rejection needs a reason.");

        c.Status = status;
        c.DecisionReason = reason;
        c.UpdatedAt = now;
        if (status is VerificationStatus.Verified or VerificationStatus.Rejected) c.DecidedAt = now;
    }
}
