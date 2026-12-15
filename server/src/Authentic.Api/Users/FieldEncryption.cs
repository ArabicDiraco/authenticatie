using System.Security.Cryptography;
using System.Text;
using Microsoft.Extensions.Options;

namespace Authentic.Api.Users;

public sealed class UserDataOptions
{
    public const string Section = "UserData";

    /// <summary>Field-encryption keys by id, base64 of 32 random bytes. Old ids stay for reading after rotation.</summary>
    public Dictionary<string, string> FieldKeys { get; set; } = [];
    /// <summary>The key id new values are encrypted with.</summary>
    public string ActiveFieldKey { get; set; } = "";
    /// <summary>Days between a deletion request and the deletion (the user can cancel meanwhile).</summary>
    public int DeletionGraceDays { get; set; } = 30;
    /// <summary>Export and deletion need a sign-in this recent (step-up).</summary>
    public TimeSpan StepUpWindow { get; set; } = TimeSpan.FromMinutes(10);
    /// <summary>Run the background job that carries out due deletion requests.</summary>
    public bool RunDeletionWorker { get; set; } = true;
    public TimeSpan DeletionWorkerInterval { get; set; } = TimeSpan.FromMinutes(15);
}

/// <summary>
/// AES-256-GCM encryption for personal fields (names, date of birth) at the application level, on
/// top of the database's own disk encryption. Each value gets a fresh 96-bit nonce; the user id and
/// field name are bound as associated data, so a ciphertext copied to another user or field fails.
/// Format: <c>keyId:base64(nonce | ciphertext | tag)</c>.
/// Outside Development the keys must be configured, like the token signing key.
/// </summary>
public sealed class FieldEncryption
{
    private const int NonceSize = 12, TagSize = 16;
    private readonly Dictionary<string, byte[]> _keys;
    private readonly string _active;

    public FieldEncryption(IOptions<UserDataOptions> options, IHostEnvironment environment, ILogger<FieldEncryption> logger)
    {
        var o = options.Value;
        var isDevelopment = environment.IsDevelopment() || environment.IsEnvironment("Testing");
        _keys = [];
        foreach (var (id, value) in o.FieldKeys)
        {
            if (string.IsNullOrWhiteSpace(id) || id.Contains(':'))
                throw new InvalidOperationException("UserData:FieldKeys ids must be non-empty and contain no ':'.");
            var key = Convert.FromBase64String(value);
            if (key.Length != 32)
                throw new InvalidOperationException($"UserData:FieldKeys:{id} must be 32 bytes (base64).");
            _keys[id] = key;
        }

        if (_keys.Count == 0 && isDevelopment)
        {
            _keys["dev"] = RandomNumberGenerator.GetBytes(32);
            _active = "dev";
            logger.LogWarning("UserData:FieldKeys is not set; using a temporary key (Development only). Encrypted profile fields become unreadable after a restart.");
            return;
        }
        if (_keys.Count == 0)
            throw new InvalidOperationException("UserData:FieldKeys and UserData:ActiveFieldKey must be configured outside Development.");
        if (!_keys.ContainsKey(o.ActiveFieldKey))
            throw new InvalidOperationException("UserData:ActiveFieldKey must name one of UserData:FieldKeys.");
        _active = o.ActiveFieldKey;
    }

    public string? Encrypt(string? plaintext, Guid userId, string field)
    {
        if (plaintext is null) return null;
        var nonce = RandomNumberGenerator.GetBytes(NonceSize);
        var data = Encoding.UTF8.GetBytes(plaintext);
        var output = new byte[NonceSize + data.Length + TagSize];
        nonce.CopyTo(output, 0);
        using var aes = new AesGcm(_keys[_active], TagSize);
        aes.Encrypt(nonce, data, output.AsSpan(NonceSize, data.Length), output.AsSpan(NonceSize + data.Length), Aad(userId, field));
        return _active + ":" + Convert.ToBase64String(output);
    }

    /// <summary>Throws <see cref="CryptographicException"/> if the value was changed, moved or the key is unknown.</summary>
    public string? Decrypt(string? stored, Guid userId, string field)
    {
        if (stored is null) return null;
        var split = stored.IndexOf(':');
        if (split <= 0 || !_keys.TryGetValue(stored[..split], out var key))
            throw new CryptographicException("Unknown field-encryption key.");
        var raw = Convert.FromBase64String(stored[(split + 1)..]);
        if (raw.Length < NonceSize + TagSize) throw new CryptographicException("Ciphertext too short.");
        var length = raw.Length - NonceSize - TagSize;
        var plain = new byte[length];
        using var aes = new AesGcm(key, TagSize);
        aes.Decrypt(raw.AsSpan(0, NonceSize), raw.AsSpan(NonceSize, length), raw.AsSpan(NonceSize + length), plain, Aad(userId, field));
        return Encoding.UTF8.GetString(plain);
    }

    private static byte[] Aad(Guid userId, string field) => Encoding.UTF8.GetBytes($"authentic:{userId:N}:{field}");
}
