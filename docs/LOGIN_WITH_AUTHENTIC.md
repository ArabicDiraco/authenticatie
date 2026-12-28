# Log in with AUTHENTIC: integration guide

For services such as **auth.diraco.com** (website) and the **Diro** mobile bank app. AUTHENTIC
confirms the user on their iPhone with Face ID. The approval is signed by a key in the iPhone's Secure
Enclave, and your server can check that signature itself.

## The two ways in, and how you tell them apart

| `channel` | Where the user starts | What they do | What you get back |
|---|---|---|---|
| `qr` | a web page (auth.diraco.com) | scans the QR code **with the AUTHENTIC app** | `state.channel = "qr"`, `result.channel = "qr"` |
| `app` | your mobile app (Diro) | taps **Log in with AUTHENTIC**, which opens AUTHENTIC; AUTHENTIC returns to your app | `state.channel = "app"`, `result.channel = "app"` |

`result.authenticator` is always `"AUTHENTIC"`. Together with `channel` you know exactly how the user logged in:
AUTHENTIC via the web QR, or AUTHENTIC via the Diro app button. Your own non-AUTHENTIC Diro logins
(password, bank app login) are outside this API. Record them in your own session as e.g. `method = "diro-app"`.

## The link

```
https://id.authic.org/{hash}/{id}/{token}/{code}        (in the QR, and the web fallback)
authentic://login/{hash}/{id}/{token}/{code}            (appLink, opened by your app)
```

| Part | Meaning |
|---|---|
| `hash` | 16 chars: base64url(SHA-256("{id}:{token}:{code}")), integrity check |
| `id` | login request id (UUID, lower case) |
| `token` | 256-bit one-time scan token; whoever scans first claims the request |
| `code` | 6-character serial code, shown as `K7Q-4M2` on your page **and** in the app, so the user can compare them |

A request lives for **2 minutes** and can be approved once.

## Server API (client credentials: HTTP Basic `client_id:client_secret`)

Base URL `https://api.authic.org` (development: `http://localhost:5080`).

- `POST /v1/login-requests` with `{ channel: "qr"|"app", platform?, returnUrl?, requester?: {ip, userAgent, location}, transaction?: {amount, currency, recipient} }`
  returns `201 { id, link, appLink, code, displayCode, expiresAt, qrSvg }`.
  - `returnUrl` must be registered exactly. AUTHENTIC adds `?authentic_request={id}&authentic_status=approved|rejected`
    when it sends the user back. Treat that as a hint only.
  - `transaction` turns it into a **payment approval**. The app shows the amount and recipient, and the signature covers them.
- `GET /v1/login-requests/{id}` returns `{ id, status, channel, expiresAt, result, decidedBy }`, with status `pending | claimed | approved | rejected | expired`.
  `result` (only when approved) has `{ subject, email, approvedAt, authenticator, channel, deviceName, signedPayload, signature, devicePublicKey }`.
  `decidedBy` (only when rejected) is `{ subject, decidedAt, signed }`: who declined, with the same pairwise `subject` an
  approval gives, so you can count a declined sign-in against the right account. `signed` is true when the phone signed the decline.
- `POST /v1/login-requests/{id}/report` with `{ reason, reference?, until? }` flags the account that approved or declined that
  request after a security event on your side (sdk: `reportLoginRequest`). `reason` is 3 to 40 of `a-z` and `_` (for example
  `wireless_blocked`), `reference` your own case number (at most 64 characters), `until` at most and by default 30 days ahead.
  While the flag lasts that person **can't approve payments for your service** (`approve` answers `403 account_flagged`, the
  request stays open so they can still decline); logins keep working, and the AUTHENTIC app shows the flag (`GET /v1/me` → `flags`).
  Repeating it extends the end date. `409 login_request_undecided` for a request nobody decided, `404` for another service's request.
- `POST /v1/flags/clear` with `{ subject }` lifts your service's flags on that account (sdk: `clearFlags`), for example once your
  fraud desk has released the person. Returns `{ cleared }`. Other services' flags are untouched; flags also end on their own.

`subject` is the stable user id **for your service** (pairwise: another service sees a different value).

### Always verify before you create a session

`sdk/node` → `authentic.verifyApproval(state, { id, transaction })` checks all of the following:
1. `status === "approved"`, and it's the request you created,
2. `signedPayload` names that request, **your** client id, `decision=approve`, and for payments
   exactly `amount currency to recipient` as you sent it (amount with 2 decimals),
3. the ECDSA P-256 / SHA-256 DER `signature` over `signedPayload` verifies with `devicePublicKey`.

Signed text format (one line per field, `\n` separated):
```
AUTHENTIC-APPROVAL-v1
id=<id>
client=<client id>
code=<code>
challenge=<challenge>
transaction=<125.50 EUR to NL91 … | none>
decision=approve
```

### Bind the request to the browser or app that started it

Keep the request id on the server, tied to the visitor through an HttpOnly cookie or your app session. **Never** finish a
login because a browser presents a request id. See `sdk/node/example/server.js`.

## What's in `sdk/`

| Folder | For | Tested here |
|---|---|---|
| `sdk/node` | auth.diraco.com backend: create / poll / verify | yes: 4 offline tests + 3 end-to-end tests against the real API |
| `sdk/node/example/server.js` | complete reference backend + demo page | yes: browser test with Chromium, QR decoded from the page |
| `sdk/web/authentic-login.js` | button + QR + code + countdown for the web page | yes: same browser test |
| `sdk/swift/AuthenticLogin` | Swift package with `AuthenticLoginButton` for the Diro iOS app | syntax-checked only; no Xcode here |
| `sdk/id-authic-org` | fallback page for camera-app scans | yes: hash check, tamper case |

