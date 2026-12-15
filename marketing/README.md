# Marketing screenshots

`screenshots/01…06.png` are 1320 × 2868, the iPhone 6.9" App Store size. They are also usable on the landing
page. Rebuild them with `node docs/preview/build-preview.js "$PWD" "$PWD/marketing/screenshots" --marketing`.

These are **mockups** drawn from the app's design tokens, with sample data (example e-mail, IPs,
codes). They are not captures of the running app. Before you submit to the App Store, replace them with real
simulator/device screenshots of the same screens. Apple requires screenshots to show the actual app.

Service logos (GitHub, Google, Slack, Figma) come from logo.dev at build time (`docs/preview/fetch-logos.js`,
not committed). They are third-party trademarks. Apple may reject screenshots that show other brands'
logos without permission (App Review guideline 5.2.1), so consider the letter-tile version (build without
`.logo-cache.json`) for the App Store, and the logo version for the website.
