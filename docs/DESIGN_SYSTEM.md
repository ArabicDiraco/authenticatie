# AUTHENTIC design system

The house style in code. All tokens live in `Authenticatie/DesignSystem/DesignSystem.swift` and the shared components in `Authenticatie/DesignSystem/Components.swift`. New screens use these instead of raw colours, fonts or numbers.

## Logo

### Wordmark (text logo)

**AUTHENTIC** in Inter Display ExtraBold, letter-spacing +6 %, converted to outlines, with the **I** in Electric Green.

| File | Use |
|---|---|
| `brand/wordmark/Wordmark-Indigo.svg` / `.png` | On white and light backgrounds |
| `brand/wordmark/Wordmark-White.svg` / `.png` | On Deep Indigo and dark backgrounds |
| `brand/tools/make_wordmark.py` | Regenerates both SVGs from the Inter font (`python3 make_wordmark.py InterDisplay-ExtraBold.ttf out/`) |

In the app, use the `Wordmark` view: `.adaptive` (indigo in light mode, white in dark mode) on content screens, `.onBrand` (white) on Deep Indigo screens. It is a vector asset, so it stays sharp at every size.

Rules: don't retype the wordmark in a font, stretch it, recolour the letters or move the green accent. Keep clear space of at least the cap height on every side, and don't use it smaller than 12 pt high (about 100 pt wide). Inter is licensed under the SIL Open Font License 1.1 (`brand/tools/Inter-LICENSE.txt`), which permits this use.

### Symbol

The official double-checkmark symbol is **never redrawn in code**.

- Add the official file as an image set named **`BrandLogo`** in `Authenticatie/Assets.xcassets` (PDF or SVG with "Preserve Vector Data" on).
- `BrandLogo` (the view) then shows the symbol above the wordmark. Until the file is added, only the wordmark is shown.
- The app icon (`AppIcon.appiconset/AppIcon.png`) is still a placeholder and should be replaced with the official symbol on Deep Indigo.

## Colour

| Token | Light | Dark | Use |
|---|---|---|---|
| `Brand.deepIndigo` | #271F70 | #271F70 | Brand surfaces: splash, lock, verified, approval screens |
| `Brand.electricGreen` / `Brand.success` | #00F28A | #00F28A | Primary buttons, verified and secure states, countdown ring |
| `Brand.onSuccess` | #17134D | #17134D | Text on green. White on green fails contrast, so it is never used |
| `Brand.background` | #F6F7FC | #0C0A2B | Screen background |
| `Brand.surface` | #FFFFFF | #17134D | Cards, input fields |
| `Brand.surfaceMuted` | #F6F7FC | #221C5E | Empty code boxes, round icon buttons |
| `Brand.separator` | #E5E5F0 | #2E2774 | Borders, ring track |
| `Brand.textPrimary` | #17134D | #FFFFFF | Main text |
| `Brand.textSecondary` | #8585A0 | #A3A3C2 | Supporting text |
| `Brand.interactive` | #271F70 | #00F28A | Links, focus rings, filled code boxes, app tint |
| `Brand.danger` | #D92D4A | #FF5C72 | **Only** real security warnings and destructive actions |

Electric Green never carries small text on a white background (the contrast is too low), which is why links and focus rings use `interactive` (indigo in light mode, green in dark mode).

## Typography

SF Pro (the system font; iOS switches between Display and Text by size).

| Token | Size / weight | Use |
|---|---|---|
| `Typo.display` | 34 bold | Hero titles |
| `Typo.title` | 28 bold | Screen titles |
| `Typo.title2` | 22 semibold | Card titles, section heroes |
| `Typo.headline` | 17 semibold | Buttons, emphasised text |
| `Typo.body` | 17 regular | Body, inputs |
| `Typo.callout` | 15 regular | Explanations |
| `Typo.footnote` | 13 regular | Labels, secondary lines |
| `Typo.caption` | 12 medium | Status pills |
| `Typo.code` / `codeLarge` / `codeDigit` | 36 / 44 / 26, monospaced digits | One-time codes |

