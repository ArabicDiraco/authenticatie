using System.Buffers.Binary;
using System.Formats.Cbor;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace Authentic.Api.Tests.Infrastructure;

/// <summary>
/// A software WebAuthn authenticator (P-256, "none" attestation) that answers the server's real options,
/// byte for byte as an iPhone passkey would. Test-only.
/// </summary>
public sealed class SoftwarePasskey : IDisposable
{
    private readonly ECDsa _key = ECDsa.Create(ECCurve.NamedCurves.nistP256);
    public byte[] CredentialId { get; } = RandomNumberGenerator.GetBytes(16);
    public string RpId { get; init; } = "authic.org";
    public string Origin { get; init; } = "https://authic.org";
    public uint Counter { get; set; }
    /// <summary>Set by <see cref="Create"/> from the options' user.id.</summary>
    public byte[] UserHandle { get; private set; } = [];

    public void Dispose() => _key.Dispose();

    /// <summary>Answer for POST /v1/passkeys/register.</summary>
    public JsonObject Create(JsonElement options)
    {
        var challenge = options.GetProperty("challenge").GetString()!;
        UserHandle = FromB64Url(options.GetProperty("user").GetProperty("id").GetString()!);
        var clientData = ClientData("webauthn.create", challenge);

        var p = _key.ExportParameters(false);
        var cose = new CborWriter(CborConformanceMode.Ctap2Canonical);
        cose.WriteStartMap(5);
        cose.WriteInt32(1); cose.WriteInt32(2);     // kty: EC2
        cose.WriteInt32(3); cose.WriteInt32(-7);    // alg: ES256
        cose.WriteInt32(-1); cose.WriteInt32(1);    // crv: P-256
        cose.WriteInt32(-2); cose.WriteByteString(p.Q.X!);
        cose.WriteInt32(-3); cose.WriteByteString(p.Q.Y!);
        cose.WriteEndMap();

        var authData = new List<byte>();
        authData.AddRange(SHA256.HashData(Encoding.UTF8.GetBytes(RpId)));
        authData.Add(0x01 | 0x04 | 0x08 | 0x10 | 0x40);   // UP, UV, BE, BS, AT
        authData.AddRange(BigEndian(Counter));
        authData.AddRange(new byte[16]);                    // AAGUID
        authData.Add((byte)(CredentialId.Length >> 8)); authData.Add((byte)CredentialId.Length);
        authData.AddRange(CredentialId);
        authData.AddRange(cose.Encode());

        var att = new CborWriter(CborConformanceMode.Ctap2Canonical);
        att.WriteStartMap(3);
        att.WriteTextString("fmt"); att.WriteTextString("none");
        att.WriteTextString("attStmt"); att.WriteStartMap(0); att.WriteEndMap();
        att.WriteTextString("authData"); att.WriteByteString(authData.ToArray());
        att.WriteEndMap();

        return new JsonObject
        {
            ["id"] = B64Url(CredentialId), ["rawId"] = B64Url(CredentialId), ["type"] = "public-key",
            ["response"] = new JsonObject
            {
                ["clientDataJSON"] = B64Url(clientData), ["attestationObject"] = B64Url(att.Encode()),
                ["transports"] = new JsonArray("internal", "hybrid"),
            },
            ["clientExtensionResults"] = new JsonObject(),
        };
    }

    /// <summary>Answer for POST /v1/auth/passkey.</summary>
    public JsonObject Sign(JsonElement options, bool userVerified = true)
    {
        var challenge = options.GetProperty("challenge").GetString()!;
        var clientData = ClientData("webauthn.get", challenge);
        Counter++;
        var authData = new List<byte>();
        authData.AddRange(SHA256.HashData(Encoding.UTF8.GetBytes(RpId)));
        authData.Add((byte)(0x01 | (userVerified ? 0x04 : 0) | 0x08 | 0x10));
        authData.AddRange(BigEndian(Counter));
        var signed = authData.Concat(SHA256.HashData(clientData)).ToArray();
        var signature = _key.SignData(signed, HashAlgorithmName.SHA256, DSASignatureFormat.Rfc3279DerSequence);

        return new JsonObject
        {
            ["id"] = B64Url(CredentialId), ["rawId"] = B64Url(CredentialId), ["type"] = "public-key",
            ["response"] = new JsonObject
            {
                ["authenticatorData"] = B64Url(authData.ToArray()), ["clientDataJSON"] = B64Url(clientData),
                ["signature"] = B64Url(signature), ["userHandle"] = B64Url(UserHandle),
            },
            ["clientExtensionResults"] = new JsonObject(),
        };
    }

    private byte[] ClientData(string type, string challenge) =>
        JsonSerializer.SerializeToUtf8Bytes(new { type, challenge, origin = Origin, crossOrigin = false });

    private static byte[] BigEndian(uint value)
    {
        var bytes = new byte[4];
        BinaryPrimitives.WriteUInt32BigEndian(bytes, value);
        return bytes;
    }

    public static string B64Url(byte[] bytes) => Convert.ToBase64String(bytes).TrimEnd('=').Replace('+', '-').Replace('/', '_');

    public static byte[] FromB64Url(string s)
    {
        s = s.Replace('-', '+').Replace('_', '/');
        return Convert.FromBase64String(s.PadRight(s.Length + (4 - s.Length % 4) % 4, '='));
    }
}
