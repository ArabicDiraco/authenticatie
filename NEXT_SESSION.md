# Next session — start here

1. Read `PROJECT_MASTER.md` and `TASK_QUEUE.md`.
2. Backend: `cd server && dotnet test` needs PostgreSQL. In the cloud container: start the test cluster
   `su postgres -c "/usr/lib/postgresql/16/bin/pg_ctl -D /var/lib/postgresql/authentic-test -o '-p 55432 -k /tmp' -l /tmp/pg.log start"` (role `authentic_test`).
   Expect **131 passed**. SDK: `cd sdk/node && npm test` (4 offline; e2e needs a running API, see `docs/LOGIN_WITH_AUTHENTIC.md`).
3. iOS: builds in CI. `.github/workflows/ios-build.yml` (macos-26, Xcode 26.6) uploads an unsigned `.ipa` on every iOS change;
   install with Sideloadly. 18 Dec 2026: first real-iPhone test passed against the live `https://api.authic.org`
   (email code sign-in, Home, Authenticator). Passkeys need a paid Apple team + AASA; the test `.ipa` offers
   "Skip for now (test build)" (`PASSKEY_OPTIONAL`). The deployed API is older than this branch (no `/v1/gov/me`).
4. Swift syntax check without Xcode: tree-sitter script (see `TEST_REPORT.md`); `#Preview` and one multi-line `|` expression in `TOTP.swift` are known grammar gaps, not errors.
5. The UI is a 1:1 copy of the three design sheets (see `docs/preview/`). Keep that style. Then continue `TASK_QUEUE.md` "Next" (item 2b: identity beyond the screens).
6. Login with AUTHENTIC is complete on the server and SDK side; the iOS side is written but needs a real-iPhone test (Secure Enclave doesn't exist in the Simulator).
7. EU Digital Identity Wallet (EUDI Wallet Kit 1.1.1 (1.2+ needs Swift 6.4), Apache-2.0) is written but not compiled: follow `docs/EU_WALLET.md` "Not verified yet". Never copy code from the EUPL `eudi-app-ios-wallet-ui`.
8. Sign-in is welcome → email → code → passkey (`docs/PASSKEYS.md`). Server done and tested; iOS written, not compiled, and needs the associated domain + AASA file before passkeys work on a phone.
9. User data: the app has screens for profile, export and deletion (`PersonalDetailsView`, `PrivacyDataView`). Consents are still server-only: they need a published privacy policy and its `policyVersion`. Plan in `docs/IDENTITY_PLATFORM.md` (next: OpenIddict, admin console with RBAC). Production needs `UserData:FieldKeys` + `UserData:ActiveFieldKey` in the secret store.
10. Don't: use the logo.dev **secret** key (only `pk_…` in Info.plist), deploy, buy services, rename the bundle ID, redraw the official logo symbol, or show "verified" without all server checks.
