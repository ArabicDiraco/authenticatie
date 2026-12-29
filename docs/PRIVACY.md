# Privacy: what the backend does with personal data

Technical description for the privacy policy and the DPIA. It is **not** a legal assessment: retention periods and the legal bases must be decided by Arabic Diraco with legal counsel before launch.

## User rights (GDPR) and the API

| Right | Endpoint | Behaviour |
|---|---|---|
| Access (art. 15) and portability (art. 20) | `GET /v1/users/me/export` | One JSON file with the account, profile (decrypted), email addresses, consent history, sessions, passkeys, device keys, verification outcomes, approvals, own security log and deletion requests. Needs a sign-in in the last 10 minutes (step-up). Audited as `data.exported`. |
| Rectification (art. 16) | `PUT /v1/users/me/profile` | Validated; the audit log records which fields changed, never the values. |
| Erasure (art. 17) | `POST /v1/users/me/deletion` | Step-up required. Scheduled after a 30-day grace period (`UserData:DeletionGraceDays`), cancellable with `DELETE /v1/users/me/deletion`. |
| Withdraw consent (art. 7(3)) | `PUT /v1/users/me/consents` | As easy as granting. No record means not granted. |

Every route uses the user id from the verified access token only. There is no route that takes a user id from the client; tests prove one user can't read, change or cancel another user's data.

## What deletion does

Run by `AccountDeletion` (a background job every 15 minutes, safe on several servers):

- **Erased:** profile (names, date of birth), all email addresses, passkeys, recovery codes.
- **Switched off:** every session, refresh token and device key. The account can't sign in again; the same address can create a new, unrelated account.
- **Kept, without names or addresses:** the user id, the hash-chained security log, consent history, identity-verification outcomes and login/payment approvals. These may fall under legal retention duties (AML/Wwft, PSD2, proof of consent). **The retention period and a later purge job are open owner/legal decisions**; nothing is purged automatically yet.

Deletion is not instant on purpose (cancellation window, fraud protection). The user sees the scheduled date in the response.

## Consent purposes

`marketing`, `analytics`, `data_sharing_diraco`. Each change stores the policy version the user saw, the time and the IP. The table is append-only in the database.

## Data minimisation

- Language and time zone are stored in plaintext because the server needs them for emails; names and date of birth are encrypted per field.
- Identity documents and biometric data are not stored by this backend at all (see `docs/BANK_GRADE_SECURITY.md`). When document storage is added it must go in a separate encrypted store, per the platform brief.
- Audit details never contain codes, tokens, names, document data or biometric data.

## Open items for the owner

1. Retention periods per record type (legal).
2. Privacy policy and terms pages on authic.org (`policyVersion` values must match them).
3. Data processing agreements with the email provider and hosting.
4. DPIA before identity verification goes live.