## Registering a service

Add it to `Approvals:Clients` in the API configuration: `Id`, `Name` (shown in the app), `Domain` (logo), `SecretSha256`
(SHA-256 hex of a random secret; the secret itself goes only to the service), and exact `ReturnUrls`.
Development has three clients (secrets are for development only):

| Client id | Dev secret | Return URLs | Used by |
|---|---|---|---|
| `diraco-dev` | `dev-only-diraco-secret` | `diro://authentic/return`, `http://localhost:5173/authentic/return` | `sdk/node/example`, SDK tests |
| `diraco-pay` | `dev-only-diraco-pay-secret` | `http://localhost:3003/authentic/return`, `diro://authentic/return` | Diraco Pay website and the Diro app through it |
| `diraco-auth` | `dev-only-diraco-auth-secret` | `http://localhost:4200/authentic/return` | auth.diraco.com (ArabicDiraco.auth) |

Production clients need new secrets, created by the owner. They are not in the repository: set them on the
API server as configuration, for example as environment variables (ASP.NET Core binds `__` to `:` and list indexes):

```
Approvals__Clients__0__Id=diraco-pay
Approvals__Clients__0__Name=Diraco Pay
Approvals__Clients__0__Domain=diraco.com
Approvals__Clients__0__SecretSha256=<sha256 hex of the Diraco Pay secret>
Approvals__Clients__0__ReturnUrls__0=https://pay.diraco.com/authentic/return
Approvals__Clients__0__ReturnUrls__1=diro://authentic/return
Approvals__Clients__1__Id=diraco-auth
Approvals__Clients__1__Name=DIRACO
Approvals__Clients__1__Domain=diraco.com
Approvals__Clients__1__SecretSha256=<sha256 hex of the auth.diraco.com secret>
Approvals__Clients__1__ReturnUrls__0=https://auth.diraco.com/authentic/return
```

Make a secret with `openssl rand -base64 32`, give it only to that service (`AUTHENTIC_CLIENT_SECRET`), and store
`printf %s "<secret>" | sha256sum` on the API. No CORS setting is needed: services call the API from their
server with HTTP Basic, never from the browser.

### One sign-in server for several platforms

The app shows the name of the client that made the request. A shared sign-in server (auth.diraco.com) uses one client
for every platform, so without more information the user always sees the same name. Register its platforms:

```
Approvals__Clients__1__Platforms__0__Id=diraco-pay-web
Approvals__Clients__1__Platforms__0__Name=Diraco Pay
Approvals__Clients__1__Platforms__0__Domain=pay.diraco.com
Approvals__Clients__1__Platforms__1__Id=insure
Approvals__Clients__1__Platforms__1__Name=DIRACO Insure
```

and send the platform with each request: `createLoginRequest({ platform: 'diraco-pay-web', … })`. Use the platform's
client ID from `docs/DIRACO_APPS.md`. Determine it on the server from the sign-in in progress, and don't trust a value from the browser
without checking it. The name comes from this configuration; an unregistered platform gets `400 unknown_platform`.
The signed text and `subject` still use the client id, so existing accounts and approvals keep working.

## Try it locally

```
# 1. API (Development) on :5080, see server/README
# 2. Demo website
AUTHENTIC_BASE=http://127.0.0.1:5080 AUTHENTIC_CLIENT_ID=diraco-dev AUTHENTIC_CLIENT_SECRET=dev-only-diraco-secret \
  node sdk/node/example/server.js           # http://localhost:5173
#    or play the iPhone yourself against any page that shows a request (Development API only):
AUTHENTIC_BASE=http://127.0.0.1:5080 AUTHENTIC_LOG=<api log> node sdk/node/example/dev-iphone.mjs '<link or appLink>' [--reject]
# 3. Tests
cd sdk/node && AUTHENTIC_E2E_BASE=http://127.0.0.1:5080 AUTHENTIC_E2E_LOG=<api log> npm test
```

## Rules the Diro team should know about (bank-grade)

- **New devices:** a newly added iPhone can approve **logins** at once, but **payments** only after 24 hours
  (`Approvals:NewDevicePaymentDelay`, at least 1 hour in production). Until then `approve` answers `403 device_too_new`.
  The request stays open, so the user can still reject. Show your customer a clear message, e.g. "Approve this payment in the
  Diro app another way, or try again after <time>".
- **Same phone, new login:** the app binds its existing Secure Enclave key again, so the 24 hours don't start over.
- **Removed or lost phone:** removing it in Trusted Devices (or a detected token theft) switches its key off at once.
  If that phone comes back, it counts as new again.
- **Modified (jailbroken) iPhones:** the app refuses payment approvals (a heuristic, see `docs/BANK_GRADE_SECURITY.md`).
- Development uses `NewDevicePaymentDelay: 00:00:00`, so you can test payments right away.
- **Flagged accounts:** after a service reports a security event (`/report`), payment approvals for that service answer
  `403 account_flagged` until the service clears the flag or it ends (at most 30 days). Explain it to your customer
  ("Payments are paused while our fraud team reviews your account") rather than showing a generic error.
