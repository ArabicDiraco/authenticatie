# AUTHENTIC

An iOS authenticator app from **Verificatie.nl**. It generates one-time codes (TOTP, RFC 6238) for two-factor authentication.

## Features

- Sign in with email: enter your email, enter the 6-digit code that was emailed, see "Email verified", and you're in

- Add accounts by scanning a QR code (`otpauth://totp/...`) or entering the key by hand
- Live 6–8 digit codes with a countdown ring; tap a code to copy it (it clears from the clipboard after 60 seconds)
- SHA1, SHA256 and SHA512, with a configurable interval
- Secrets are stored in the iOS Keychain (this device only, never synced)
- Lock with Face ID, Touch ID or the device passcode
- English interface

## Log in with AUTHENTIC: the Dot Code

<img src="docs/images/dot-code.gif" width="260" align="right" alt="The AUTHENTIC Dot Code, animated">

Websites that offer **Log in with AUTHENTIC** show the **AUTHENTIC Dot Code** instead of a QR code:
rings of blue pixels, two bullseyes, two squares and the AUTHENTIC mark in the middle. Only the
AUTHENTIC app reads it (**Scan Code** on the home screen). It carries the same login request as the
QR code, with stronger error correction, and reads straight, rotated or tilted.

- Format: [`docs/DOT-CODE.md`](docs/DOT-CODE.md)
- Encoder and reference reader for websites: [`sdk/dotcode`](sdk/dotcode/README.md)
- App reader: `Authenticatie/Approvals/DotCode.swift`; camera: `Authenticatie/Views/CodeScannerView.swift`

<br clear="right">

## Documentation

- [`docs/BLUEPRINT.md`](docs/BLUEPRINT.md): audit, architecture, data model, security design, API contracts and roadmap
- [`docs/DESIGN_SYSTEM.md`](docs/DESIGN_SYSTEM.md): house style, design tokens and components
- [`docs/DOT-CODE.md`](docs/DOT-CODE.md): the AUTHENTIC Dot Code that "Log in with AUTHENTIC" pages show

## Getting started

1. Open `Authenticatie.xcodeproj` in Xcode 26 or later (iOS 26 SDK, for Liquid Glass).
2. Select the **Authenticatie** target, then under *Signing & Capabilities* choose your team.
3. Run on an iPhone or iPad with iOS 17 or later. QR scanning needs a real device; in the simulator, use manual entry.

| | |
|---|---|
| Display name | AUTHENTIC |
| Xcode project / target | `Authenticatie` (internal name only) |
| Bundle ID | `nl.verificatie.authenticatie` |
| Minimum iOS | 17.0 |

## Domain and backend

The domain is **authic.org**. Planned hosts:

| Host | Purpose | Status |
|---|---|---|
| `api.authic.org` | REST API (`server/`), JWT issuer | Configured in code; **not deployed** (no DNS, TLS or hosting set up) |
| `authic.org` | Website, `apple-app-site-association` for passkeys and universal links | Not set up |
| `no-reply@authic.org` | Sender of sign-in codes | Needs an SMTP provider plus SPF/DKIM/DMARC on authic.org |

`AuthConfig` (`Authenticatie/Auth/EmailAuthService.swift`) chooses the server:
- **Release:** `https://api.authic.org`.
- **Debug:** the URL in the `AUTHENTIC_API_URL` environment variable (Xcode scheme → Run → Arguments), for example `http://localhost:5088` with the backend from `server/` running. Without it, `DevelopmentEmailAuthService` is used. It sends no email: the code is printed in the Xcode console and shown on the code screen.

The app refreshes the 10-minute access token automatically with the 30-day refresh token (rotated on every use). When the server ends the session, the app returns to the email screen with an explanation. See [`API_DOCUMENTATION.md`](API_DOCUMENTATION.md) for all endpoints and [`server/README.md`](server/README.md) to run the backend.

## Tests

- iOS: `AuthenticatieTests` (Cmd+U in Xcode) covers the RFC 4226/6238 vectors, Base32, otpauth:// parsing and email validation.
- Backend: `cd server && dotnet test` runs 50 integration tests against PostgreSQL.

Dependencies and licences are listed in [`SBOM.md`](SBOM.md).

## Structure

```
Authenticatie/
├── AuthenticatieApp.swift      App entry point: splash, sign-in, lock
├── DesignSystem/               House-style tokens, components and logo
├── Auth/                       Email sign-in: API client, dev stand-in, session
├── Models/Account.swift        Account model and otpauth:// parsing
├── Services/                   TOTP, Base32, Keychain, AccountStore, AppLock
├── Views/Onboarding/           Email, code and "Email verified" screens
├── Views/                      List, row, add, scanner, lock and settings screens
└── Assets.xcassets             App icon and accent colour
```
