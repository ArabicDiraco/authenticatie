# AUTHENTIC API

Base URL (production, once deployed): `https://api.authic.org`. **Not deployed yet.**
Machine-readable spec: [`docs/api/openapi-v1.json`](docs/api/openapi-v1.json), also served live at `/openapi/v1.json`.

**Log in with AUTHENTIC** (services, login requests, device keys): see [`docs/LOGIN_WITH_AUTHENTIC.md`](docs/LOGIN_WITH_AUTHENTIC.md).

All requests and responses are JSON. Errors are RFC 9457 problem details with a stable `code`:

```json
{ "title": "invalid code", "status": 400, "detail": "That code isn't right.", "code": "invalid_code" }
```

## Email sign-in

### `POST /v1/auth/email/start`

Sends a 6-digit code by email.

```json
{ "email": "sam@example.com", "preferEmailContact": false }
```

| Status | `code` | Meaning |
|---|---|---|
| 202 | — | Code sent. Identical response whether or not the address already has an account |
| 400 | `invalid_email` | Not a plausible address |
| 429 | `rate_limited` | More than 5 codes to this address, or 20 from this IP, in the last hour. `Retry-After` header set |
| 503 | `email_unavailable` | The email provider failed; try again |

Rules: codes are valid 10 minutes; a new code invalidates the previous one; codes and addresses are stored only as HMAC-SHA256 hashes.

### `POST /v1/auth/email/verify`

```json
{ "email": "sam@example.com", "code": "482913" }
```

**200**

```json
{ "accessToken": "eyJ…", "refreshToken": "q3V…", "expiresIn": 600, "tokenType": "Bearer" }
```

| Status | `code` | Meaning |
|---|---|---|
| 400 | `invalid_email`, `invalid_code` | Wrong format, or wrong code (counts as an attempt) |
| 403 | `account_blocked` | The account is blocked |
| 410 | `code_expired` | No live code: expired, already used, replaced or locked |
| 429 | `too_many_attempts` | 5th wrong attempt; the code is now invalid |

Creates the account on first verification.

- **No passkey yet** (new account or never set up): **200** with tokens and `"passkeySetupRequired": true`. The app must create a passkey now.
- **Account has a passkey:** **200** without a session:

```json
{ "status": "passkey_required", "ticket": "3f2c…", "options": { "challenge": "…", "rpId": "authic.org", "allowCredentials": [ … ], "userVerification": "required" } }
```

### `POST /v1/auth/passkey`

Second factor. `{ "ticket": "3f2c…", "credential": { WebAuthn assertion JSON } }` → **200** tokens.

| Status | `code` | Meaning |
|---|---|---|
| 401 | `passkey_failed` | Wrong passkey, no user verification, or replayed counter (counts as an attempt) |
| 410 | `passkey_ticket_expired` | Ticket used, expired (5 min) or burned |
| 429 | `too_many_attempts` | 3rd wrong answer; the ticket is burned, start again with the email |

### `POST /v1/auth/recovery`

`{ ticket, code }`: a recovery code instead of the passkey. **200** tokens with `passkeySetupRequired: true`.
401 `recovery_code_failed`, 410 `passkey_ticket_expired`, 429 `too_many_attempts` (3 attempts, shared with the passkey).
Payments then wait 24 hours on every phone of the account.

## Recovery codes (Bearer token)

| Endpoint | Result |
|---|---|
| `GET /v1/recovery/codes` | `{ remaining, createdAt }` |
| `POST /v1/recovery/codes` | 201 `{ codes, createdAt }`: 10 codes, readable only here; replaces the old set. 403 `step_up_required` |

## Passkeys (Bearer token)

| Endpoint | Result |
|---|---|
| `POST /v1/passkeys/register/options` | `{ ceremonyId, options }` (WebAuthn creation options). 409 `too_many_passkeys` at 10 |
| `POST /v1/passkeys/register` `{ ceremonyId, credential, name }` | 201 passkey. 410 `passkey_ceremony_expired` (other session or expired), 400 `passkey_invalid` |
| `GET /v1/passkeys` | `[{ id, name, createdAt, lastUsedAt, isSynced }]` |
| `DELETE /v1/passkeys/{id}` | 204. 409 `last_passkey` |

