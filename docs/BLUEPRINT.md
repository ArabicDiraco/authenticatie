# AUTHENTIC — technical blueprint and roadmap

Status: Phase 1 (product architecture). This document follows the AUTHENTIC master prompt and house style. Product: **AUTHENTIC** by Verificatie.nl.

---

## 1. Audit of the current project

### What exists (iOS app, SwiftUI, iOS 17+)

| Area | Files | State |
|---|---|---|
| TOTP authenticator (RFC 6238; SHA1/256/512; 6–8 digits) | `Services/TOTP.swift`, `Services/Base32.swift`, `Models/Account.swift` | Works. The algorithm was checked against the RFC 6238 test vectors (in a Python port; there are no Swift tests yet) |
| Add accounts: QR (`otpauth://`) and manual entry | `Views/ScannerSheet.swift`, `Views/AddAccountView.swift` | Works on device (VisionKit) |
| Account cards, copy, detail, rename, delete, reorder | `Views/ContentView.swift`, `Views/AccountCard.swift`, `Views/AccountDetailView.swift` | Works |
| Secret storage | `Services/KeychainStore.swift`, `Services/AccountStore.swift` | Keychain, `AfterFirstUnlockThisDeviceOnly`, not synced |
| App lock (Face ID / Touch ID / passcode) | `Services/AppLock.swift`, `Views/LockView.swift` | Works; prompts once per return from background |
| Email sign-in: email → 6-digit code → verified | `Auth/*`, `Views/Onboarding/*` | **Client only.** Talks to `POST /v1/auth/email/start` and `/verify`, but there is no server yet. Debug builds use a local stand-in; Release builds refuse to sign in |
| Design system (house style) | `DesignSystem/*`, `docs/DESIGN_SYSTEM.md` | Tokens and components; applied to all screens |

### Architecture today

A single SwiftUI target with observable stores (`AuthSession`, `AccountStore`, `AppLock`) injected through the environment. No third-party dependencies. The Xcode project uses synchronized folders, so new files under `Authenticatie/` are picked up automatically.

### Gaps and risks found

1. **No backend.** Sign-in cannot work in Release until the authentication service in §3 exists.
2. **No automated tests.** The master prompt requires tests for every critical flow; there is no test target yet.
3. **Tokens are stored but never refreshed or revoked.** `AuthSession` keeps the access and refresh tokens in the Keychain but has no refresh, rotation or server-side revocation.
4. **TOTP secrets are not end-to-end encrypted or backed up.** Losing the phone means losing the codes. Encrypted backup belongs in the Vault phase.
5. **Mixed language.** Sign-in screens are English, the rest is Dutch. Localisation (string catalogs, nl + en) should be decided before more screens are added.
6. **The official logo file has not been supplied.** The app shows the wordmark only, and the app icon is a placeholder.
7. **The project has never been built in Xcode** (it was written in a Linux environment). The first Xcode build may need small fixes.

---

## 2a. Position in the Arabic Diraco ecosystem

**Decision (owner):** AUTHENTIC stays a **separate iOS app**, but it is **exclusively part of the Arabic Diraco ecosystem**. It is Arabic Diraco's own security layer, in the same way banks have their own authentication apps, rather than a general-purpose authenticator for any website.

```
┌──────────────────────────────────────────┐
│  ARABIC DIRACO                           │
│  Banking & Financial Platform            │
│  (accounts, payments, cards, web + app)  │
└────────────────────┬─────────────────────┘
                     │  OIDC (PKCE) for sign-in
                     │  Approval API for payments & sensitive actions
┌────────────────────▼─────────────────────┐
│  AUTHENTIC                               │
│  Identity & Authentication               │
│  (iOS app + AUTHENTIC Platform backend)  │
└────────────────────┬─────────────────────┘
                     │  Signed with the device's Secure Enclave key,
                     │  after Face ID / Touch ID
┌────────────────────▼─────────────────────┐
│  SECURE VERIFICATION                     │
│  Face ID · OTP · Push · Transaction      │
│  Approval                                │
└──────────────────────────────────────────┘
```

### What this means

