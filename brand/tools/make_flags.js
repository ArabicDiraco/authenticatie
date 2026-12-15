// Draws the country flags used in the app (Secure Browser country picker) as SVG, all 30x20 (3:2),
// from the official colours and proportions. Simplified for icon size: Spain and Portugal without
// the full coat of arms (Spain's civil flag has none; Portugal keeps a simple armillary disc).
// Writes brand/flags/svg/<CODE>.svg and Authenticatie/Assets.xcassets/Flags/Flag-<CODE>.imageset.
// Usage: node brand/tools/make_flags.js
const fs = require('fs');
const path = require('path');
const repo = path.resolve(__dirname, '../..');

const W = 30, H = 20;
const rect = (x, y, w, h, fill) => `<rect x="${x}" y="${y}" width="${w}" height="${h}" fill="${fill}"/>`;
const hStripes = (...colors) => colors.map((c, i) => rect(0, (H / colors.length) * i, W, H / colors.length, c)).join('');
const vStripes = (...colors) => colors.map((c, i) => rect((W / colors.length) * i, 0, W / colors.length, H, c)).join('');
// Nordic cross: vertical bar a bit left of centre.
const nordic = (bg, cross, inner) => rect(0, 0, W, H, bg) + rect(8.5, 0, 4, H, cross) + rect(0, 8, W, 4, cross)
  + (inner ? rect(9.5, 0, 2, H, inner) + rect(0, 9, W, 2, inner) : '');
const star = (cx, cy, r, fill) => {
  const pts = [];
  for (let i = 0; i < 10; i++) {
    const a = -Math.PI / 2 + i * Math.PI / 5, rr = i % 2 ? r * 0.382 : r;
    pts.push(`${(cx + rr * Math.cos(a)).toFixed(3)},${(cy + rr * Math.sin(a)).toFixed(3)}`);
  }
  return `<polygon points="${pts.join(' ')}" fill="${fill}"/>`;
};

const flags = {
  NL: hStripes('#AE1C28', '#FFFFFF', '#21468B'),
  BE: vStripes('#000000', '#FDDA24', '#EF3340'),
  DE: hStripes('#000000', '#DD0000', '#FFCE00'),
  FR: vStripes('#002654', '#FFFFFF', '#ED2939'),
  LU: hStripes('#EA141D', '#FFFFFF', '#51ADDA'),
  AT: hStripes('#C8102E', '#FFFFFF', '#C8102E'),
  ES: rect(0, 0, W, H, '#AA151B') + rect(0, 5, W, 10, '#F1BF00'),
  IT: vStripes('#009246', '#FFFFFF', '#CE2B37'),
  PT: rect(0, 0, 12, H, '#046A38') + rect(12, 0, 18, H, '#DA291C')
    + `<circle cx="12" cy="10" r="4" fill="none" stroke="#FFE900" stroke-width=".9"/>`
    + `<path d="M10 7.6h4v2.9a2 2 0 0 1-4 0z" fill="#DA291C"/>`
    + `<path d="M10.8 8.4h2.4v2a1.2 1.2 0 0 1-2.4 0z" fill="#FFFFFF"/>`
    + `<circle cx="12" cy="9.7" r=".45" fill="#002F6C"/>`,
  IE: vStripes('#169B62', '#FFFFFF', '#FF883E'),
  DK: nordic('#C8102E', '#FFFFFF'),
  SE: nordic('#006AA7', '#FECC02'),
  FI: nordic('#FFFFFF', '#002F6C'),
  EE: hStripes('#0072CE', '#000000', '#FFFFFF'),
  PL: hStripes('#FFFFFF', '#DC143C'),
  CZ: hStripes('#FFFFFF', '#D7141A') + `<polygon points="0,0 15,10 0,20" fill="#11457E"/>`,
  GR: Array.from({ length: 9 }, (_, i) => rect(0, (H / 9) * i, W, H / 9, i % 2 ? '#FFFFFF' : '#0D5EAF')).join('')
    + rect(0, 0, (H / 9) * 5, (H / 9) * 5, '#0D5EAF')
    + rect((H / 9) * 2, 0, H / 9, (H / 9) * 5, '#FFFFFF') + rect(0, (H / 9) * 2, (H / 9) * 5, H / 9, '#FFFFFF'),
  EU: rect(0, 0, W, H, '#003399')
    + Array.from({ length: 12 }, (_, i) => {
      const a = (i * Math.PI) / 6;
      return star(15 + (H / 3) * Math.sin(a), 10 - (H / 3) * Math.cos(a), H / 18, '#FFCC00');
    }).join(''),
};

const svgDir = path.join(repo, 'brand/flags/svg');
const assetDir = path.join(repo, 'Authenticatie/Assets.xcassets/Flags');
fs.mkdirSync(svgDir, { recursive: true });
fs.mkdirSync(assetDir, { recursive: true });
fs.writeFileSync(path.join(assetDir, 'Contents.json'), JSON.stringify({ info: { author: 'xcode', version: 1 } }, null, 2) + '\n');
for (const [code, body] of Object.entries(flags)) {
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}">${body}</svg>\n`;
  fs.writeFileSync(path.join(svgDir, `${code}.svg`), svg);
  const set = path.join(assetDir, `Flag-${code}.imageset`);
  fs.mkdirSync(set, { recursive: true });
  fs.writeFileSync(path.join(set, `Flag-${code}.svg`), svg);
  fs.writeFileSync(path.join(set, 'Contents.json'), JSON.stringify({
    images: [{ filename: `Flag-${code}.svg`, idiom: 'universal' }],
    info: { author: 'xcode', version: 1 },
    properties: { 'preserves-vector-representation': true },
  }, null, 2) + '\n');
}
console.log(`${Object.keys(flags).length} flags`);
