# Secure Browser (government sign-in only)

A private, sandboxed browser inside AUTHENTIC for signing in to government services.
Opened from Home → "Secure Browser". Code: `Authenticatie/Browser/`, `Views/Browser/SecureBrowserView.swift`.

## What it allows

Only `https://` pages on these domains and their subdomains, on the default port, without user info
(`GovBrowserPolicy.allowedDomains`):

| Country | Sites (allowed domain) |
|---|---|
| 🇳🇱 Netherlands | DigiD (digid.nl), MijnOverheid (overheid.nl), Belastingdienst, UWV, DUO, SVB, Rijksoverheid, eHerkenning |
| 🇧🇪 Belgium | My Belgium / CSAM (belgium.be) |
| 🇩🇪 Germany | BundID (id.bund.de only), ELSTER (elster.de) |
| 🇫🇷 France | FranceConnect (franceconnect.gouv.fr), impots.gouv.fr |
| 🇱🇺 Luxembourg | MyGuichet.lu (public.lu) |
| 🇦🇹 Austria | oesterreich.gv.at (ID Austria) |
| 🇪🇸 Spain | Cl@ve (clave.gob.es) |
| 🇮🇹 Italy | Agenzia Entrate (agenziaentrate.gov.it), INPS (inps.it) |
| 🇵🇹 Portugal | Autenticação.gov, ePortugal |
| 🇮🇪 Ireland | MyGovID (mygovid.ie) |
| 🇩🇰 Denmark | MitID (mitid.dk), borger.dk |
| 🇸🇪 Sweden | Skatteverket |
| 🇫🇮 Finland | Suomi.fi |
| 🇪🇪 Estonia | eesti.ee |
| 🇵🇱 Poland | gov.pl (incl. login.gov.pl) |
| 🇨🇿 Czechia | Identita občana (identitaobcana.cz), Portál občana (gov.cz) |
| 🇬🇷 Greece | gov.gr |
| 🇪🇺 EU | EU Login (europa.eu) |

The start page shows a country picker (the iPhone's region first, otherwise the Netherlands) and each site as a row with its logo (logo.dev, same as the rest of the app), name, short address and a "Log in" button. The address bar shows the site's logo, name and country while a page is open.

**Sign-in apps:** when a government page hands sign-in to an app through an app link (a custom scheme, e.g. an ID app), the browser asks "Open the sign-in app?" first. Only links from an allowed page count; `http(s)`, `javascript:`, `file:`, `data:`, `tel:`, `mailto:` never do. If the app isn't installed, a message says so.

There is no search engine. Typing a name (or a country) filters the list. Typing an address opens it only if it is on the list.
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
- **Identity providers outside the list stay blocked.** Some countries send you to a separate provider: itsme (Belgium), BankID (Sweden), SPID providers (Italy), FranceConnect's providers (France), banks in Finland and Austria, TARA (Estonia). Those sites aren't government domains, so the page stops there until each one is reviewed and added. Use the country's own ID app (app links are allowed, see above) or the government's own login method.
- The EU domains come from public knowledge; this build environment can't reach them. **Every site must be opened and signed in to on a real iPhone before release.**
- `GovBrowserPolicyTests` (9 tests: allow-list, lookalikes, countries, address-bar lookup, app links, rule regexes) were compiled and **run with Swift 6.0 on Linux** (Docker image `swift:6.0-noble`) and pass. The SwiftUI view and the WebKit model are not compiled yet (they need Xcode) and are not tested on a device.
- No Web3 / crypto wallet functions.
