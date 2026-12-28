using System.Globalization;
using System.Security.Cryptography;
using System.Text;

namespace Authentic.Api.Approvals;

/// <summary>
/// Configuration section "Approvals": the services that may ask AUTHENTIC users to log in
/// ("relying parties", e.g. auth.diraco.com and the Diro banking app) and the link format.
/// Client secrets are stored only as SHA-256 hashes; the secrets themselves live with the client.
/// </summary>
public sealed class ApprovalOptions
{
    public const string Section = "Approvals";

    /// <summary>Base of the QR / universal link: {LinkBase}/{hash}/{id}/{token}/{code}.</summary>
    public string LinkBase { get; set; } = "https://id.authic.org";

    /// <summary>Custom URL scheme of the AUTHENTIC app, for same-device login: {AppScheme}://login/{hash}/{id}/{token}/{code}.</summary>
    public string AppScheme { get; set; } = "authentic";

    public TimeSpan RequestLifetime { get; set; } = TimeSpan.FromMinutes(2);

    public int MaxDeviceKeysPerUser { get; set; } = 10;

    /// <summary>
    /// A newly added iPhone can approve logins at once, but payments only after this delay
    /// (account-takeover protection, as banks do for new devices). Logging out and back in on the
    /// same iPhone keeps its trust: the same Secure Enclave key proves it is the same device.
    /// </summary>
    public TimeSpan NewDevicePaymentDelay { get; set; } = TimeSpan.FromHours(24);

    public List<RelyingPartyOptions> Clients { get; set; } = [];
}

public sealed class RelyingPartyOptions
{
    /// <summary>e.g. "diraco-web" or "diro-ios".</summary>
    public string Id { get; set; } = "";
    /// <summary>Shown to the user in AUTHENTIC: "Arabic Diraco".</summary>
    public string Name { get; set; } = "";
    /// <summary>Domain for the service logo in the app, e.g. "diraco.com".</summary>
    public string? Domain { get; set; }
    /// <summary>Lower-case hex SHA-256 of the client secret.</summary>
    public string SecretSha256 { get; set; } = "";
    /// <summary>Exact URLs the app may return to after a same-device approval.</summary>
    public List<string> ReturnUrls { get; set; } = [];
    /// <summary>
    /// The platforms this client signs people in for, when it is a shared sign-in server such as
    /// auth.diraco.com. The user then sees the platform they are logging in to, not the sign-in server.
    /// </summary>
    public List<PlatformOptions> Platforms { get; set; } = [];
}

/// <summary>One app or website behind a shared sign-in server. Its name comes from this configuration,
/// never from the request, so a service can't show the user a name that wasn't registered.</summary>
public sealed class PlatformOptions
{
    /// <summary>e.g. "diraco-pay-web": the app's client id at the sign-in server.</summary>
    public string Id { get; set; } = "";
    /// <summary>Shown to the user in AUTHENTIC: "Diraco Pay".</summary>
    public string Name { get; set; } = "";
    /// <summary>Domain for the logo and the approval screen; the client's own domain when not set.</summary>
    public string? Domain { get; set; }
}

/// <summary>A P-256 public key whose private half lives in the Secure Enclave of one of the user's iPhones.</summary>
public sealed class DeviceKey
{
    public Guid Id { get; set; }
    public Guid UserId { get; set; }
    /// <summary>Uncompressed X9.63 point (65 bytes, 0x04 || X || Y).</summary>
    public byte[] PublicKey { get; set; } = [];
    public string Name { get; set; } = "";
    public DateTimeOffset CreatedAt { get; set; }
    public DateTimeOffset? LastUsedAt { get; set; }
    public DateTimeOffset? RevokedAt { get; set; }

    /// <summary>The sign-in session the key works in. Approvals from any other session are refused,
    /// and ending the session (logout, "remove device", token theft) switches the key off.</summary>
    public Guid? SessionId { get; set; }

    /// <summary>logout | session_revoked | refresh_token_reuse | removed | replaced | migration</summary>
    public string? RevokeReason { get; set; }

