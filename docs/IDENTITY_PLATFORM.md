# AUTHENTIC identity platform: architecture and plan

Following the owner's direction: **one AUTHENTIC backend on ASP.NET Core and PostgreSQL**, with OpenIddict for the identity protocols, and the user database and all account management in AUTHENTIC's own code. No second identity product (Keycloak, ZITADEL, …) owns the users.

## Built (tested, not deployed)

| Area | Where | Status |
|---|---|---|
| Email code → passkey sign-in, ES256 tokens, refresh rotation with reuse detection | `Auth/`, `Passkeys/` | tested |
| Sessions ("trusted devices"), revoke one, **log out everywhere** (`DELETE /v1/sessions?keepCurrent=`) | `Auth/AccountEndpoints.cs`, `Users/UserEndpoints.cs` | tested |
| Profile with **field-encrypted** names and date of birth | `Users/` | tested |
| Contacts (email addresses) | `GET /v1/users/me/contacts` | tested; phone needs an SMS provider |
| Consents, append-only | `GET/PUT /v1/users/me/consents` | tested |
| Data export (GDPR art. 15/20) with step-up | `GET /v1/users/me/export` | tested |
| Account deletion with grace period, cancel, background executor | `Users/AccountDeletion.cs` | tested |
| Hash-chained, append-only audit log | `Audit/` | tested |
| Login with AUTHENTIC + transaction approvals bound to amount, currency and recipient | `Approvals/` | tested |
| Identity-verification state machine (no `verified` without all checks) | `Identity/` | tested; no document processing yet |

**Step-up rule:** export and deletion need a session opened in the last 10 minutes (`UserData:StepUpWindow`, at most 15 outside Development). Otherwise `403 step_up_required`; the app then runs the normal sign-in again (email code + passkey). Later this should become a passkey-only re-check without a new session.

## Next increments (not built)

1. **OpenIddict** (Apache-2.0) as the OAuth 2.1 / OpenID Connect server for Arabic Diraco and other relying parties: authorization code + PKCE only, no implicit or password grants, pairwise subject identifiers (already used by Login with AUTHENTIC), consent screen in the app. OpenIddict stores its clients, authorizations and tokens in PostgreSQL through EF Core; AUTHENTIC's own `identity.users` stays the user store.
2. **Admin console with RBAC**: separate staff accounts (not user accounts), passkey-only sign-in, roles `support`, `verification_reviewer`, `security_analyst`, `admin`; every staff action audited; step-up for sensitive actions; **no role can read passwords (none exist), secrets, biometric data or full identity documents**; support sees masked contact data. Fine-grained rules later with OpenFGA (Apache-2.0) if roles aren't enough.
3. **Separate encrypted document store** for identity documents (object storage with per-object keys and short retention), never in the main database or audit log.
4. **Key management**: field-encryption and signing keys in a managed secret store / HSM, or OpenBao (MPL-2.0) if self-hosted. Requires a hosting decision.
5. Redis-compatible cache for rate limits across several servers (Valkey, BSD, avoids Redis's licence change).
6. Observability with OpenTelemetry; security monitoring with Wazuh (needs hosting).

## Tools from the brief: decision

Licences are from my knowledge as of mid-2026 and **must be checked** on each project's site before adoption; several changed licence recently.

| Tool | Licence (verify) | Decision |
|---|---|---|
| OpenIddict | Apache-2.0 | **Use** (next increment) |
| ASP.NET Core Identity | MIT | Not needed: no passwords; own user tables already exist |
| Fido2 .NET (fido2-net-lib) | MIT | **In use** |
| PostgreSQL, EF Core, Npgsql | PostgreSQL / MIT | **In use** |
| Keycloak, ZITADEL (AGPL-3.0 since v3), Ory Kratos, SuperTokens, Authentik | various | **Not used**: they would own the user database, against the chosen architecture |
| Redis | RSAL/SSPL/AGPL (since 2024–2025) | Prefer **Valkey** (BSD) when a cache is needed |
| Hasura, PostgREST, Directus (BSL), ABP (LGPL + paid tiers), Orchard Core | various | **Not used**: auto-generated APIs over the database bypass the ownership checks |
| Hangfire | LGPL-3.0 (Pro paid) | Not needed yet: a hosted `BackgroundService` runs deletions |
| MinIO | AGPL-3.0 | Possible for the document store; check AGPL obligations or use cloud object storage |
| Blazor, React Admin, Refine | MIT | Candidates for the admin console |
| OpenBao | MPL-2.0 | Candidate for key management (self-hosted) |
| Keylime | Apache-2.0 | Server attestation; only relevant for own hardware |
| OPA, OpenFGA | Apache-2.0 | OpenFGA candidate for admin authorization |
| Wazuh, OpenTelemetry | GPL-2.0 / Apache-2.0 | Monitoring, needs hosting |
| Gitleaks, Trivy | MIT / Apache-2.0 | **In use** (`security/`) |
| Apple Vision | Apple SDK | Use on device for document capture / MRZ reading |
| QKMRZScanner, DocScanner, IDVKit | check each repo | Evaluate before use; MRZ parsing alone is never proof of identity |
| Faceplugin | commercial / unclear | **Not used** without a licence review and a DPIA; face data must not be stored |
