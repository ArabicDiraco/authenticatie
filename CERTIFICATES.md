# Certificates and keys AUTHENTIC needs

None of these can be created or installed from this repository: they belong to accounts the owner
controls (Apple, the domain, hosting) and some cost money. **Never commit a private key, .p12,
.p8 or .mobileprovision to git.** The ✱ items are needed before the first TestFlight build.

## Apple (paid Apple Developer Program, €99/year, organisation enrolment needs a D-U-N-S number)

| Item | What for | Where | Notes |
|---|---|---|---|
| ✱ Apple Development certificate | Run on your own iPhone | Xcode → Settings → Accounts → Manage Certificates | Xcode creates it ("Automatically manage signing") |
| ✱ Apple Distribution certificate | TestFlight and App Store | Same | Private key stays in the Mac's keychain; back it up encrypted |
| ✱ App ID `nl.verificatie.authenticatie` | Bundle identity | developer.apple.com → Identifiers | Capabilities: Associated Domains, Push Notifications, App Attest |
| ✱ Provisioning profiles | Ties app, certificate and devices | Xcode (automatic) | |
| APNs auth key (.p8) | Push approvals | developer.apple.com → Keys | One key for all apps; store in the server's secret store, never in git |
| App Attest | Proves requests come from the real app | Capability on the App ID | Server-side verification still to build |
| Associated Domains | Passkeys (`webcredentials:authic.org`) and universal links | App ID + `docs/templates/Authenticatie.entitlements` | Needs the AASA file below |

## Domain and servers (authic.org)

| Item | What for | How |
|---|---|---|
| TLS certificate for `authic.org`, `api.authic.org`, `id.authic.org` | HTTPS | Let's Encrypt (free, automatic renewal) or the hosting provider's managed certificates |
| `/.well-known/apple-app-site-association` | Passkeys | `docs/templates/apple-app-site-association.json` with the Team ID |
| CAA DNS record | Only your CA may issue certificates | e.g. `authic.org CAA 0 issue "letsencrypt.org"` |
| HSTS (and later preload) | Browsers always use HTTPS | The API already sends HSTS outside Development |
| SPF, DKIM, DMARC | Sign-in emails aren't spoofed | DNS + email provider |

## App ↔ server (certificate pinning)

The app pins the **public key** (SPKI SHA-256) of api.authic.org, not the certificate, so normal
renewals keep working. Pin two keys: the current one and a backup key generated offline.

```bash
# SPKI pin of a live server
openssl s_client -connect api.authic.org:443 -servername api.authic.org </dev/null 2>/dev/null \
 | openssl x509 -pubkey -noout | openssl pkey -pubin -outform der | openssl dgst -sha256 -binary | base64
# SPKI pin of a backup key (keep the key offline, encrypted)
openssl ecparam -name prime256v1 -genkey -noout -out backup.key
openssl pkey -in backup.key -pubout -outform der | openssl dgst -sha256 -binary | base64
```

Put both values in `Config/Info.plist` → `AUTHENTICPinnedKeys` (see `Authenticatie/Network/PinnedSession.swift`).

## Server signing keys (already supported, values from the secret store)

| Setting | What | Rotation |
|---|---|---|
| `Auth:SigningKeyPem` | P-256 key for access tokens (ES256) | Yearly or on suspicion |
| `Auth:OtpPepper` | Pepper for email-code hashes | With care (invalidates open codes only) |
| Client secrets (`Approvals:Clients`) | Diraco web/app | Store only SHA-256; rotate per client |

## EU Digital Identity Wallet

Production needs a **certified wallet provider** and the EU trust lists; the test certificates in
`Authenticatie/Resources/EUDI/` are for the EU test services only.
