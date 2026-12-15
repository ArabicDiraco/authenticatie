namespace Authentic.Api.Auth;

/// <summary>Configuration section "Auth". Secrets come from environment variables or a secrets manager, never from source.</summary>
public sealed class AuthOptions
{
    public const string Section = "Auth";

    public string Issuer { get; set; } = "https://auth.authentic.local";
    public string Audience { get; set; } = "authentic-ios";

    /// <summary>ECDSA P-256 private key (PEM) used to sign access tokens (ES256). Required outside Development.</summary>
    public string? SigningKeyPem { get; set; }

    /// <summary>Base64 secret (at least 32 bytes) used to HMAC one-time codes and destinations. Required outside Development.</summary>
    public string? OtpPepper { get; set; }

    public int CodeLength { get; set; } = 6;
    public TimeSpan CodeLifetime { get; set; } = TimeSpan.FromMinutes(10);
    public int MaxAttemptsPerCode { get; set; } = 5;
    public int MaxSendsPerDestinationPerHour { get; set; } = 5;
    public int MaxSendsPerIpPerHour { get; set; } = 20;

    public TimeSpan AccessTokenLifetime { get; set; } = TimeSpan.FromMinutes(10);
    public TimeSpan RefreshTokenLifetime { get; set; } = TimeSpan.FromDays(30);
}
