# DIRACO apps: names and registration

How the Arabic Diraco apps are registered with DIRACO Auth (`ArabicDiraco.auth`), so "Sign in with DIRACO" works in each of them.

## Naming rule

| Field | Rule | Example |
|---|---|---|
| Client ID (`--id`) | `<product>-<platform>`, lowercase, 3–64 characters `a-z 0-9 -` (the server enforces this) | `authentic-ios` |
| Name (`--name`) | The product name users see on the consent screen | `AUTHENTIC` |
| Company (`--company`) | Always `Arabic Diraco` | |
| Callback (`--callback`) | iOS/Android: `<bundle id>:/oauth/callback` (reverse-domain scheme the app owns). Web: the exact `https://…/auth/callback` | `nl.verificatie.authenticatie:/oauth/callback` |
| Type | Mobile and single-page apps: `--public` (no secret in the app, PKCE). Server apps: confidential (no `--public`; the secret is printed once) | |

One client ID per app **and** per platform: `diro-ios` and `diro-android` are separate, so one can be switched off without the other.

## Registry

| Client ID | Name | Platform | Callback | Status |
|---|---|---|---|---|
| `authentic-ios` | AUTHENTIC | iOS | `nl.verificatie.authenticatie:/oauth/callback` | Tested on a local DIRACO server (2026-12-15); **not registered on the real server** |
| `diro-ios` | Diro | iOS | `<Diro bundle id>:/oauth/callback` | Proposed; needs Diro's real bundle ID |
| `diro-android` | Diro | Android | `<Diro application id>:/oauth/callback` | Proposed |
| `diraco-web` | DIRACO | Web | `https://diraco.com/auth/callback` | Example in the DIRACO docs |
| `diraco-payments` | Payments | Server | `--permission transactions:consume` | Example in the DIRACO docs |
| `diraco-pay-web` | Diraco Pay | Web | `https://pay.diraco.com/auth/callback` | Proposed (2026-12-16); callback as in DiracoPay's README; not registered |
| `diraco-pay-ios` | Diraco Pay | iOS | `<Diraco Pay bundle id>:/oauth/callback` | Proposed; there is no Diraco Pay iOS app yet, so no bundle ID |
| `insure` | DIRACO Insure | Web | see DIRACO docs | Example in the DIRACO docs (older name, doesn't follow the rule) |

Two different sign-in servers use client IDs, and they are separate lists:

- **DIRACO Auth** (`ArabicDiraco.auth`, "Sign in with DIRACO", OAuth): the table above, registered with `npm run register-app`.
- **AUTHENTIC sign-in server** (`server/` in this repository, "Log in with AUTHENTIC", QR / Dot Code): `diraco-auth`
  (auth.diraco.com) and `diraco-pay` (Diraco Pay), see below. `diraco-pay` there is not the same registration as
  `diraco-pay-web` here.

### Register Diraco Pay with DIRACO Auth (operator, on the real server)

```bash
npm run register-app --prefix backend -- --id diraco-pay-web --name "Diraco Pay" --company "Arabic Diraco" \
  --callback https://pay.diraco.com/auth/callback
# prints the client secret once: put it in Diraco Pay's secret store, never in the repository
```

The iOS client (`diraco-pay-ios`, `--public`) is registered only once the app and its bundle ID exist.

## Register AUTHENTIC (run by the DIRACO operator, on the real server)

```bash
npm run register-app --prefix backend -- --id authentic-ios --name "AUTHENTIC" --company "Arabic Diraco" \
  --callback nl.verificatie.authenticatie:/oauth/callback --public
```

In the app:

```swift
@StateObject var auth = DiracoAuth(configuration: .init(
    clientID: "authentic-ios",
    redirectURI: URL(string: "nl.verificatie.authenticatie:/oauth/callback")!))
```

The redirect scheme `nl.verificatie.authenticatie` must also be added under URL Types in the app's Info.plist.

## Review of the DiracoAuth Swift package (2026-12-15)

- **Where it is:** in PR #5 (`claude/wizardly-meitner-8n8gwt`) of ArabicDiraco.auth, **not on `main` yet**. Until it's merged, add the package in Xcode by that branch; with "main" Xcode finds no `Package.swift`.
- **Tests:** the package's 5 unit tests (PKCE, ID-token signature, issuer, audience, expiry, nonce, callback state, session storage) **pass**. They were run with Swift 6.0 on Linux, with swift-crypto standing in for CryptoKit in a scratch copy. The sign-in sheet (`ASWebAuthenticationSession`) and the button need Xcode and weren't compiled here.
- **Registration:** `register-app` against a local file database registered `authentic-ios` correctly as a public client. In development the server accepts any callback scheme; in production only `https:` and reverse-domain app schemes (checked).
- **Security:** PKCE S256, state, nonce, `iss` check, ES256 ID tokens against the published keys with rotation, rotating refresh tokens, Keychain storage on this device only. No problems found.
- **Note for AUTHENTIC itself:** DIRACO's sign-in page offers the email form (password, passkey, MFA) and "Log in with AUTHENTIC". Inside the AUTHENTIC app only the email form makes sense: "Log in with AUTHENTIC" would ask the same app, which isn't signed in yet, to approve. Adding "Sign in with DIRACO" to AUTHENTIC would change its approved sign-in (email → code → passkey), so it's an owner decision and **not wired into the app**. The natural place for "Sign in with DIRACO" is the other apps (Diro, Insure, web).

## DIRACO as a client of the AUTHENTIC sign-in server (operator)

The DIRACO web app shows "Sign in to DIRACO" with the AUTHENTIC code. For that, DIRACO must be a registered
client of the AUTHENTIC sign-in server. The operator does this; nothing below is filled in, because the
secret and the production address are the owner's. Development clients and the configuration format are in
`docs/LOGIN_WITH_AUTHENTIC.md` (PR #2, `claude/affectionate-clarke-xhhyki`).

1. **Choose the client:** id `diraco-auth`, name `DIRACO` (shown in the app on the approval screen), domain
   `diraco.com` (logo).
2. **Make the secret** on a trusted machine: `openssl rand -base64 32`. Don't paste it into chat, tickets or the repository.
3. **AUTHENTIC server** (configuration, not the repository): `Approvals__Clients__N__Id=diraco-auth`,
   `...__Name=DIRACO`, `...__Domain=diraco.com`, `...__SecretSha256=` the output of
   `printf %s "<secret>" | sha256sum`, and `...__ReturnUrls__0=` DIRACO's exact return address:
   `{APP_BASE_URL}/authentic/return` of the DIRACO web app (or `AUTHENTIC_RETURN_URL` if DIRACO sets it).
   It must match byte for byte; the server refuses any other return URL (400).
4. **DIRACO's secret store** (ArabicDiraco.auth backend): `AUTHENTIC_BASE_URL` (the AUTHENTIC API, default
   `https://api.authic.org`), `AUTHENTIC_CLIENT_ID=diraco-auth`, `AUTHENTIC_CLIENT_SECRET=<secret>`.
5. **Check** on a test account: the page shows the QR code and the code K7Q-4M2 style; scanning it in AUTHENTIC
   shows "DIRACO", the same code, the countdown (2 minutes), browser and IP; approving logs the browser in.

### What the app checks when it scans the code

- Only `https://id.authic.org/{hash}/{id}/{token}/{code}` and the app's own `authentic://login/…` are opened,
  with no port, user name, query or fragment, and only when the hash matches. Everything else gets a message
  (other host, not https, changed code, other link) and is never opened.
- The Dot Code carries the same request as the QR; the reader is tested against codes from DIRACO's encoder
  (`AuthenticatieTests/DotCodeVectors`, made by `sdk/dotcode/tools/swift-vectors.mjs`).
- A used, expired or unknown request is an error; "You're logged in" only appears when the server confirms
  the approval just signed.
- Same phone: "Open AUTHENTIC" on the DIRACO page opens `authentic://login/…`; after the answer the app offers
  "Back to DIRACO", which opens the registered `/authentic/return`. A real universal link (`applinks:id.authic.org`)
  needs the paid Apple team and an `apple-app-site-association` file on id.authic.org: not set up.

### Owner decisions (not done)

- **`AUTHENTIC_DOT_CODE=true`** on the DIRACO server: only after the AUTHENTIC version with the Dot Code reader
  is in the App Store. Until then DIRACO shows the QR code, which every AUTHENTIC version reads.
- The production DIRACO address, the client secret and the AUTHENTIC API deployment.
- DIRACO doesn't send a location with its requests yet; the approval screen then says "Not shared by DIRACO".
  DIRACO can add `requester.location` (for example a city from its edge network) in `backend/src/routes/authentic.ts`.
