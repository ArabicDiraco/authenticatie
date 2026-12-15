# AUTHENTIC

An iOS authenticator app from **Verificatie.nl**. It generates one-time codes (TOTP, RFC 6238) for two-factor authentication.

## Features

- Sign in with email: enter your email, enter the 6-digit code that was emailed, see "Email verified", and you're in

- Add accounts by scanning a QR code (`otpauth://totp/...`) or entering the key by hand
- Live 6–8 digit codes with a countdown ring; tap a code to copy it (it clears from the clipboard after 60 seconds)
- SHA1, SHA256 and SHA512, with a configurable interval
- Secrets are stored in the iOS Keychain (this device only, never synced)
- Lock with Face ID, Touch ID or the device passcode
- Dutch interface

## Documentation

- [`docs/BLUEPRINT.md`](docs/BLUEPRINT.md): audit, architecture, data model, security design, API contracts and roadmap
- [`docs/DESIGN_SYSTEM.md`](docs/DESIGN_SYSTEM.md): house style, design tokens and components

## Getting started

1. Open `Authenticatie.xcodeproj` in Xcode 16 or later.
2. Select the **Authenticatie** target, then under *Signing & Capabilities* choose your team.
3. Run on an iPhone or iPad with iOS 17 or later. QR scanning needs a real device; in the simulator, use manual entry.

| | |
|---|---|
| Display name | AUTHENTIC |
| Xcode project / target | `Authenticatie` (internal name only) |
| Bundle ID | `nl.verificatie.authenticatie` |
| Minimum iOS | 17.0 |

## Email sign-in backend

The sign-in screens call a REST API set in `AuthConfig.apiBaseURL` (`Authenticatie/Auth/EmailAuthService.swift`):

| Request | Body | Success |
|---|---|---|
| `POST /v1/auth/email/start` | `{ "email", "preferEmailContact" }` | `2xx`, the server emails a 6-digit code |
| `POST /v1/auth/email/verify` | `{ "email", "code" }` | `200 { "accessToken", "refreshToken", "expiresIn" }` |

Error statuses: `400/401/422` invalid email or code, `410` code expired, `429` too many attempts.

While `apiBaseURL` is `nil`:
- **Debug builds** use `DevelopmentEmailAuthService`. It sends no email: the code is printed in the Xcode console and shown in orange on the code screen.
- **Release builds** refuse to sign in ("The sign-in server isn't configured").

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
