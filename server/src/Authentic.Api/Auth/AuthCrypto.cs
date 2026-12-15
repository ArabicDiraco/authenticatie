using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;

namespace Authentic.Api.Auth;

/// <summary>Small, well-tested primitives. All randomness comes from <see cref="RandomNumberGenerator"/>.</summary>
public static partial class AuthCrypto
{
    /// <summary>Uniformly random numeric code, zero-padded (e.g. "048213").</summary>
    public static string GenerateNumericCode(int length)
    {
        if (length is < 4 or > 9) throw new ArgumentOutOfRangeException(nameof(length));
        var max = (int)Math.Pow(10, length);
        return RandomNumberGenerator.GetInt32(0, max).ToString().PadLeft(length, '0');
    }

    /// <summary>Lower-case hex HMAC-SHA256.</summary>
    public static string Hmac(byte[] key, string value) =>
        Convert.ToHexString(HMACSHA256.HashData(key, Encoding.UTF8.GetBytes(value))).ToLowerInvariant();

    public static string Sha256Hex(string value) =>
        Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(value))).ToLowerInvariant();

    /// <summary>Constant-time comparison of two hex digests.</summary>
    public static bool HexEquals(string a, string b) =>
        CryptographicOperations.FixedTimeEquals(Encoding.ASCII.GetBytes(a), Encoding.ASCII.GetBytes(b));

    /// <summary>256-bit opaque token, base64url without padding.</summary>
    public static string NewOpaqueToken() =>
        Convert.ToBase64String(RandomNumberGenerator.GetBytes(32)).TrimEnd('=').Replace('+', '-').Replace('/', '_');

    public static string DestinationKey(string channel, string normalizedDestination) => $"{channel}:{normalizedDestination}";

    public static string CodeKey(string channel, string normalizedDestination, string code) => $"{channel}:{normalizedDestination}:{code}";

    /// <summary>Trim + lower-case. Returns null when the address is not plausible.</summary>
    public static string? NormalizeEmail(string? email)
    {
        if (string.IsNullOrWhiteSpace(email)) return null;
        var normalized = email.Trim().ToLowerInvariant();
        if (normalized.Length > 254 || !EmailPattern().IsMatch(normalized)) return null;
        return normalized;
    }

    public static bool IsNumericCode(string? code, int length) =>
        code is not null && code.Length == length && code.All(char.IsAsciiDigit);

    // Same rule as the iOS app's EmailValidator.
    [GeneratedRegex(@"^[^\s@]+@[^\s@]+\.[^\s@]{2,}$")]
    private static partial Regex EmailPattern();
}
