# AUTHENTIC Dot Code (version 3)

<p align="center"><img src="images/dot-code.gif" width="320" alt="The AUTHENTIC Dot Code: rings of blue pixels, two bullseyes, two squares and the AUTHENTIC mark"></p>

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
| 0 | Version, `3` |
| 1–16 | Login request id (UUID, 16 bytes) |
| 17–48 | Scan token (the 32 bytes behind its base64url text) |
| 49–52 | Code: the six characters as base-31 digits of `ABCDEFGHJKMNPQRSTUVWXYZ23456789`, big-endian |

The link's `hash` isn't carried: the app recomputes it from the other three.

## Geometry

Concentric rings of dots, centre (0, 0), y downwards, in units of about one dot pitch.
(Versions 1 and 2 were never released: 1 used a square grid, 2 four bullseyes.)

- **Rings:** 16 rings; ring i (0–15) has radius r = 4.2 + 0.98 · i (4.2 to 18.9) and
  n = round(2π · r) dots, at angles a = −π/2 + t + 2π · j / n (j = 0…n−1, clockwise from the top
  on screen), where t = π / n on odd rings and 0 on even rings. Compute r, n and a with exactly these
  double-precision operations, in this order.
- **Corners:** the four points (±12, ±12).
  - **Bullseyes** top left (−12, −12) and bottom right (12, 12): a ring from radius 2.5 to 3.5
    around a dot of radius 1.5, so any line through the centre reads dark:light:dark:light:dark =
    1:1:3:1:1.
  - **Anchors** top right (12, −12) and bottom left (−12, 12): solid dark squares of side 2.2.
- **No data** in ring dots within 4.6 of a corner; the middle (inside the first ring) holds the
  AUTHENTIC mark.
- **Data cells:** every other ring dot, ring by ring from the inside, in angle order: 943 cells.
  (No dot lies within 0.02 of the 4.6 limit, so rounding can't change the set.)

Drawing rules (the reader depends on them):

- A dark cell is a dark square ("pixel"), half-side 0.26–0.32, axis-aligned, or a dot of radius
  0.32–0.40: either way it never touches a neighbour, so dots never join into runs
  that look like a marker centre. A light cell is a small pale dot, or nothing.
- Dark ink must read dark and pale ink light against the background (luminance well under and well
  over half). The page uses a white background.
- Nothing else may be drawn inside the disc, except the AUTHENTIC mark within 3.3 of the centre.
- Animation may change dot sizes and the pale dots freely, as long as every frame keeps these rules.

## Bits

- **Error correction:** 117 bytes in all (⌊943 / 8⌋): the payload plus 64 Reed–Solomon bytes over
  GF(256) (primitive polynomial 0x11d, generator 2, first root α⁰, the same convention as QR codes).
  Up to 32 wrong bytes are corrected.
- **Bit order:** byte by byte, most significant bit first. 117 bytes fill the first 936 bit positions; the last 7 carry 0 (whitened).
- **Spreading:** bit k goes to data cell (k × 582) mod 943, so neighbouring bits land far apart.
  (582 is the first number from ⌊943 × 0.618⌋ up that shares no factor with 943.)
- **Whitening:** bit k is XORed with the top bit of the k-th xorshift32 state
  (`x ^= x << 13; x ^= x >> 17; x ^= x << 5`, 32-bit, seed `0x41555448`).
- A cell is dark when its bit is 1.

## Reading

1. Adaptive threshold: a pixel is dark when it is 15% below the mean of a square window
   (half-width max(8, longest side / 16)).
2. Bullseyes: rows whose runs read 1:1:3:1:1 (each run within 70% of a unit, the centre within 140%
   of three), confirmed down the column and along both diagonals. Hits within 0.3 marker widths merge.
3. Blobs: every 4-connected dark region of at least 12 pixels whose bounding box is no more than
   2.5 times as long as wide and at least 40% filled; its centre is the mean of its pixels.
4. For every pair of the six strongest bullseyes, each taken as top left in turn: the similarity
   through the two gives a unit u (pixels per code unit) and where the anchors should be. Anchor
   candidates are blobs with area between 0.2 and 3 times (2.2 u)², more than 4 u from both
   bullseyes and 6 u from their midpoint; top right ones on the side of the bullseye line where
   (br − tl) × (b − tl) < 0 (y down), bottom left ones on the other; up to four each, nearest to the
   prediction first.
5. For each pair of candidates: map the code plane to the image with the perspective transform
   through the four corners, sample each data cell at its centre and four points 0.15 away (dark when
   3 of 5 are dark), and decode. The first that passes Reed–Solomon with version 3 wins.

## Test vectors

`sdk/dotcode/tools/swift-vectors.mjs` makes codes with the encoder (byte-identical to DIRACO's
`packages/authentic-login-server/authentic-dotcode.js`) and writes them to `AuthenticatieTests/DotCodeVectors`:
12 codes as cell bits, each also with 31 flipped cells (inside the Reed–Solomon margin), one beyond the margin
that must not decode, and 6 camera-like pictures (rotated, upside down, tilted, dim, glare, smudge).
`DotCodeVectorTests.swift` reads them with the Swift reader; `sdk/dotcode/test/vectors.test.js` fails when the
encoder changes and the vectors aren't regenerated.
