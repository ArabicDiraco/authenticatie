# Sign in to DIRACO with AUTHENTIC: explainer video

`dot-code-sign-in.mp4`: 1920×1080, 30 fps, 33 s, no sound.

## What is real

- **The website** is the real DIRACO sign-in page (`ArabicDiraco.auth`, branch `claude/wizardly-meitner-8n8gwt`),
  run locally with `AUTHENTIC_DOT_CODE=true` against the AUTHENTIC Development API (this repository's `server/`,
  PR #2 for the `diraco-auth` client). Frames of the page are filmed with Playwright.
- **The sign-in actually happened:** `record-site.mjs` read the Dot Code from the page's canvas with the reference
  reader (`sdk/dotcode`), claimed the request (code CCW-ZBD) and approved it with a P-256 device key, as the app does.
  The page then showed "Opened on your phone. Waiting for approval…" and went to the profile page by itself.
- **The request data on the phone** (service DIRACO, code CCW-ZBD, Chrome on macOS, IP 127.0.0.1, no location
  sent by DIRACO, countdown) is the server's real answer to that claim, saved in `recording.js`.

## What is drawn

- The iPhone screens are drawn from the app's design tokens (`Authenticatie/DesignSystem`) and follow
  `ScannerSheet` and `ApprovalRequestView`. They are not captures of the running app (that needs a Mac with Xcode).
- The woman at the Face ID step is an original illustration, not a real person. The account is a demo
  (`sara.demo@example.com`).
- Logos: `assets/` (Arabic Diraco from ArabicDiraco.auth, AUTHENTIC from `brand/logo-pack`).

## Make it again

1. Start the AUTHENTIC API (Development, PostgreSQL), DIRACO's backend (`AUTHENTIC_CLIENT_ID=diraco-auth`,
   the dev secret from PR #2, `AUTHENTIC_DOT_CODE=true`) and its frontend on :4200.
2. `AUTHENTIC_LOG=<api log> NODE_PATH=$(npm root -g) node record-site.mjs`: films `site-frames/` (not committed).
   Copy its `timeline.json` details into `recording.js` (frames, events, details, canvasRect, viewport).
3. `NODE_PATH=$(npm root -g) node record.mjs --frames=site-frames`: writes the MP4. Open `index.html?frames=site-frames`
   in a browser to watch it live.
