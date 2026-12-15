# AUTHENTIC Dot Code (version 1)

The round dot code that "Log in with AUTHENTIC" pages show instead of a QR code. Only the AUTHENTIC
app reads it. It carries the same login request as the QR code's link:
`https://id.authic.org/{hash}/{id}/{token}/{code}`.

- Reference encoder and reader (JavaScript): `sdk/dotcode/authentic-dotcode.js`, tests in `sdk/dotcode/test`.
- App reader (Swift): `Authenticatie/Approvals/DotCode.swift`, tests in `AuthenticatieTests/DotCodeTests.swift`.
- Camera: `Authenticatie/Views/CodeScannerView.swift` reads QR codes and Dot Codes from the same camera.

The two readers must stay bit-for-bit compatible. Change the format only by raising the version.

## Payload: 53 bytes

| Bytes | Content |
| --- | --- |
| 0 | Version, `1` |
| 1–16 | Login request id (UUID, 16 bytes) |
| 17–48 | Scan token (the 32 bytes behind its base64url text) |
| 49–52 | Code: the six characters as base-31 digits of `ABCDEFGHJKMNPQRSTUVWXYZ23456789`, big-endian |

The link's `hash` isn't carried: the app recomputes it from the other three.

## Geometry

A square grid of cells, centre (0, 0), y downwards.

- **Disc:** cells with x² + y² ≤ 19².
- **Markers:** four bullseyes centred at (±12, ±12). A ring from radius 2.5 to 3.5 around a dot of
  radius 1.5, so any line through a marker's centre reads dark:light:dark:light:dark = 1:1:3:1:1.
- **No data** in cells within 4.6 of a marker centre, or within 3.2 of (0, 0) (the AUTHENTIC mark).
- **Data cells:** every other disc cell, in reading order (row by row from y = −19, left to right):
  888 cells.

Drawing rules (the reader depends on them):

- A dark cell is a dark dot, radius 0.33–0.42 cell: under half a cell, so dots never join into runs
  that look like a marker centre. A light cell is a small pale dot, or nothing.
- Dark ink must read dark and pale ink light against the background (luminance well under and well
  over half). The page uses a white background.
- Nothing else may be drawn inside the disc, except the AUTHENTIC mark within 2.3 cells of the centre.

## Bits

- **Error correction:** 111 bytes in all (⌊888 / 8⌋): the payload plus 58 Reed–Solomon bytes over
  GF(256) (primitive polynomial 0x11d, generator 2, first root α⁰, the same convention as QR codes).
  Up to 29 wrong bytes are corrected.
- **Bit order:** byte by byte, most significant bit first. 111 bytes fill the 888 cells exactly.
- **Spreading:** bit k goes to data cell (k × 551) mod 888, so neighbouring bits land far apart.
  (551 is the first number from ⌊888 × 0.618⌋ up that shares no factor with 888.)
- **Whitening:** bit k is XORed with the top bit of the k-th xorshift32 state
  (`x ^= x << 13; x ^= x >> 17; x ^= x << 5`, 32-bit, seed `0x41555448`).
- A cell is dark when its bit is 1.

## Reading

1. Adaptive threshold: a pixel is dark when it is 15% below the mean of a square window
   (half-width max(8, longest side / 16)).
2. Markers: rows whose runs read 1:1:3:1:1 (each run within 70% of a unit, the centre within 140% of
   three), confirmed down the column and along both diagonals. Hits within 0.3 marker widths merge.
3. For up to the six strongest markers, every set of four in clockwise order, and each of the four
   rotations: map the grid to the image with the perspective transform through the marker centres,
   sample each data cell at its centre and four points 0.15 cell away (dark when 3 of 5 are dark),
   and decode. The first set that passes Reed–Solomon with version 1 wins.
