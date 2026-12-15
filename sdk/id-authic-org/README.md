# id.authic.org (fallback page)

This page opens when someone scans an AUTHENTIC login QR code with the normal iPhone camera instead of the AUTHENTIC app, or
taps a login link. It checks the link's integrity hash and shows the code. Then it hands the link to the
app (`authentic://login/{hash}/{id}/{token}/{code}`). It makes no network requests.

Static hosting: serve `index.html` for every path (`_redirects` and `_headers` are in Netlify format).
Not deployed: hosting needs the owner's account and DNS for id.authic.org.

Later: with a paid Apple Developer team, add Associated Domains (`applinks:id.authic.org`) and an
`apple-app-site-association` file here. iOS then opens the app directly, without this page.
