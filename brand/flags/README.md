# Flags

Country flags for the Secure Browser country picker, drawn as SVG by `brand/tools/make_flags.js`
(no emoji, no third-party icon set). All 30x20 (3:2) with the official colours; simplified for icon
size: Spain without the coat of arms (as its civil flag), Portugal with a simple armillary disc and shield.

- `svg/<CODE>.svg`: the source files
- `Authenticatie/Assets.xcassets/Flags/Flag-<CODE>.imageset`: the same SVG in the app, vector preserved
- `AUTHENTIC-flags-overview.png`: all flags at large and list size

Regenerate: `node brand/tools/make_flags.js`
