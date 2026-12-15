# AUTHENTIC logo pack

Text logo (wordmark) set in Inter Display Bold, converted to outlines (Inter: SIL Open Font
License 1.1, see `brand/tools/Inter-LICENSE.txt`). Regenerate everything with:

```
python3 brand/tools/make_wordmark.py <Inter-Display-Bold.ttf> brand/wordmark   # outlines (only if the font changes)
node brand/tools/make_pack.js "$PWD"                                             # this pack + the Xcode app icon
```

| File | Colour | Use on |
|---|---|---|
| `AUTHENTIC-wordmark-white` | `#FFFFFF` | navy, indigo, photos, dark mode |
| `AUTHENTIC-wordmark-black` | `#0B0D10` | white and light grey |
| `AUTHENTIC-wordmark-blue` | `#271F70` (deep indigo) | white, light backgrounds |
| `AUTHENTIC-wordmark-navy` | `#112E40` | white, light backgrounds |
| `…-green-i` | same, with the "I" in AUTHENTIC green `#00C985` | marketing, splash |

- `svg/`: vector masters. `png/`: transparent PNGs at 512, 1024 and 2048 px wide.
- `AppIcon*.png`: the iOS app icon (light, dark, tinted), 1024 × 1024 without alpha, as installed
  in `Authenticatie/Assets.xcassets/AppIcon.appiconset`.
- `AUTHENTIC-logo-pack-overview.png`: everything at a glance.

Keep clear space around the wordmark of at least the height of the letter "A". Don't stretch,
outline, recolour outside this table, or add effects.

**Not included:** the official AUTHENTIC double-checkmark symbol. It hasn't been supplied, and it
must not be redrawn. The app icon's tick badge is a plain placeholder mark. Replace it once the
official symbol is available.