| Topic | Consequence |
|---|---|
| **Who can use the app** | Only Arabic Diraco customers and employees. Activation requires an existing Arabic Diraco account (§2a.1), not just an email address |
| **Relying parties** | Arabic Diraco's own apps and websites. The "developer cloud" (Phase 4) becomes **AUTHENTIC Connect for Arabic Diraco services**: first-party OIDC clients only, managed by Arabic Diraco. Opening it to third parties is a later, separate decision |
| **Most important feature** | **Transaction approval** (§2a.2). It moves forward from "later" into Phase 3 |
| **Third-party TOTP codes** | The existing authenticator for other services (Amazon, Slack, …) can stay as a convenience feature, but it is not the core. To be confirmed by the owner |
| **Enterprise (Phase 5)** | Becomes Arabic Diraco's own back office: employee sign-in, roles, Control Center. Multi-tenant features for outside organisations are deferred |
| **Billing (Phase 6)** | AUTHENTIC is free for Arabic Diraco customers; the FREE / PRO / BUSINESS / ENTERPRISE plans apply only if the platform is later offered to others |
| **Regulation** | If Arabic Diraco offers payment accounts in the EU, PSD2 *strong customer authentication* (SCA) with *dynamic linking* applies, plus the EBA guidelines and DORA. The design below is built to meet those requirements; legal and compliance must confirm before launch. No compliance is claimed until then |

### 2a.1 Activation (binding the app to a Diraco customer)

1. The customer signs in to the Arabic Diraco app or website with their existing credentials.
2. They choose "Activate AUTHENTIC". Diraco shows an **activation QR code**: a one-time, 5-minute token, bound to the customer ID.
3. In AUTHENTIC, the customer verifies email (already built) and **phone (SMS code)**, then scans the QR code.
4. The app creates a **Secure Enclave key pair** (Face ID required to use it) and sends the public key, App Attest assertion and APNs token to `POST /v1/devices/activate` along with the activation token.
5. The server links the device to the Diraco customer ID. From now on, only this device can approve for this customer. Every other activated device is listed in Devices and can be removed.
6. Reactivation on a new phone always goes through steps 1–5 again (or a bank-grade recovery: ID check in branch or video). A lost phone can be blocked from the Diraco app and by customer support.

### 2a.2 Transaction approval (dynamic linking)

When a customer makes a payment or another sensitive change (new payee, higher limit, new device) in Arabic Diraco:

1. Diraco's backend calls `POST /v1/approvals` with the **exact details**: amount, currency, payee name and IBAN, and a description. It authenticates with its client credentials (mTLS).
2. AUTHENTIC sends a push to the customer's activated device. The app fetches the request over its authenticated connection.
3. The app shows **what the customer is approving**: "Pay €1,250.00 to J. de Vries, NL91 ABNA ••• 4300", plus the time and the device and location the payment was started from.
4. **Approve** requires Face ID / Touch ID. The Secure Enclave key signs a canonical payload: `{approval_id, amount, currency, payee_iban, payee_name, nonce, timestamp, decision}`.
5. The server verifies the signature and checks that the signed amount and payee **match the original request exactly** (dynamic linking). Any change to the payment invalidates the approval.
6. Diraco receives the result through a signed webhook or by polling, and only then executes the payment.
7. Requests expire after **5 minutes** for payments (60 seconds for sign-in). Number matching and the MFA-fatigue limits from §6 also apply.
8. Every step is written to the hash-chained audit log, so a disputed payment can be traced back to the signed approval.

**Fallback without push** (no network on the phone, or a desktop-only customer): the Diraco website shows a QR code containing the transaction details. AUTHENTIC scans it, shows the details, and after Face ID displays an **8-digit response code** derived from the signature and the transaction details. The customer types that code into the website. This also satisfies dynamic linking.

---

## 2. Scope and principles

The master prompt describes a multi-year platform: consumer app, authentication service, developer cloud, enterprise IAM, operations centre and billing. It is delivered in phases (§9); each phase ships working, tested software rather than mock-ups.

Non-negotiables taken from the master prompt and enforced in review:

- No simulated security in Release builds (the Debug-only stand-in is compiled out with `#if DEBUG`).
- No plaintext passwords; no secrets, private keys or client secrets in the app.
- No bypass of biometric verification; no silent weakening of authentication.
- Existing UI architecture is preserved; structural UI changes (for example the 6-tab navigation in §4) need the owner's approval.
- Every security-sensitive decision is recorded here or in an ADR under `docs/adr/`.
- No compliance claims (GDPR, SOC 2, ISO 27001) before independent verification.

---

## 3. System architecture

**A modular monolith first.** One ASP.NET Core deployable with strict module boundaries, split into services only when scale or team size calls for it. This matches the master prompt's instruction to avoid unnecessary microservice complexity at launch.

