# AUTHENTIC: bank-grade security for Arabic Diraco / Diro

Status 2026-12-15. This document lists, control by control, which banking requirements AUTHENTIC
already meets **in code and tests**, and which ones still need the owner, a vendor or an auditor.

> **Honest scope.** No app becomes "bank proof" through code alone. A bank (or a payment institution
> such as Diraco) has to show this to its supervisor (e.g. DNB / the AFM in the Netherlands)
> with an independent penetration test, a DPIA and an ICT risk framework (DORA). The code below is built so
> it can pass that review. It has **not** been audited yet, and the iOS app has not been compiled yet.

## 1. PSD2 strong customer authentication (RTS, Delegated Regulation (EU) 2018/389)

| RTS | Requirement | AUTHENTIC | Evidence |
|---|---|---|---|
| Art. 4(1) | Two independent factors | **Possession**: a P-256 key generated in the iPhone's Secure Enclave, which can't be exported. **Inherence**: every signature needs Face ID / Touch ID (`.biometryCurrentSet`). | `DeviceKeyStore`, `ApprovalEndpoints.Decide` |
| Art. 4(2) | Authentication code can't be forged or derived | ECDSA signature over a server-built text; the server verifies with the registered public key | `ApprovalRules.Verify`, tests `Payment_SignatureIsBound…`, `Payload_ContainsEveryDetail…` |
| Art. 4(3)(b) | At most 5 failed attempts | E-mail codes: 5 tries, then the code is dead. Face ID lockout is enforced by iOS. | `AuthOptions.MaxAttemptsPerCode = 5`, `EmailSignInTests` |
| Art. 4(3)(d) | Online session idle ≤ 5 min | App lock: Immediately / 1 min / 5 min only. Approval requests live 2 min. **Production refuses to start above 5 min.** | `AppLock.AutoLock`, `ProductionSafetyTests` |
| Art. 5 | **Dynamic linking**: the payer sees amount + payee, the code is bound to them, any change invalidates it | Amount, currency and recipient are shown in the app and are part of the signed text. A changed amount or a replayed "reject" fails. Services re-check with `verifyApproval(state, {transaction})`. | tests `Payment_SignatureIsBoundToAmountCurrencyAndRecipient`, SDK `transaction_mismatch` test |
| Art. 9 | Independence of the factors on a multi-purpose device | Secure Enclave = a separate secure execution environment. Re-enrolling Face ID invalidates the key. | `.biometryCurrentSet` |
| Art. 22–27 | Security of credentials: creation, binding to the user, renewal, destruction | Key created on the device. Registration needs proof of possession. The key is bound to the user **and to the sign-in session**. It is switched off on logout, device removal or token theft. It can be removed in the app. | `RegisterKey`, `RevokeKeysOfSessionAsync`, tests below |

## 2. Account-takeover protection (what banks add on top of PSD2)

