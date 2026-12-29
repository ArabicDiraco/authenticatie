# Sign-in: email → email code → passkey

AUTHENTIC has no passwords. Sign-in is:

1. **Welcome** — clean white screen, AUTHENTIC logo, "Sign in", link to Terms of Use and Privacy Policy.
2. **Email** — `POST /v1/auth/email/start`.
3. **Email code** — `POST /v1/auth/email/verify`.
4. **Passkey**
   - **First sign-in** (the account has no passkey): the code returns tokens with `passkeySetupRequired: true`.
     The app creates a passkey (`/v1/passkeys/register/options` → iOS → `/v1/passkeys/register`) and only
     then stores the session.
   - **Every later sign-in** (the account has a passkey): the code returns **no session**, only
     `{ "status": "passkey_required", "ticket", "options" }`. The passkey answers the challenge at
     `POST /v1/auth/passkey`, which creates the session.

So once a passkey exists, a stolen email inbox alone can't sign in.

## Server rules (tested, `PasskeyTests`, 8 tests)

| Rule | Where |
|---|---|
| Relying party `authic.org`, origin `https://authic.org` only | `Passkeys` config, Fido2NetLib |
| User verification (Face ID / passcode) required, for creating and for using | options + verification |
| Ticket is single use, 5 minutes, burns after 3 wrong answers (429) | `PasskeyEndpoints` |
| The passkey must belong to the ticket's user and not be removed | `PasskeyEndpoints` |
| Signature counter replay refused | Fido2NetLib + stored `sign_count` |
| A registration is bound to the user **and** session that asked for it | ceremony row |
| Max 10 passkeys per user; the last one can't be removed | `PasskeyEndpoints` |
| Audit: `auth.email.verified` (`next=passkey`), `auth.passkey.verified`, `passkey.created`, `passkey.removed` | hash-chained audit log |

## Recovery codes (lost every passkey)

- Security Settings → Recovery Codes makes 10 single-use codes (`POST /v1/recovery/codes`). They are shown once; the
  server stores only an HMAC keyed with `Auth:OtpPepper`, so changing that pepper makes all codes unusable.
- Making a set needs a sign-in from the last 10 minutes (step-up) and replaces the old set.
- At the passkey step, `POST /v1/auth/recovery` `{ ticket, code }` signs in. The email code is still needed first, and
  wrong codes share the ticket's limit of 3 attempts. The app then asks for a new passkey.
- After a recovery **all** approval keys of the account count as new: payments wait `Approvals:NewDevicePaymentDelay`
  (24 hours), logins work at once.
- Old passkeys stay until the user removes them in Security Settings → Passkeys.
- Someone without passkeys and without codes still needs support.
- Audit: `recovery_codes.created`, `auth.recovery.used`, `auth.recovery.failed`. Tests: `RecoveryCodeTests`.

## What the owner must do before passkeys work on an iPhone

iOS only creates passkeys for `authic.org` when the app and the domain point at each other:

1. Paid Apple Developer team. Enable **Associated Domains** for `nl.verificatie.authenticatie`.
2. Add `docs/templates/Authenticatie.entitlements` to the target (Signing & Capabilities → Associated Domains → `webcredentials:authic.org`).
3. Publish `docs/templates/apple-app-site-association.json` at
   `https://authic.org/.well-known/apple-app-site-association` (no redirect, `application/json`), with
   `TEAMID` replaced by the real team ID.
4. Server config: `Passkeys:RpId=authic.org`, `Passkeys:Origins=["https://authic.org"]` (defaults).

Until then, iOS refuses with "Passkeys aren't available for this app yet". Release builds can't
continue past that step. Development builds show "Skip (development build)", and the unsigned test
.ipa from the `ios-build` workflow (compiled with `PASSKEY_OPTIONAL`) shows "Skip for now (test build)",
so the rest of the app can be tested on a phone with a free Apple ID. The signed and App Store builds have no skip.

## Not built yet (open)

- First sign-in trusts the email code alone, as before; the passkey protects every sign-in after it.

## Verified

- Backend: `dotnet test` 96 passed, including the 8 passkey tests with a software authenticator
  (P-256, "none" attestation) and mutation checks.
- iOS: written without a compiler. Only the syntax check ran. Not tested on an iPhone.
