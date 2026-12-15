// Builds AUTHENTIC stickers and feature icons (SVG + PNG) from the wordmark.
// The official double-checkmark symbol is NOT drawn here (not supplied); stickers use the wordmark only.
//   node brand/tools/make_stickers.js
const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');

const root = path.resolve(__dirname, '..');
const NAVY = '#0E2A3F', BLUE = '#2B57A0', TONAL = '#CAE3FD', GREEN = '#00C985', WHITE = '#FFFFFF';
const FONT = "font-family=\"Inter, -apple-system, 'Helvetica Neue', Arial, sans-serif\"";

// Wordmark paths, recoloured, placed as a nested <svg>.
const wm = fs.readFileSync(path.join(root, 'wordmark/Wordmark-Indigo.svg'), 'utf8');
const wmViewBox = wm.match(/viewBox="([^"]+)"/)[1];
const wmBody = wm.replace(/^[\s\S]*?<svg[^>]*>/, '').replace(/<\/svg>\s*$/, '').replace(/<title>.*?<\/title>/, '');
const [, , vw, vh] = wmViewBox.split(' ').map(Number);
const wordmark = (x, y, width, color) =>
  `<svg x="${x}" y="${y}" width="${width}" height="${(width * vh / vw).toFixed(1)}" viewBox="${wmViewBox}">${wmBody.replace(/fill="#[0-9A-Fa-f]{6}"/g, `fill="${color}"`)}</svg>`;

// Simple line icons (24×24 grid, 2px stroke), drawn for AUTHENTIC.
const glyph = {
  passkey: '<circle cx="9" cy="8" r="4"/><path d="M2 21v-1a6 6 0 0 1 9.5-4.9"/><circle cx="17.5" cy="14.5" r="2.5"/><path d="M17.5 17v5M17.5 20h2"/>',
  shield: '<path d="M12 2.5 4 5.5v6c0 5 3.4 8.6 8 10 4.6-1.4 8-5 8-10v-6Z"/><path d="m8.5 12 2.5 2.5 4.5-5"/>',
  qr: '<path d="M3 8V4a1 1 0 0 1 1-1h4M16 3h4a1 1 0 0 1 1 1v4M21 16v4a1 1 0 0 1-1 1h-4M8 21H4a1 1 0 0 1-1-1v-4"/><rect x="7" y="7" width="4" height="4"/><rect x="13" y="7" width="4" height="4"/><rect x="7" y="13" width="4" height="4"/><path d="M13 13h4v4"/>',
  wallet: '<rect x="3" y="6" width="18" height="14" rx="3"/><path d="M3 10h18M6 6l9-3 2 3"/><circle cx="16.5" cy="15" r="1.2"/>',
  browser: '<rect x="3" y="4" width="18" height="16" rx="3"/><path d="M3 9h18"/><path d="M12 12.5 9.5 13.5v2c0 1.6 1.1 2.7 2.5 3.2 1.4-.5 2.5-1.6 2.5-3.2v-2Z"/>',
  device: '<rect x="6.5" y="2.5" width="11" height="19" rx="2.5"/><path d="M10.5 18.5h3"/>',
  approve: '<rect x="3" y="3" width="18" height="18" rx="5"/><path d="m8 12.5 3 3 5-6"/>',
  lock: '<rect x="5" y="10.5" width="14" height="10.5" rx="2.5"/><path d="M8 10.5V7.5a4 4 0 0 1 8 0v3"/><circle cx="12" cy="15.5" r="1.3"/>',
  code: '<path d="M4 7h16M4 12h10M4 17h7"/><circle cx="18" cy="16" r="3"/><path d="M18 14.7V16l.9.9"/>',
  identity: '<rect x="2.5" y="5" width="19" height="14" rx="3"/><circle cx="8.5" cy="11" r="2.2"/><path d="M5 16a3.6 3.6 0 0 1 7 0M14 10h4.5M14 13.5h3"/>',
};
const icon = (name, color = NAVY) =>
  `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="${color}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><title>${name}</title>${glyph[name]}</svg>`;
const inlineIcon = (name, x, y, size, color) =>
  `<g transform="translate(${x} ${y}) scale(${size / 24})" fill="none" stroke="${color}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">${glyph[name]}</g>`;