```
                ┌────────────────────────── Clients ───────────────────────────┐
                │ iOS app   Web portal   Developer portal   Control Center     │
                │ SDKs (Swift, JS/TS, React, Next.js, Node, .NET)              │
                └───────────────┬──────────────────────────────────────────────┘
                                │ HTTPS (TLS 1.3), OAuth 2.1 / OIDC, WebAuthn
                ┌───────────────▼──────────────────────────────────────────────┐
                │ API gateway: rate limiting, WAF rules, request signing check │
                └───────────────┬──────────────────────────────────────────────┘
┌───────────────────────────────▼──────────────────────────────────────────────────┐
│ AUTHENTIC Platform (ASP.NET Core, modular monolith)                              │
│                                                                                  │
│  Identity        Authentication     Authorization     Devices                    │
│  users, emails,  OTP, passkeys,     OAuth/OIDC AS,    trusted devices,           │
│  phones, profile TOTP, push MFA,    scopes, RBAC/     sessions, attestation,     │
│                  sessions, tokens   ABAC, consent     token revocation           │
│                                                                                  │
│  Risk Engine     Notifications      Developer API     Enterprise     Audit       │
│  deterministic   APNs, email, SMS,  apps, client IDs, orgs, SSO      append-only │
│  rules + scores  SignalR realtime   API keys, hooks   (SAML/OIDC),   hash-chained│
│                                                       SCIM, policies events      │
│                                                                                  │
│  Billing (Phase 6): plans, entitlements, usage metering, invoices                │
└──────┬───────────────┬───────────────┬───────────────┬──────────────────────────┘
       │               │               │               │
  PostgreSQL        Redis          Background       Secrets manager / KMS
  (per-module       (rate limits,  workers          (signing keys, DB keys,
   schemas)          OTP state,    (outbox: push,    APNs key, SMTP creds)
                     SignalR       email, webhooks,
                     backplane)    audit export)
```

### Module boundaries

- Each module owns its **own PostgreSQL schema**; modules never query another module's tables, only its public C# interface or domain events.
- Cross-module side effects go through a **transactional outbox** processed by background workers (push, email, webhooks, audit export).
- **Audit** subscribes to the events of every module and writes append-only, hash-chained records.

### Technology

| Concern | Choice |
|---|---|
| API | ASP.NET Core 9 minimal APIs, OpenAPI document generated at build time |
| OAuth 2.1 / OIDC server | OpenIddict (open source, certified-compatible flows) |
| WebAuthn / passkeys | Fido2NetLib |
| Password hashing (if passwords are offered) | Argon2id (Konscious or libsodium), parameters in §6 |
| Data | PostgreSQL 16 + EF Core migrations; Redis 7 |
| Realtime | SignalR with Redis backplane |
| Push | APNs over HTTP/2 with token-based (.p8) authentication |
| Email / SMS | Provider-agnostic interfaces (`IEmailSender`, `ISmsSender`); provider chosen by the owner |
| Deploy | Docker images; a single region in the EU at launch |
| Observability | OpenTelemetry traces and metrics, structured logs without personal data |

---

## 4. iOS app architecture

```
Authenticatie/
├── App/                AuthenticatieApp, root routing (splash → onboarding → main), lock
├── DesignSystem/       tokens, components, logo
├── Auth/               EmailAuthService, AuthSession, (next) TokenRefresher, PasskeyService
├── Features/           one folder per tab, each with View, model and service
│   ├── Home/           security score, status, recent activity
│   ├── Authenticator/  existing TOTP feature (moves here unchanged)
│   ├── Approvals/      push login requests, approve / deny
│   ├── Devices/        trusted devices, sessions, revoke
│   ├── Vault/          recovery codes, encrypted notes, documents
│   └── Profile/        identity, email, phone, passkeys, settings
├── Networking/         APIClient (auth header, refresh, retries, certificate pinning)
└── Storage/            Keychain, Secure Enclave keys
```

**Navigation** (needs owner approval, because it changes the current single-screen layout): a tab bar with Home, Authenticator, Approvals, Devices, Vault and Profile. iOS shows five tabs comfortably; the sixth (Profile) becomes the avatar button on Home's navigation bar, keeping the tab bar at five.

**Device key:** on first sign-in the app creates a P-256 key in the **Secure Enclave** (`kSecAttrTokenIDSecureEnclave`, `.biometryCurrentSet` access control). The public key is registered with the Devices module. Push approvals are signed with it, so an approval cannot be forged without the physical device plus biometrics.