    /// <summary>Since when this physical device counts as known; payments wait for
    /// <see cref="ApprovalOptions.NewDevicePaymentDelay"/> after this.</summary>
    public DateTimeOffset TrustedSince { get; set; }
}

public static class DeviceKeyRevocation
{
    public const string Logout = "logout";
    public const string SessionRevoked = "session_revoked";
    public const string RefreshTokenReuse = "refresh_token_reuse";
    public const string Removed = "removed";
    public const string Replaced = "replaced";

    /// <summary>Re-registering the same Secure Enclave key keeps its trust only after a normal logout
    /// or when it simply moves to a new session of the same user. Any security-driven end resets it.</summary>
    public static bool KeepsTrust(string? reason) => reason is null or Logout or Replaced;
}

/// <summary>
/// One "log in with AUTHENTIC" (or payment approval) request from a relying party.
/// The scan token is stored only as a hash. A decision is valid only with a Secure Enclave
/// signature over <see cref="ApprovalRules.Payload"/>, which contains every detail the user saw.
/// </summary>
public sealed class LoginRequest
{
    public Guid Id { get; set; }
    public string ClientId { get; set; } = "";
    /// <summary>The client's registered platform (<see cref="PlatformOptions.Id"/>) the login is for, if it named one.</summary>
    public string? Platform { get; set; }
    public string Channel { get; set; } = LoginChannel.Qr;
    public string ScanTokenHash { get; set; } = "";
    public string Code { get; set; } = "";
    public string Challenge { get; set; } = "";
    public string Status { get; set; } = LoginStatus.Pending;
    public DateTimeOffset CreatedAt { get; set; }
    public DateTimeOffset ExpiresAt { get; set; }
    public DateTimeOffset? ClaimedAt { get; set; }
    public DateTimeOffset? DecidedAt { get; set; }
    public Guid? UserId { get; set; }
    public Guid? DeviceKeyId { get; set; }
    public string? Signature { get; set; }
    public string? RequesterIp { get; set; }
    public string? RequesterUserAgent { get; set; }
    public string? RequesterLocation { get; set; }
    public decimal? Amount { get; set; }
    public string? Currency { get; set; }
    public string? Recipient { get; set; }
    public string? ReturnUrl { get; set; }
}

/// <summary>
/// A service (client) reported that a person's account is under review after a security event, for example
/// Diraco Pay blocking its Wireless Gateway after repeated failed pairings. While the flag is active the person
/// can't approve payments for that service (logins still work). The service clears it after its review, and it
/// ends on its own at <see cref="ExpiresAt"/>, at most 30 days after it was set.
/// </summary>
public sealed class ClientFlag
{
    public Guid Id { get; set; }
    public string ClientId { get; set; } = "";
    public Guid UserId { get; set; }
    /// <summary>The person's pairwise subject for this client: the client clears the flag with it.</summary>
    public string Subject { get; set; } = "";
    public string Reason { get; set; } = "";
    /// <summary>The client's own reference, for example its fraud case number.</summary>
    public string? Reference { get; set; }
    public Guid? LoginRequestId { get; set; }
    public DateTimeOffset CreatedAt { get; set; }
    public DateTimeOffset ExpiresAt { get; set; }
    public DateTimeOffset? ClearedAt { get; set; }
}

public static class LoginStatus
{
    public const string Pending = "pending";
    public const string Claimed = "claimed";
    public const string Approved = "approved";
    public const string Rejected = "rejected";
    /// <summary>Never stored: reported when an undecided request is past its expiry.</summary>
    public const string Expired = "expired";
}

public static class LoginChannel
{
    /// <summary>QR code on another screen (website).</summary>
    public const string Qr = "qr";
    /// <summary>Button in an app on the same phone.</summary>
    public const string App = "app";
    public static readonly string[] All = [Qr, App];
}

public static class ApprovalRules
{
    private const string CodeAlphabet = "ABCDEFGHJKMNPQRSTUVWXYZ23456789";

