# Encryption in AUTHENTIC

What is encrypted, how, and what "encrypting the code" can and can't mean.

## In transit

| Link | Protection |
|---|---|
| App → API | TLS 1.2+ (App Transport Security, no exceptions) **plus public-key pinning** for `api.authic.org` (`Network/PinnedSession.swift`). Ephemeral session: no disk cache, no cookies |
| API → database | TLS required in production connection strings (`SSL Mode=VerifyFull`) — hosting task |
| Browser → API | HTTPS with HSTS outside Development |

Pinning needs the real server keys: put the current and the backup pin in `Config/Info.plist`
(`AUTHENTICPinnedKeys`) before release (CERTIFICATES.md). Until then normal TLS applies.

## On the iPhone

| Data | Where | Protection |
|---|---|---|
| 2FA secrets, tokens | Keychain | Hardware-backed encryption, `ThisDeviceOnly` (no backup, no sync) |
| Approval signing key | Secure Enclave | Key never leaves the chip; Face ID / passcode for every signature |
| Passkeys | iCloud Keychain / Secure Enclave (by iOS) | End-to-end encrypted by Apple |
| EU wallet documents | Wallet Kit storage + Secure Enclave keys | User authentication for every use |
| Files (logo cache) | App container | `NSFileProtectionComplete`: unreadable while the phone is locked. The entitlement template makes this the default for all files |
| Secure Browser data | Memory only | Non-persistent data store, wiped on close |

## On the server

| Data | Protection |
|---|---|
| Email codes, refresh tokens, client secrets | Only hashes stored (SHA-256 / HMAC with pepper) |
| Personal profile fields (names, date of birth; phone and address when added) | AES-256-GCM field encryption with keys from `UserData:FieldKeys` (secret store in production; startup fails without them), random nonce per value, user ID + field name as associated data, key id prefix for rotation (`Users/FieldEncryption.cs`, tested) |
| Access tokens | ES256 signatures (P-256) |
| Audit log | Hash-chained; the database refuses edits |
| Database disk, backups | Encryption at rest by the hosting provider — hosting task |

## "Encrypting the code"

- App Store apps are **encrypted by Apple (FairPlay)** on download; nothing to add.
- Source code can't be meaningfully "encrypted" inside an app: the phone must decrypt it to run it.
  Obfuscation only slows reverse engineering and is no security control. The app is built so that
  reading its code gives an attacker nothing useful: no secrets in the app, every decision made
  by the server, keys in the Secure Enclave.
- The git repository is private; access is a GitHub setting.