---

## 5. Data model (PostgreSQL)

All primary keys are UUIDv7; all times are `timestamptz` in UTC. Abridged:

```sql
-- identity
users(id, status, created_at, deleted_at)
user_emails(id, user_id, email_normalized UNIQUE, verified_at, is_primary, prefers_contact)
user_phones(id, user_id, e164 UNIQUE, verified_at, is_primary)
user_profiles(user_id PK, display_name, locale)

-- authentication
otp_challenges(id, channel /*email|sms*/, destination_hash, code_hash, expires_at,
               attempts, max_attempts, consumed_at, ip, user_agent)
passkeys(id, user_id, credential_id UNIQUE, public_key, sign_count, aaguid,
         transports, backup_eligible, created_at, last_used_at, nickname)
totp_factors(id, user_id, secret_encrypted, algorithm, digits, period, confirmed_at)
recovery_codes(id, user_id, code_hash, used_at)
password_credentials(user_id PK, argon2id_hash, updated_at)     -- optional factor

-- sessions and tokens
sessions(id, user_id, device_id, created_at, last_seen_at, ip, revoked_at, revoke_reason)
refresh_tokens(id, session_id, token_hash UNIQUE, family_id, parent_id,
               expires_at, used_at, revoked_at)                  -- rotation + reuse detection

-- devices
devices(id, user_id, platform, model, os_version, app_version,
        secure_enclave_public_key, apns_token_encrypted, trusted_at, revoked_at)

-- push approvals
login_requests(id, user_id, application_id, requesting_ip, approx_location,
               requesting_device, risk_score, number_match /*2 digits*/,
               status /*pending|approved|denied|expired*/, created_at, expires_at,
               responded_at, responding_device_id, signature)

-- developer cloud
organizations(id, name, plan_id, created_at)
org_members(org_id, user_id, role)
applications(id, org_id, name, type /*spa|native|web|m2m*/, environment /*sandbox|production*/)
oauth_clients(id, application_id, client_id UNIQUE, client_secret_hash,
              redirect_uris[], post_logout_uris[], grant_types[], require_pkce)
api_keys(id, org_id, prefix, key_hash, scopes[], expires_at, revoked_at)
webhooks(id, org_id, url, secret_encrypted, events[], disabled_at)

-- authorization
roles(id, org_id, name), permissions(id, key), role_permissions(role_id, permission_id)
user_roles(org_id, user_id, role_id)
policies(id, org_id, kind /*mfa|session|risk|abac*/, definition jsonb, version)

-- risk and audit
risk_signals(id, user_id, kind, details jsonb, created_at)
audit_events(id, occurred_at, actor_type, actor_id, org_id, action, target_type,
             target_id, ip, details jsonb, prev_hash, hash)      -- append-only

-- billing (phase 6)
plans(id, code, name), plan_entitlements(plan_id, feature_key, limit_value)
subscriptions(id, org_id_or_user_id, plan_id, status, provider_ref, period_end)
usage_records(id, subscription_id, metric, quantity, recorded_at)
```

Plans and limits live in `plans` and `plan_entitlements`, never hard-coded in the app or API (master prompt §11).

---

## 6. Security design

### Cryptography

| Use | Choice |
|---|---|
| Transport | TLS 1.3 only, HSTS; certificate pinning (by public key) in the iOS `APIClient` |
| Password hashing | Argon2id, m = 64 MiB, t = 3, p = 1, 16-byte salt; parameters versioned in the hash string |
| OTP and recovery codes | Never stored in plaintext: HMAC-SHA256 with a server pepper held in the KMS |
| Data at rest (TOTP secrets, APNs tokens, webhook secrets) | AES-256-GCM, envelope encryption with keys in the KMS, key rotation via key IDs |
| Token signing | ES256 (P-256), keys in the KMS, published through JWKS, rotated every 90 days with overlap |
| Randomness | `RandomNumberGenerator` (.NET) and `SecRandomCopyBytes` (iOS) only |
| Device binding | Secure Enclave P-256 keys; approvals signed over a canonical payload |

### Tokens and sessions

- Access tokens: JWT, **10 minutes**, audience-restricted, includes `sid` and `cnf` (device key thumbprint).
- Refresh tokens: opaque, 30 days sliding, **rotated on every use**. Reuse of an already-used token revokes the whole family and the session, and raises a security alert.
- Sessions can be revoked by the user (Devices tab), by an admin or by the risk engine; revocation takes effect at the next refresh, and immediately through SignalR for connected clients.