    /// <summary>Six characters without look-alikes (no 0/O, 1/I/L), shown on both screens.</summary>
    public static string NewCode() =>
        string.Concat(Enumerable.Range(0, 6).Select(_ => CodeAlphabet[RandomNumberGenerator.GetInt32(CodeAlphabet.Length)]));

    public static string DisplayCode(string code) => code.Length == 6 ? $"{code[..3]}-{code[3..]}" : code;

    /// <summary>Integrity check of the link's own fields (catches a damaged or hand-edited link).</summary>
    public static string LinkHash(Guid id, string token, string code) =>
        Base64Url(SHA256.HashData(Encoding.UTF8.GetBytes($"{id}:{token}:{code}")))[..16];

    public static string Link(string linkBase, string hash, Guid id, string token, string code) =>
        $"{linkBase.TrimEnd('/')}/{hash}/{id}/{token}/{code}";

    public static string AppLink(string scheme, string hash, Guid id, string token, string code) =>
        $"{scheme}://login/{hash}/{id}/{token}/{code}";

    public static string Base64Url(byte[] bytes) =>
        Convert.ToBase64String(bytes).TrimEnd('=').Replace('+', '-').Replace('/', '_');

    public static string AmountString(decimal amount) => amount.ToString("F2", CultureInfo.InvariantCulture);

    /// <summary>
    /// The exact text the device signs. Built from the stored request, so a signature for one
    /// request (or one amount, currency or recipient) can never approve another.
    /// </summary>
    public static string Payload(LoginRequest r, string decision)
    {
        var transaction = r.Amount is null ? "none" : $"{AmountString(r.Amount.Value)} {r.Currency} to {r.Recipient}";
        return string.Join('\n',
            "AUTHENTIC-APPROVAL-v1",
            $"id={r.Id}",
            $"client={r.ClientId}",
            $"code={r.Code}",
            $"challenge={r.Challenge}",
            $"transaction={transaction}",
            $"decision={decision}");
    }

    /// <summary>What the device signs when its key is registered (proof that it holds the private key).</summary>
    public static string RegistrationPayload(byte[] publicKey) =>
        "AUTHENTIC-DEVICE-KEY-v1\n" + Convert.ToBase64String(publicKey);

    /// <summary>Imports an uncompressed P-256 point; null when it isn't a valid key on the curve.</summary>
    public static ECDsa? ImportPublicKey(byte[] x963)
    {
        if (x963.Length != 65 || x963[0] != 0x04) return null;
        try
        {
            return ECDsa.Create(new ECParameters
            {
                Curve = ECCurve.NamedCurves.nistP256,
                Q = new ECPoint { X = x963[1..33], Y = x963[33..65] },
            });
        }
        catch (CryptographicException)
        {
            return null;
        }
    }

    /// <summary>Verifies a DER (X9.62) ECDSA-SHA256 signature, as produced by the Secure Enclave.</summary>
    public static bool Verify(byte[] publicKey, string payload, string signatureBase64)
    {
        byte[] signature;
        try
        {
            signature = Convert.FromBase64String(signatureBase64);
        }
        catch (FormatException)
        {
            return false;
        }
        using var key = ImportPublicKey(publicKey);
        if (key is null) return false;
        try
        {
            return key.VerifyData(Encoding.UTF8.GetBytes(payload), signature, HashAlgorithmName.SHA256,
                DSASignatureFormat.Rfc3279DerSequence);
        }
        catch (CryptographicException)
        {
            return false;
        }
    }

    /// <summary>Text the user reads in the app may not contain control characters (they could hide lines).</summary>
    public static bool IsPlainText(string? value, int max) =>
        value is null || (value.Length <= max && !value.Any(char.IsControl));

    /// <summary>Pairwise subject: the same user gets a different, stable id at each service.</summary>
    public static string PairwiseSubject(byte[] pepper, string clientId, Guid userId) =>
        Convert.ToHexString(HMACSHA256.HashData(pepper, Encoding.UTF8.GetBytes($"subject:{clientId}:{userId}"))).ToLowerInvariant()[..32];
}
