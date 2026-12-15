namespace Authentic.Api.Passkeys;

/// <summary>Configuration section "Passkeys" (WebAuthn relying party).</summary>
public sealed class PasskeyOptions
{
    public const string Section = "Passkeys";

    /// <summary>Relying party id. The iOS app needs <c>webcredentials:{RpId}</c> in its associated domains.</summary>
    public string RpId { get; set; } = "authic.org";
    public string RpName { get; set; } = "AUTHENTIC";
    /// <summary>Allowed client-data origins. For passkeys created by the iOS app this is <c>https://{RpId}</c>.</summary>
    public string[] Origins { get; set; } = ["https://authic.org"];
    /// <summary>How long a registration or sign-in ceremony may take.</summary>
    public TimeSpan CeremonyLifetime { get; set; } = TimeSpan.FromMinutes(5);
    /// <summary>Wrong passkey answers before a sign-in ticket is burnt.</summary>
    public int MaxAttemptsPerTicket { get; set; } = 3;
    public int MaxPasskeysPerUser { get; set; } = 10;
}

/// <summary>A user's passkey. Only the public key is stored.</summary>
public sealed class Passkey
{
    public Guid Id { get; set; }
    public Guid UserId { get; set; }
    public byte[] CredentialId { get; set; } = [];
    public byte[] PublicKey { get; set; } = [];
    public long SignCount { get; set; }
    public string? Transports { get; set; }
    public bool IsBackupEligible { get; set; }
    public bool IsBackedUp { get; set; }
    public string Name { get; set; } = "Passkey";
    public DateTimeOffset CreatedAt { get; set; }
    public DateTimeOffset? LastUsedAt { get; set; }
    public DateTimeOffset? RevokedAt { get; set; }
}

/// <summary>
/// One WebAuthn ceremony: the options (with the challenge) the server sent, kept until the answer comes back.
/// A sign-in ceremony is only ever created after the email code was correct, so it doubles as the ticket
/// that proves the first factor.
/// </summary>
public sealed class PasskeyCeremony
{
    public Guid Id { get; set; }
    public string Kind { get; set; } = PasskeyCeremonyKind.SignIn;
    public Guid UserId { get; set; }
    /// <summary>Registration only: the session that asked, so another session can't finish it.</summary>
    public Guid? SessionId { get; set; }
    public string OptionsJson { get; set; } = "";
    public int Attempts { get; set; }
    public DateTimeOffset CreatedAt { get; set; }
    public DateTimeOffset ExpiresAt { get; set; }
    public DateTimeOffset? ConsumedAt { get; set; }
    public string? Ip { get; set; }
}

public static class PasskeyCeremonyKind
{
    public const string SignIn = "sign_in";
    public const string Register = "register";
}