### Email / SMS one-time codes (what the app already calls)

- 6 digits from a CSPRNG; valid 10 minutes; 5 attempts per code; a new code invalidates the previous one.
- Rate limits (Redis, sliding window): 5 sends per destination per hour, 20 per IP per hour, plus a global circuit breaker.
- The response to `start` is identical whether or not the address has an account (no user enumeration).
- Verification compares in constant time.

### Push approvals (Smart Approval System)

1. The relying service creates a `login_request` (signed with its client credentials).
2. A push is sent to the user's trusted devices; it contains only the request ID, and the app fetches details over the authenticated API.
3. The app shows the application, approximate location, device, time and risk level.
4. **Number matching:** the login page shows two digits, and the user must pick the same number in the app. This defeats blind approval and MFA fatigue.
5. Approve requires Face ID / Touch ID; the Secure Enclave key signs `{request_id, number, decision, timestamp}`.
6. Requests expire after 60 seconds. More than 3 denied or expired requests in 10 minutes automatically blocks new pushes for that user for 30 minutes, alerts the user, and requires a different factor.
7. Every step is written to `audit_events`.

### Risk engine

Deterministic rules produce a score from 0 to 100: new device, new country, impossible travel (speed between consecutive logins over 900 km/h), IP reputation, failed-attempt bursts, and unusual hour for this user. **Policies decide; scores only inform.** For example: score 40 or above requires step-up MFA, 80 or above blocks and alerts. Any ML model may only add a signal; it can never grant access (master prompt §3).

### Threat model (STRIDE summary)

| Threat | Example | Mitigation |
|---|---|---|
| Spoofing | Phishing page relays the OTP | Passkeys (origin-bound) as the primary factor; number matching for push; OTP accepted only within the same `start` session |
| Spoofing | MFA fatigue bombing | Number matching, rate limit and auto-block (above) |
| Tampering | Modified app approves requests | Secure Enclave signature checked server-side; App Attest |
| Repudiation | "I didn't approve that" | Signed approvals and a hash-chained audit log |
| Information disclosure | Database leak | Hashed codes and tokens, encrypted secrets, Argon2id, no personal data in logs |
| Information disclosure | User enumeration | Uniform responses and timing on `start` and recovery |
| Denial of service | SMS pumping / cost attacks | Per-destination, per-IP and per-country limits; CAPTCHA on anomalies; spend caps |
| Elevation of privilege | Stolen refresh token | Rotation with reuse detection; device-bound tokens (`cnf`) |
| Elevation of privilege | Admin account compromise | Passkey-only admin login, privileged-action re-authentication, four-eyes for destructive actions |

---

## 7. API contracts (v1)

Full OpenAPI 3.1 is generated by the server at `/openapi/v1.json`. Summary:

**Authentication**

| Method and path | Purpose |
|---|---|
| `POST /v1/auth/email/start` | `{email, preferEmailContact}` → `202` (always, to prevent enumeration) |
| `POST /v1/auth/email/verify` | `{email, code}` → `{accessToken, refreshToken, expiresIn}` |
| `POST /v1/auth/sms/start`, `/verify` | Same for phone numbers (E.164) |
| `POST /v1/auth/token/refresh` | `{refreshToken}` → new pair (rotation) |
| `POST /v1/auth/logout` | Revoke the current session |
| `POST /v1/passkeys/register/options`, `/register` | WebAuthn registration |
| `POST /v1/passkeys/login/options`, `/login` | WebAuthn assertion |
| `POST /v1/recovery/codes` | Generate 10 one-time recovery codes (shown once) |

**Devices and sessions**

| Method and path | Purpose |
|---|---|
| `POST /v1/devices` | Register a device: public key, APNs token, App Attest |
| `GET /v1/devices`, `DELETE /v1/devices/{id}` | List, remove remotely |
| `GET /v1/sessions`, `DELETE /v1/sessions/{id}` | List, revoke |

**Approvals**

| Method and path | Purpose |
|---|---|
| `GET /v1/approvals/pending` | Pending login requests for this user |
| `POST /v1/approvals/{id}/respond` | `{decision, number, signature}` |
| `wss /v1/realtime` | SignalR: approvals, session revocations, alerts |

**Activity**

| Method and path | Purpose |
|---|---|
| `GET /v1/activity` | Login history and security alerts (cursor-paginated) |