| Control | Status | Tests |
|---|---|---|
| **New device can't approve payments for 24 h** (logins work at once). Production refuses a delay under 1 h. | Done | `NewDevice_CanApproveLogins_ButNotPayments_ForTheFirst24Hours`, `Production_WithWeakenedApprovalRules_DoesNotStart` |
| **Re-login on the same iPhone keeps its trust.** The same Secure Enclave key proves it's the same phone. | Done | `Key_WorksOnlyInItsOwnSession_AndKeepsTrustAfterLogoutOnTheSamePhone` |
| **"Remove device" kills its approval key.** If that phone comes back, it's a new device again. | Done | `RemovedDevice_LosesItsKey_AndStartsOverIfItComesBack` |
| **Key works only in its own session**, even if another session of the same user presents a valid signature | Done (mutation-tested) | `ActiveKey_CannotBeUsedFromAnotherSessionOfTheSameUser` |
| Refresh-token theft detection ends the session **and** its approval key | Done | `SessionTests` + `RevokeKeysOfSessionAsync` |
| Another account can't take over this phone's key; one key per session | Done | `Key_OfAnotherAccount_CannotBeRegistered_AndOneKeyPerSession` |
| Approval request: 256-bit one-time scan token, first account wins, 2-minute lifetime | Done | `LoginApprovalTests` |
| Every approval, rejection, blocked payment and key change goes into the hash-chained audit log | Done | `security.new_device_payment_blocked`, `device_key.*`, `login.*` |
| Pairwise user ids per service (Diro can't correlate users with other services) | Done | `PairwiseSubject_DiffersPerService_StablePerUser` |
| Scam warning on payment approvals ("Diro will never call you to ask for an approval") | Done (iOS) | `ApprovalRequestView` |
| Approval screen never appears over the lock screen | Done (iOS) | `RootTabView` |

## 3. OWASP MASVS v2 (mobile), level L2 + R as used for banking apps

| Group | Done | Still open |
|---|---|---|
| STORAGE | Secrets in Keychain `ThisDeviceOnly`, never synced. Key handle `WhenUnlockedThisDeviceOnly`. Clipboard: local-only, expires after 60 s. | TOTP items use `AfterFirstUnlockThisDeviceOnly`; consider `WhenUnlocked` (needs a migration) |
| CRYPTO | CryptoKit / Secure Enclave, ES256 tokens, HMAC-SHA256 for codes and e-mail addresses | — |
| AUTH | Biometric-bound key, server-side session revocation checked on every request, refresh-token rotation with reuse detection | Passkeys (FIDO2) for the first sign-in instead of e-mail OTP |
| NETWORK | HTTPS only (ATS), HSTS on the fallback page | **Certificate pinning**: needs the production certificate or key of api.authic.org |
| PLATFORM | Codes and approval details hidden while the screen is recorded or mirrored. App-switcher snapshot covered by the lock view. | — |
| CODE | No third-party SDKs in the app (SBOM) | Compile with Xcode 26; static analysis in CI |
| RESILIENCE | Jailbreak / hooking heuristics (files, sandbox escape, Substrate / Frida / ElleKit libraries). **Payments are blocked on a modified iPhone**; logins show a warning. | **App Attest** (server-verified genuine app + device): needs a paid Apple Developer team. Obfuscation and anti-debugging are optional. |
| PRIVACY | No analytics. logo.dev only sees service domains (can be turned off). Data minimisation in the audit log. | DPIA before launch |

The jailbreak checks are **heuristics**: they raise the bar, but an expert can hide from them. Only App Attest gives the
server a guarantee, and it is the most important next step once there is a paid Apple team.

## 4. DORA (Regulation (EU) 2022/2554), organisational, mostly outside the code

| Area | What the code provides | What Diraco / the owner must arrange |
|---|---|---|
| ICT risk management | Audit log, fail-closed production config, SBOM, threat notes in `SECURITY_REPORT.md` | ICT risk framework, asset register, a named responsible person |
| Incident reporting | Audit events (`security.*`) to feed a SIEM | SIEM/monitoring, 24/7 on-call, reporting to the supervisor |
| Resilience testing | 88 backend tests + SDK end-to-end tests | **Independent penetration test** (app + API), later TLPT if Diraco is in scope |
| Third-party risk | No third-party SDKs in the app; logo.dev documented | Contracts / exit plans for hosting, e-mail (SMTP), the KYC vendor |

## 5. Needs the owner (can't be done from code)

1. **Paid Apple Developer team**: App Attest, Associated Domains (id.authic.org), push notifications, TestFlight.
2. **Hosting and keys**: api.authic.org with TLS, keys in an HSM/KMS (ES256 signing key, OTP pepper), backups, WAF.
3. **Certificate pinning**, once the production certificate/key is known.
4. **Penetration test** by an independent firm (OWASP MASTG + API), then fix the findings.
5. **DPIA** and privacy statement; contracts with Diraco on roles (who is the controller).
6. **KYC / liveness vendor** for identity verification (still shown as "not verified").
7. **Rotate the logo.dev secret key** that was shared in chat.
