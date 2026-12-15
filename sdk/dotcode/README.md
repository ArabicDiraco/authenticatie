# AUTHENTIC Dot Code

<img src="../../docs/images/dot-code.png" width="240" alt="The AUTHENTIC Dot Code">

Encoder and reference reader for the round dot code that replaces the QR code on "Log in with
AUTHENTIC" pages. The format is in [docs/DOT-CODE.md](../../docs/DOT-CODE.md).

```js
import { parseLoginLink, encode } from './authentic-dotcode.js';

// On your server, from the login request the AUTHENTIC API created:
const dotCode = encode(parseLoginLink(created.link));
// dotCode.cells: [{ x, y, dark }] (dots on 16 rings, x/y not whole numbers), dotCode.markers: [[x, y]] — draw them on a light background,
// following the drawing rules in the spec.
```

`npm test` checks the payload, the error correction, and reading codes back from camera-like images
(rotated, tilted, blurred, noisy, unevenly lit). It also writes those images to `test/out/` for the
Swift reader.