**Developer and enterprise (Phases 4–5):** OIDC discovery at `/.well-known/openid-configuration`, `/oauth2/authorize` (PKCE required), `/oauth2/token`, `/oauth2/revoke`, `/oauth2/userinfo`, `/saml2/{org}/…`, `/scim/v2/…`, and management APIs under `/v1/orgs/{orgId}/…` for applications, clients, API keys, webhooks, roles and policies.

**Errors:** RFC 9457 problem details (`application/problem+json`) with a stable `code` field; never stack traces or internal identifiers. The iOS client maps status codes as follows: `400/401/422` invalid input, `410` expired, `429` rate limited (with `Retry-After`).

---

## 8. Testing strategy

| Layer | What | How |
|---|---|---|
| iOS unit | TOTP (RFC vectors), Base32, `otpauth` parsing, `AuthSession`, error mapping | XCTest target `AuthenticatieTests` |
| iOS UI | Sign-in flow (with a stub server), add account, lock | XCUITest |
| Server unit | OTP generation, hashing, rate limiter, token rotation and reuse detection, risk rules | xUnit |
| Server integration | Every endpoint against real PostgreSQL and Redis | xUnit + Testcontainers |
| Security | OWASP ASVS L2 checklist, dependency scanning, SAST, DAST against staging | CI |
| Contract | OpenAPI document diffed in CI; breaking changes fail the build | CI |

---

## 9. Roadmap

| Phase | Deliverables | Exit criteria |
|---|---|---|
| **1 — Architecture** (this document) | Audit, architecture, data model, threat model, API contracts, design system | Owner approves the blueprint and the tab navigation |
| **2 — Core authentication** | ASP.NET Core solution; Identity + Authentication modules; email OTP live; token refresh/rotation; passkeys; recovery codes; iOS test target; app talks to the real server | Release build signs in against staging; all flows covered by tests |
| **3 — Arabic Diraco integration** | Activation with a Diraco account (§2a.1), SMS OTP, Secure Enclave device key, APNs, **sign-in push approval** and **transaction approval with dynamic linking** (§2a.2), QR fallback with response code, sessions and revocation, activity history; iOS tabs Home, Approvals, Devices | A test payment in Diraco staging is approved end-to-end on a real device, and tampering with the amount is rejected |
| **4 — AUTHENTIC Connect (first-party)** | OpenIddict OAuth 2.1 / OIDC for Arabic Diraco's own apps and websites, client management for Diraco teams, webhooks, Swift and JS SDKs, sandbox | The Diraco app and website sign in through AUTHENTIC |
| **5 — Diraco back office** | Employee sign-in, RBAC/ABAC, Control Center, fraud and incident management, audit reporting | Diraco operations team works in the Control Center |
| **6 — Launch** | Compliance review (PSD2 SCA, DORA, GDPR), monitoring, external penetration test, production deployment | Compliance sign-off and pen-test findings resolved |
| *Later (optional)* | Opening AUTHENTIC to third parties: developer portal, plans and billing, multi-tenant enterprise | Separate owner decision |

### Immediately next (start of Phase 2)

1. Add the `AuthenticatieTests` target with TOTP, Base32 and `otpauth` tests.
2. Create `server/` with the ASP.NET Core solution, Identity + Authentication modules, EF Core migrations, Docker Compose (PostgreSQL, Redis, Mailpit for local email).
3. Implement `/v1/auth/email/start`, `/verify` and `/token/refresh` per §6, with integration tests.
4. Add `TokenRefresher` and `APIClient` to the app; point `AuthConfig.apiBaseURL` at staging.

---

## 10. Needed from the owner

| Item | Needed for |
|---|---|
| Official logo file (vector) | Splash, lock and verified screens; app icon |
| Approval of the tab navigation (§4) | Phase 3 UI |
| Language: Dutch, English, or both | All new screens |
| Apple Developer team, APNs key (.p8), App Attest | Device signing and push |
| Domain and hosting choice (EU region) | Staging and production API |
| Email provider and SMS provider accounts | Sending codes |
| Arabic Diraco backend contact and staging environment | Activation and transaction approval (Phase 3) |
| Whether third-party TOTP codes stay in the app | Scope of the Authenticator tab |
| Publisher name in the App Store and app: Verificatie.nl or Arabic Diraco | Settings, lock screen, App Store listing, bundle ID |
| Compliance / legal contact for PSD2 SCA and DORA | Launch (Phase 6) |
