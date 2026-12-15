# Prompt: add "Log in with AUTHENTIC" to auth.diraco.com and the Diro app

Paste everything below the line into the AI assistant, or hand it to the developer who builds
auth.diraco.com / the Diro app. Give them the `sdk/` folder and `docs/LOGIN_WITH_AUTHENTIC.md` from this repository too.

---

You are adding **"Log in with AUTHENTIC"** to two products of Arabic Diraco: the website
**auth.diraco.com** (login page) and the **Diro** iOS mobile bank app. AUTHENTIC is the company's
authenticator app. The user confirms on their iPhone with Face ID, and the approval is signed by a
Secure Enclave key that you verify on your server.

**Read first:** `docs/LOGIN_WITH_AUTHENTIC.md`. Use the provided SDKs, don't re-implement them:
`sdk/node` (server), `sdk/web/authentic-login.js` (browser), `sdk/swift/AuthenticLogin` (iOS).
`sdk/node/example/server.js` is a working reference backend.

**Configuration (server only, never in a browser or app):**
`AUTHENTIC_BASE=https://api.authic.org`, `AUTHENTIC_CLIENT_ID`, `AUTHENTIC_CLIENT_SECRET`
(from the AUTHENTIC owner; development: `http://localhost:5080`, `diraco-dev`, `dev-only-diraco-secret`).
Registered return URLs: `diro://authentic/return` (app) and `https://auth.diraco.com/authentic/return` (mobile web).

### 1. auth.diraco.com: backend
- `POST /authentic/start` (body `{channel}`; `"qr"` on desktop, `"app"` on a phone browser):
  call `createLoginRequest({ channel, returnUrl, requester: { ip, userAgent } })`. Store the returned `id`
  server-side, bound to this browser with an HttpOnly, Secure, SameSite=Lax cookie holding a random nonce. Respond with
  `{ id, qrSvg, displayCode, appLink, expiresAt }` only. Never send `link`/`token` anywhere else, and never send the secret.
- `GET /authentic/status`: find the request through the cookie (**not** through an id from the client), call
  `getLoginRequest(id)`. When `approved`, call `verifyApproval(state, { id })`. Only if that succeeds, create the
  Diro session for `subject` (link it to the Diro customer record; first time: match on verified e-mail
  only after an extra check, or ask the customer to link the accounts once while logged in).
  Store `login_method = "authentic"` and `authentic_channel = channel` ("qr" or "app") on the session and in
  the audit log. That is how you know whether they used the AUTHENTIC app via the QR on the web or via the button in the Diro app.
  Rotate the session id on login. Respond `{ status, channel, redirect }`.
- `GET /authentic/return`: page that mounts the widget with `{ resume: true }` (mobile web coming back).
- Rate-limit `/authentic/start` per IP and per session.

### 2. auth.diraco.com: login page
- Add `<script src="/authentic-login.js">` (copy of `sdk/web/authentic-login.js`) and
  `AuthenticLogin.mount('#authentic', { startUrl: '/authentic/start', statusUrl: '/authentic/status', onApproved: r => location.href = r.redirect })`.
- Desktop: the button shows a **QR code** plus the serial code (`K7Q-4M2`) and a 2-minute countdown. Phone browser: it
  opens AUTHENTIC directly. Keep the existing login options. AUTHENTIC is an extra button styled as delivered
  (navy `#112E40`, white text, green accent `#00C985`). Text: "Log in with AUTHENTIC".

### 3. Diro iOS app
- Add the Swift package `sdk/swift/AuthenticLogin` (iOS 16+).
- Your Diro backend gets the same two endpoints for the app (`/authentic/start` with `channel: "app"` and
  `returnUrl: "diro://authentic/return"`, `/authentic/status?id=`), bound to the app's own pre-login session or
  device token. Never trust the id alone.
- On the login screen:
  `AuthenticLoginButton(client: AuthenticLoginClient(startURL: …, statusURL: …)) { outcome in if outcome == .approved { await finishLogin() } }`.
  `finishLogin()` asks your backend for the Diro session, which your backend only issues after `verifyApproval`.
- Register the URL scheme `diro` and handle `diro://authentic/return?...` in `.onOpenURL`. The button re-checks
  the status when the app becomes active, and the query string is only a hint.
- If AUTHENTIC isn't installed, the button shows "Install AUTHENTIC from the App Store to log in."

### 4. Payments (optional, step-up)
For a transfer, create the request with `transaction: { amount, currency, recipient }` and verify with
`verifyApproval(state, { id, transaction })` using **the exact same values** before executing the payment.
The user sees the amount and recipient in AUTHENTIC, and the signature covers them, so a changed amount fails.
Never use a login approval to authorise a payment.

### 5. Acceptance checks
- Desktop: QR login works; your session shows `authentic_channel = "qr"`.
- Diro app button: login works; session shows `authentic_channel = "app"`.
- A payment from an iPhone added less than 24 h ago is refused (`device_too_new`); after that it works.
- Rejecting in AUTHENTIC shows "Login rejected"; waiting more than 2 minutes shows "Code expired" with "Try again".
- A second browser that knows a request id cannot complete the login.
- A changed amount fails `verifyApproval` (`transaction_mismatch`).
- The client secret appears nowhere in the web bundle or the app binary.
