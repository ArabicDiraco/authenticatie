# Dot Code sign-in: explainer video

`dot-code-sign-in.mp4` (1920×1080, 27 s, no sound): "Sign in to DIRACO" with the AUTHENTIC Dot Code, scanned,
checked against id.authic.org, compared, approved with Face ID, signed in.

- `index.html` draws every frame; open it in a browser to watch it play. The code in it is a real Dot Code
  (`code.js`, made with `sdk/dotcode/authentic-dotcode.js` for a demo request with code K7Q-4M2).
- `record.mjs` records it: `NODE_PATH=$(npm root -g) node record.mjs` (Playwright + ffmpeg).
- The face is an original illustration, not a real person. Demo data only (IP 203.0.113.9 is a documentation address).
