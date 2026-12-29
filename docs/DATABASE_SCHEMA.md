# Database schema

PostgreSQL 16, one database, one schema per module. EF Core migrations in `server/src/Authentic.Api/Data/Migrations` are the source of truth; this page explains them. Columns are snake_case.

| Schema | Table | Holds | Personal data | Notes |
|---|---|---|---|---|
| `identity` | `users` | id, status (`active` / `blocked` / `deleted`), created_at | no | The id stays after deletion so retained records keep a (pseudonymous) owner. |
| `identity` | `user_emails` | normalised address, primary, verified_at, prefers_contact | **yes** | Unique address. Erased on account deletion. |
| `identity` | `verification_cases`, `verification_checks` | document type, status, check results, decision reason | outcome only | No document images or biometric data. A trigger blocks `verified` until all four checks passed. |
| `auth` | `otp_challenges` | HMAC of the address, HMAC of address + code | no (hashes) | The code and the address are never stored. |
| `auth` | `sessions`, `refresh_tokens` | sign-in sessions; refresh tokens as SHA-256 | IP, user agent | Revoked on logout, "log out everywhere" and deletion. |
| `auth` | `recovery_codes` | keyed hashes of single-use codes | no | Deleted on account deletion. |
| `auth` | `passkeys`, `passkey_ceremonies` | WebAuthn public keys, counters | no | Deleted on account deletion. |
| `approvals` | `device_keys`, `login_requests` | Secure Enclave public keys; login and payment approvals with amount, currency, recipient | approval details | Kept on deletion (PSD2 evidence), device keys revoked. |
| `profile` | `user_profiles` | first, middle, last name, date of birth **(AES-256-GCM, per field)**, language, time zone | **yes (encrypted)** | One row per user. Erased on deletion. |
| `profile` | `user_consents` | purpose, granted, policy version, recorded_at, ip | consent history | **Append-only**: a trigger refuses UPDATE, DELETE, TRUNCATE. Kept on deletion (GDPR art. 7(1)). |
| `profile` | `deletion_requests` | status (`pending` / `cancelled` / `completed`), requested_at, scheduled_for | no | Partial unique index: one pending request per user. |
| `audit` | `audit_events` | action, user id, session id, ip, details (jsonb), hash chain | ip | **Append-only** (trigger) and hash-chained. Never holds passwords, codes, tokens, names or document data: details name fields, not values. |

## Encrypted fields

Format `keyId:base64(nonce ‖ ciphertext ‖ tag)`; associated data `authentic:{userId}:{field}`, so a value copied to another user or column can't be decrypted. Keys come from `UserData:FieldKeys` (secret store in production) and the server refuses to start without them outside Development. Rotation: add a new key id, set `UserData:ActiveFieldKey` to it; old values stay readable. A re-encryption job for old values is not built yet.

## Not stored (by design)

Passwords (there are none: email code + passkey), email codes, refresh tokens in plaintext, identity-document images, face images or templates.

## Not built yet

Phone numbers (needs an SMS provider, a cost decision), postal addresses, an admin/staff schema, a separate encrypted store for identity documents (see `docs/IDENTITY_PLATFORM.md`).
