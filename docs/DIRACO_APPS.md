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
| `insure` | DIRACO Insure | Web | see DIRACO docs | Example in the DIRACO docs (older name, doesn't follow the rule) |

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
