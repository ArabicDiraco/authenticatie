# What the computer sees: the Dot Code reader, step by step

`dotcode-vision.mp4`: 1920×1080, 30 fps, 46 s, no sound.

The three photos are the reader's test vectors (`AuthenticatieTests/DotCodeVectors`: glare, upside down and
tilted, smudge), made with DIRACO's encoder. `analyze.mjs` runs the reader's own functions from
`sdk/dotcode/authentic-dotcode.js` on them and saves every intermediate result in `data/`: the threshold image,
the bullseyes, the 352 dark regions, the anchors, the perspective grid, the 943 sampled cells, which cells and
bytes were wrong, the Reed–Solomon correction and the decoded request. Nothing in the overlays is made up:
glare 9 cells / 9 bytes corrected, smudge 6 / 6, upside down 0. Times are the reference reader in Node.

    node analyze.mjs                                # data/
    NODE_PATH=$(npm root -g) node record.mjs        # dotcode-vision.mp4