// Stickers: die-cut style (white outline + soft shadow), 600 px design size.
const shadow = '<defs><filter id="s" x="-10%" y="-10%" width="120%" height="130%"><feDropShadow dx="0" dy="8" stdDeviation="10" flood-color="#0E2A3F" flood-opacity=".18"/></filter></defs>';
const stickers = {
  'wordmark-pill': `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 640 220" width="640" height="220">${shadow}
    <rect x="20" y="20" width="600" height="170" rx="85" fill="${WHITE}" filter="url(#s)"/>
    <rect x="34" y="34" width="572" height="142" rx="71" fill="${NAVY}"/>${wordmark(110, 86, 420, WHITE)}</svg>`,
  'wordmark-light': `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 640 220" width="640" height="220">${shadow}
    <rect x="20" y="20" width="600" height="170" rx="85" fill="${WHITE}" filter="url(#s)"/>
    <rect x="34" y="34" width="572" height="142" rx="71" fill="${TONAL}"/>${wordmark(110, 86, 420, NAVY)}</svg>`,
  passkey: `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 520 520" width="520" height="520">${shadow}
    <circle cx="260" cy="250" r="230" fill="${WHITE}" filter="url(#s)"/><circle cx="260" cy="250" r="212" fill="${BLUE}"/>
    ${inlineIcon('passkey', 190, 92, 140, WHITE)}
    <text x="260" y="298" text-anchor="middle" ${FONT} font-size="44" font-weight="700" fill="${WHITE}">No passwords.</text>
    <text x="260" y="346" text-anchor="middle" ${FONT} font-size="30" font-weight="500" fill="${TONAL}">Email code + passkey</text>
    ${wordmark(170, 382, 180, WHITE)}</svg>`,
  'sign-in-with': `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 640 260" width="640" height="260">${shadow}
    <rect x="20" y="20" width="600" height="210" rx="48" fill="${WHITE}" filter="url(#s)"/>
    <rect x="34" y="34" width="572" height="182" rx="36" fill="${WHITE}" stroke="#D5DADD" stroke-width="3"/>
    ${inlineIcon('approve', 70, 82, 96, NAVY)}
    <text x="190" y="112" ${FONT} font-size="32" font-weight="500" fill="#5B6572">Sign in with</text>${wordmark(190, 132, 360, NAVY)}</svg>`,
  'secure-browser': `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 520 560" width="520" height="560">${shadow}
    <path d="M260 22 470 100v150c0 140-90 236-210 286C140 486 50 390 50 250V100Z" fill="${WHITE}" filter="url(#s)"/>
    <path d="M260 44 450 114v136c0 126-80 212-190 258C150 462 70 376 70 250V114Z" fill="${NAVY}"/>
    ${inlineIcon('shield', 195, 112, 130, GREEN)}
    <text x="260" y="320" text-anchor="middle" ${FONT} font-size="40" font-weight="700" fill="${WHITE}">Private.</text>
    <text x="260" y="366" text-anchor="middle" ${FONT} font-size="40" font-weight="700" fill="${WHITE}">Sandboxed.</text>
    ${wordmark(175, 404, 170, TONAL)}</svg>`,
  'scan-to-log-in': `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 520 520" width="520" height="520">${shadow}
    <rect x="20" y="20" width="480" height="470" rx="110" fill="${WHITE}" filter="url(#s)"/><rect x="38" y="38" width="444" height="434" rx="94" fill="${TONAL}"/>
    ${inlineIcon('qr', 180, 86, 160, NAVY)}
    <text x="260" y="320" text-anchor="middle" ${FONT} font-size="42" font-weight="700" fill="${NAVY}">Scan to log in</text>
    ${wordmark(160, 360, 200, NAVY)}</svg>`,
};

(async () => {
  const dirs = ['stickers/svg', 'stickers/png', 'icons/svg', 'icons/png'].map(d => path.join(root, d));
  dirs.forEach(d => fs.mkdirSync(d, { recursive: true }));
  for (const [name, svg] of Object.entries(stickers)) fs.writeFileSync(path.join(root, 'stickers/svg', `AUTHENTIC-sticker-${name}.svg`), svg);
  for (const name of Object.keys(glyph)) {
    fs.writeFileSync(path.join(root, 'icons/svg', `${name}.svg`), icon(name));
    fs.writeFileSync(path.join(root, 'icons/svg', `${name}-white.svg`), icon(name, WHITE));
  }

  const browser = await chromium.launch();
  const page = await browser.newPage({ deviceScaleFactor: 2 });
  const render = async (svg, out, w, h) => {
    await page.setViewportSize({ width: w, height: h });
    await page.setContent(`<html><body style="margin:0;background:transparent">${svg}</body></html>`);
    await page.locator('svg').first().screenshot({ path: out, omitBackground: true });
  };
  for (const [name, svg] of Object.entries(stickers)) {
    const [, , w, h] = svg.match(/viewBox="([^"]+)"/)[1].split(' ').map(Number);
    await render(svg, path.join(root, 'stickers/png', `AUTHENTIC-sticker-${name}.png`), w, h);
  }
  for (const name of Object.keys(glyph)) {
    await render(icon(name).replace('width="24" height="24"', 'width="96" height="96"'),
      path.join(root, 'icons/png', `${name}@2x.png`), 96, 96);
  }

  // Overview sheet
  const tiles = Object.entries(stickers).map(([n, s]) => `<figure>${s.replace(/width="\d+" height="\d+"/, 'style="width:100%;height:auto"')}<figcaption>${n}</figcaption></figure>`).join('');
  const icons = Object.keys(glyph).map(n => `<figure class="i"><div>${icon(n).replace('width="24" height="24"', 'width="40" height="40"')}</div><figcaption>${n}</figcaption></figure>`).join('');
  await page.setViewportSize({ width: 1600, height: 1000 });
  await page.setContent(`<html><body style="margin:0;padding:40px;background:#EEF0F3;font-family:Inter,Arial">
    <h1 style="margin:0 0 6px">${wordmark(0, 0, 320, NAVY).replace('<svg', '<svg style="display:block"')}</h1>
    <p style="color:#5B6572;margin:6px 0 24px">Stickers and feature icons · brand/stickers, brand/icons</p>
    <style>.g{display:grid;grid-template-columns:repeat(3,1fr);gap:28px;align-items:center}figure{margin:0;text-align:center;color:#5B6572;font-size:14px}
    .ic{display:grid;grid-template-columns:repeat(10,1fr);gap:16px;margin-top:30px}.i div{background:#fff;border-radius:18px;padding:18px;display:inline-block}</style>
    <div class="g">${tiles}</div><div class="ic">${icons}</div></body></html>`);
  await page.screenshot({ path: path.join(root, 'stickers/AUTHENTIC-stickers-overview.png'), fullPage: true });
  await browser.close();
  console.log(`${Object.keys(stickers).length} stickers, ${Object.keys(glyph).length} icons`);
})();