See `docs/PASSKEYS.md`.

## Tokens

- **Access token:** JWT, ES256, 10 minutes. Claims: `sub` (user id), `sid` (session id), `iss` `https://api.authic.org`, `aud` `authentic-ios`. Rejected immediately once its session is revoked.
- **Refresh token:** opaque, 256-bit, 30 days, stored only as a SHA-256 hash. **Single use:** every refresh returns a new one.

### `POST /v1/auth/token/refresh`

```json
{ "refreshToken": "q3V…" }
```

**200**: same body as verify (new access and refresh token).

| Status | `code` | Meaning |
|---|---|---|
| 400 | `invalid_request` | Missing token |
| 401 | `invalid_token` | Unknown, expired or revoked |
| 401 | `token_reused` | A token that was already used was presented again. Treated as theft: the whole session is revoked and the user must sign in again |

### `POST /v1/auth/logout`

Header `Authorization: Bearer <accessToken>`. **204**. Revokes the current session and its refresh tokens; other devices stay signed in.

## Identity

### `GET /v1/me`

Header `Authorization: Bearer <accessToken>`. **200**

```json
{ "userId": "e188e9b1-…", "email": "sam@example.com", "sessionId": "5d2ed080-…" }
```

## Account security

All three need `Authorization: Bearer <accessToken>` and only ever see the caller's own data.

### `GET /v1/sessions`

Active (not revoked) sessions, which the app shows as **trusted devices**, most recently used first. **200**

```json
[{ "id": "5d2ed080-…", "createdAt": "2026-12-15T09:12:00+00:00", "lastSeenAt": "2026-12-15T10:02:00+00:00",
   "userAgent": "AUTHENTIC/1 CFNetwork/… Darwin/…", "ip": "203.0.113.20", "current": true }]
```

### `DELETE /v1/sessions/{id}`

Revokes that session and its refresh tokens immediately; its access token stops working on the next request. **204**. `404 session_not_found` when the session doesn't exist, has already ended or belongs to someone else (the response is the same in all three cases). Audited as `session.revoked`.

### `DELETE /v1/sessions?keepCurrent=true`

"Log out everywhere": ends all the caller's other sessions with their refresh tokens and device keys. `keepCurrent=false` ends this one too. **200** `{ "revokedSessions": 2 }`. Audited as `sessions.revoked_all`.

### `GET /v1/me/activity?limit=50`

The user's security log, newest first. `limit` is 1–200 (default 50). Only user-facing events are returned: `session.created`, `session.logout`, `session.revoked`, `security.refresh_token_reuse`, `auth.blocked_user_attempt`, `login.approved`, `login.rejected`, `device_key.registered`, `device_key.revoked`, `profile.updated`, `consent.changed`, `data.exported`, `deletion.requested`, `deletion.cancelled`, `sessions.revoked_all`. **200**

```json
[{ "id": 42, "occurredAt": "2026-12-15T10:02:00+00:00", "action": "session.created", "ip": "203.0.113.20", "currentSession": true }]
```

## Identity verification

Both need `Authorization: Bearer <accessToken>`. A case starts as `pending` and moves only through `pending → manual_review → verified | rejected` (or `pending → rejected`). **`verified` requires all four required checks — `document_authenticity`, `data_consistency`, `liveness`, `face_match` — to be `passed`**; the API rules and a database trigger both enforce this. OCR results never change a status. There is no endpoint that changes a status yet: document processing and reviewer tools (with staff authentication) come later.

### `POST /v1/identity/verifications`

Body `{ "documentType": "passport" }`, one of `passport`, `uae_emirates_id`, `european_id`, `driving_licence`, `residence_permit`. **201**:

```json
{ "id": "…", "documentType": "passport", "status": "pending", "createdAt": "…", "updatedAt": "…", "decidedAt": null,
  "checks": [{ "name": "document_authenticity", "result": "pending" }, { "name": "data_consistency", "result": "pending" },
             { "name": "liveness", "result": "pending" }, { "name": "face_match", "result": "pending" }] }
```

`400 invalid_document_type`; `409 verification_in_progress` when a pending or manual-review case already exists (enforced by a unique index, so also under parallel requests). Audited as `identity.verification_started`.

### `GET /v1/identity/verifications/current`

The newest case, same shape as above. `404 no_verification` if none.

## Gov Connect (Bearer token)

Gov Connect is only for accounts with government status. The app shows its Gov Connect card and screen only after this call answers 200.

### `GET /v1/gov/me`

`200 { status: "active", irpId, firstName, grantedAt }`: `firstName` comes from the profile (null if not set). `403 gov_status_required` for every account without an active gov status (never granted, revoked, or a blocked user).

There is no endpoint that grants or revokes gov status. An operator checks the person's government role, then adds a row to `identity.gov_access`:

```sql
INSERT INTO identity.gov_access (user_id, irp_id, granted_at, granted_by)
VALUES ('<user id>', '<IRP-ID>', now(), '<operator or ticket>');
-- revoke:
UPDATE identity.gov_access SET revoked_at = now() WHERE user_id = '<user id>';
```

The row is deleted with the account (account deletion).

## User data (`/v1/users/me/…`)

All need `Authorization: Bearer <accessToken>` and act on the caller only; no route accepts a user id. See `docs/PRIVACY.md`.

| Route | Result |
|---|---|
| `GET /profile` | `{ firstName, middleName, lastName, dateOfBirth, preferredLanguage, timeZone, updatedAt }` (all null before the first save). `503 profile_unavailable` if a stored value can't be decrypted. |
| `PUT /profile` | Replaces the whole profile (null clears a field). Names ≤ 100 characters, no control or formatting characters; date of birth 1900-01-01…today; language tag like `nl`, `ar-MA`; IANA time zone. `400` validation problem with `code: invalid_profile` and per-field errors. Audited as `profile.updated` with field names only. |
| `GET /contacts` | `[{ type: "email", value, primary, verified, prefersContact }]` |
| `GET /consents` | One entry per purpose (`marketing`, `analytics`, `data_sharing_diraco`): `{ purpose, granted, policyVersion, recordedAt }`; never recorded = not granted. |
| `PUT /consents` | `{ purpose, granted, policyVersion }` → the new state. `400 unknown_purpose` / `invalid_policy_version`. Appends a record; audited as `consent.changed`. |
| `GET /export` | JSON download (`Content-Disposition: attachment`). **Step-up:** `403 step_up_required` unless the session was opened in the last 10 minutes. Audited as `data.exported`. |
| `GET /deletion` | Latest request `{ id, status, requestedAt, scheduledFor, cancelledAt }`, or `404 no_deletion_request`. |
| `POST /deletion` | **Step-up.** **202** with the request (`scheduledFor` = now + 30 days). `409 deletion_already_requested`. Audited as `deletion.requested`. |
| `DELETE /deletion` | Cancels a pending request. **204**, or `404 no_deletion_request`. Audited as `deletion.cancelled`. |

## System

`GET /health` → `{ "status": "ok" }`

## Audit

Every security event (`auth.email.code_sent`, `auth.email.wrong_code`, `auth.email.locked_out`, `user.created`, `auth.email.verified`, `session.created`, `session.logout`, `session.revoked`, `security.refresh_token_reuse`, `auth.email.rate_limited`, the user-data events above and `account.deleted`) is written to `audit.audit_events`. Each row holds the SHA-256 of the previous row; the database rejects `UPDATE`, `DELETE` and `TRUNCATE` on that table.

## Planned

Push and transaction approvals, identity verification: see `docs/BLUEPRINT.md` §7.
