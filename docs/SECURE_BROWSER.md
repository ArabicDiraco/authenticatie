# Secure Browser (government sign-in only)

A private, sandboxed browser inside AUTHENTIC for signing in to government services.
Opened from Home → "Secure Browser". Code: `Authenticatie/Browser/`, `Views/Browser/SecureBrowserView.swift`.

## What it allows

Only `https://` pages on these domains and their subdomains, on the default port, without user info
(`GovBrowserPolicy.allowedDomains`):

digid.nl · overheid.nl · belastingdienst.nl · uwv.nl · duo.nl · svb.nl · rijksoverheid.nl · eherkenning.nl · europa.eu

There is no search engine. Typing a name filters the tiles. Typing an address opens it only if it is on the list.
Adding a domain widens what the browser can reach, so it needs a security review.

## Protections

| Protection | How |
|---|---|
| Only government sites | Navigation check on every page and frame (`isAllowed`), and WebKit content rules that block every sub-resource not on the list (scripts, images, fetch/XHR, trackers, ads) |
| Fully private | New non-persistent `WKWebsiteDataStore` for every session: no history, cookies, cache or storage kept; wiped again on close |
| No add-ons | iOS WebKit has no plug-ins; no extensions, no injected scripts, no pop-up windows (`target=_blank` opens in place if allowed), downloads blocked, camera/microphone denied, no AirPlay, picture-in-picture, fullscreen, link previews or data detectors; Web Inspector off |
| Third-party cookies | Blocked by content rule |
| Fraud warnings | WebKit Safe Browsing on |
| Screen recording | Page covered while the screen is captured |
| Fails closed | If the content rules don't compile, no site opens |

## Limits (honest)

- **File pickers** (`<input type=file>`) can't be switched off in WKWebView; uploads only go to allowed sites.
- Some government pages may load parts from other domains (e.g. a CDN). Those are blocked, so a page can
  look broken. Test every site on a real iPhone; if a domain is needed, add it after review.
- This is not a replacement for the DigiD app. It doesn't make verification itself faster; it gives one
  safe place to sign in without other tabs, extensions or trackers.
- Not compiled and not tested on a device. `GovBrowserPolicyTests` cover the allow-list and the rule regexes;
  the regexes were also checked here with a JavaScript regex engine.
- No Web3 / crypto wallet functions.