## Spacing, radii, sizes

- **Spacing:** `xxs 4 · xs 8 · s 12 · m 16 · l 20 · xl 24 · xxl 32 · xxxl 48`; full-screen flows use `Spacing.screen` (24) as their side margin.
- **Radius:** `checkbox 6 · small 10 · field 14 · card 24 · sheet 32` (continuous corners).
- **Size:** `buttonHeight 54 · fieldHeight 56 · codeBoxHeight 60 · iconButton 48 · serviceIcon 44`.

## Elevation

- `ShadowToken.card`: indigo at 6 %, radius 16, y 6. Use it via `.cardStyle()`, which also adds the surface fill and a hairline border.
- `ShadowToken.raised`: indigo at 18 %, radius 20, y 10. For floating elements such as toasts.

## Motion

| Token | Use |
|---|---|
| `Motion.quick` (0.15 s ease-out) | Focus and press states |
| `Motion.standard` (0.25 s) | Enabling, small state changes |
| `Motion.screen` (0.35 s) | Screen and root transitions |
| `Motion.pop` (spring) | Digits appearing, toasts |
| `Motion.entrance` (spring) | Hero elements such as the logo and verified badge |

Haptics: a light impact on button press, selection feedback on checkboxes and code digits, success on verification.

## Components

| Component | Use |
|---|---|
| `PillButton` | Full-width action: `.primary` (green), `.secondary` (outlined), `.destructive` (red, for Deny / Delete) |
| `LinkButton` | Text action in the interactive colour |
| `BrandTextField` | Labelled input with focus and error states |
| `CheckboxRow` | Checkbox with label |
| `OneTimeCodeField` | Code boxes with autofill from Mail and Messages |
| `VerifiedBadge` | Green success disc |
| `StatusPill` | Small status label: `.secure` (green), `.neutral`, `.warning` (red) |
| `Wordmark` | AUTHENTIC text logo |
| `BrandLogo` | Official symbol (when supplied) above the wordmark |
| `.cardStyle()` | Standard content card |

## Screen rules

- **Splash, lock, verified, approval:** Deep Indigo background, white text, green primary action.
- **Sign-in and content screens:** `Brand.background` with white surfaces and green primary actions.
- **Status:** green means verified and secure, indigo is navigation and brand, neutral means inactive, red only for genuine warnings.
- Avoid extra gradients, random accent colours and heavy glass effects.

## Diro style (December 2026)

AUTHENTIC now follows the look of the Diro banking app (Arabic Diraco), sampled from its screens:

| Token | Light | Use |
|---|---|---|
| `Brand.navy` / `primary` | `#0E2A3F` | Primary capsule buttons, icons |
| `Brand.diroBlue` / `interactive` | `#2B57A0` | Active tab, links, "See all", progress |
| `Brand.card` | `#F4F5F7` | Borderless content cards on a white page |
| `Brand.highlight` / `highlightText` | `#EAF0F9` / `#2B57A0` | The one card that matters most (identity status on Home) |
| `Brand.tonal` / `onTonal` | `#CAE3FD` / `#0E2A3F` | Secondary capsule buttons (`PillButton(.secondary)`) |
| `Brand.heroGradient` | `#2D69B4 → #5F92CC → #B4D3EF` | Home header |

- Buttons are capsules, 52 pt high. Outline buttons are white with a `#D5DADD` border.
- Pages are white; cards are light grey with no border or shadow.
- Pushed screens use a large left-aligned title with a back link (iOS 26: subtitle under the title; iOS 17–18 keep the compact title).
- Home: blue gradient header with greeting, the security score in the place of Diro's balance, "Scan QR" (navy) and "Add account" (light blue) capsules, then a white rounded sheet with round quick actions.
- The AUTHENTIC wordmark, green verified seal and app icon are unchanged. Diro's own logo is not used inside AUTHENTIC.
