# Verified badge

Eight-point badge with a check mark, for "verified" states (accounts, services, identity).

| File | Use |
|---|---|
| `Verified-Green.svg` | Default: green `#57C88A` badge, white check |
| `Verified-White.svg` | On dark or coloured backgrounds |
| `Verified-Black.svg` | One-colour print |

viewBox 0 0 100 100; scales to any size. Only show it after all server checks passed (see NEXT_SESSION.md).

## App icon (glass style)

`Verified-AppIcon.svg` and `Verified-AppIcon@1024.png`: Apple-style icon. Green squircle with a
light top glow and a white glass badge with a soft shadow, highlight and rim. The PNG is the
1024 × 1024 size Xcode asks for; iOS rounds the corners itself.

## The app's icon

Since 18 Dec 2026 the AUTHENTIC app uses this badge as its icon
(`Authenticatie/Assets.xcassets/AppIcon.appiconset`). Sources in `app-icon/`:

| File | iOS appearance |
|---|---|
| `AppIcon.svg` | Default: full-bleed green, no transparency (App Store requirement) |
| `AppIcon-Dark.svg` | Dark mode: green glass badge on a transparent background; iOS adds the dark backdrop |
| `AppIcon-Tinted.svg` | Tinted: grayscale on black; iOS applies the user's tint |

Export each at 1024 × 1024 PNG. iOS rounds the corners, so the files are square.
