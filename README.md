# Authenticatié

An iOS authenticator app from **Verificatie.nl**. It generates one-time codes (TOTP, RFC 6238) for two-factor authentication.

## Features

- Add accounts by scanning a QR code (`otpauth://totp/...`) or entering the key by hand
- Live 6–8 digit codes with a countdown ring; tap a code to copy it (it clears from the clipboard after 60 seconds)
- SHA1, SHA256 and SHA512, with a configurable interval
- Secrets are stored in the iOS Keychain (this device only, never synced)
- Lock with Face ID, Touch ID or the device passcode
- Dutch interface

## Getting started

1. Open `Authenticatie.xcodeproj` in Xcode 16 or later.
2. Select the **Authenticatie** target, then under *Signing & Capabilities* choose your team.
3. Run on an iPhone or iPad with iOS 17 or later. QR scanning needs a real device; in the simulator, use manual entry.

| | |
|---|---|
| Display name | Authenticatié |
| Bundle ID | `nl.verificatie.authenticatie` |
| Minimum iOS | 17.0 |

## Structure

```
Authenticatie/
├── AuthenticatieApp.swift      App entry point and lock handling
├── Models/Account.swift        Account model and otpauth:// parsing
├── Services/                   TOTP, Base32, Keychain, AccountStore, AppLock
├── Views/                      List, row, add, scanner, lock and settings screens
└── Assets.xcassets             App icon and accent colour
```
