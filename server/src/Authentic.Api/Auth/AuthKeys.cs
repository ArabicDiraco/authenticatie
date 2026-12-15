using System.Security.Cryptography;
using Microsoft.Extensions.Options;
using Microsoft.IdentityModel.Tokens;

namespace Authentic.Api.Auth;

/// <summary>
/// Holds the access-token signing key and the OTP pepper.
/// Outside Development both must be configured; the app refuses to start otherwise,
/// so a production server can never run with throwaway keys.
/// </summary>
public sealed class AuthKeys
{
    public ECDsaSecurityKey SigningKey { get; }
    public byte[] OtpPepper { get; }

    public AuthKeys(IOptions<AuthOptions> options, IHostEnvironment environment, ILogger<AuthKeys> logger)
    {
        var o = options.Value;
        var isDevelopment = environment.IsDevelopment() || environment.IsEnvironment("Testing");

        var ecdsa = ECDsa.Create();
        if (!string.IsNullOrWhiteSpace(o.SigningKeyPem))
        {
            ecdsa.ImportFromPem(o.SigningKeyPem);
            if (ecdsa.KeySize != 256)
                throw new InvalidOperationException("Auth:SigningKeyPem must be an ECDSA P-256 key.");
        }
        else if (isDevelopment)
        {
            ecdsa = ECDsa.Create(ECCurve.NamedCurves.nistP256);
            logger.LogWarning("Auth:SigningKeyPem is not set; using a temporary signing key (Development only). Tokens stop working after a restart.");
        }
        else
        {
            throw new InvalidOperationException("Auth:SigningKeyPem must be configured outside Development.");
        }

        var parameters = ecdsa.ExportParameters(false);
        var keyId = Convert.ToHexString(SHA256.HashData([.. parameters.Q.X!, .. parameters.Q.Y!]))[..16].ToLowerInvariant();
        SigningKey = new ECDsaSecurityKey(ecdsa) { KeyId = keyId };

        if (!string.IsNullOrWhiteSpace(o.OtpPepper))
        {
            OtpPepper = Convert.FromBase64String(o.OtpPepper);
            if (OtpPepper.Length < 32)
                throw new InvalidOperationException("Auth:OtpPepper must be at least 32 bytes (base64).");
        }
        else if (isDevelopment)
        {
            OtpPepper = RandomNumberGenerator.GetBytes(32);
            logger.LogWarning("Auth:OtpPepper is not set; using a temporary pepper (Development only).");
        }
        else
        {
            throw new InvalidOperationException("Auth:OtpPepper must be configured outside Development.");
        }
    }
}
