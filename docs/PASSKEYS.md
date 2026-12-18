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

- **Recovery when every passkey is lost** (new phone without iCloud Keychain). Today this needs support.
  A safe recovery flow (e.g. identity check + waiting period) needs an owner decision.
- **Managing passkeys in the app** (list / remove). The API exists (`GET /v1/passkeys`, `DELETE /v1/passkeys/{id}`); no screen yet.
- First sign-in trusts the email code alone, as before; the passkey protects every sign-in after it.

## Verified

- Backend: `dotnet test` 96 passed, including the 8 passkey tests with a software authenticator
  (P-256, "none" attestation) and mutation checks.
- iOS: written without a compiler. Only the syntax check ran. Not tested on an iPhone.
