// Renders a browser mockup of the AUTHENTIC iOS screens, laid out 1:1 like the three design sheets
// (home/authenticator, security & settings, identity flow), from the app's design tokens and layouts.
// It is a mockup, not a screenshot: the app has not been built in Xcode here.
// Usage: node build-preview.js <repo> <outdir>
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');

const repo = process.argv[2];
const out = process.argv[3];

const wordmark = (c, h) => {
  const svg = fs.readFileSync(path.join(repo, 'brand/wordmark/Wordmark-Indigo.svg'), 'utf8')
    .replace(/fill="#[0-9A-Fa-f]{6}"/g, `fill="${c.primary}"`)
    .replace(/width="[^"]+" height="[^"]+"/, `height="${h}" style="display:block"`);
  return `<div class="row" style="gap:${h * 0.25}px">${svg}${ic.seal(c.success, h * 1.05)}</div>`;
};

const ic = {
  qrscan: c => `<svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="1.9" stroke-linecap="round"><path d="M3 8V5a2 2 0 0 1 2-2h3M16 3h3a2 2 0 0 1 2 2v3M21 16v3a2 2 0 0 1-2 2h-3M8 21H5a2 2 0 0 1-2-2v-3"/><rect x="7.5" y="7.5" width="3.5" height="3.5"/><rect x="13" y="7.5" width="3.5" height="3.5"/><rect x="7.5" y="13" width="3.5" height="3.5"/><path d="M13.5 13.5h3v3"/></svg>`,
  seal: (c, s) => `<svg width="${s}" height="${s}" viewBox="0 0 24 24"><path fill="${c}" d="M12 1.5l2.4 1.8 3-.2.9 2.9 2.5 1.7-.9 2.9.9 2.9-2.5 1.7-.9 2.9-3-.2L12 22.5l-2.4-1.8-3 .2-.9-2.9-2.5-1.7.9-2.9-.9-2.9 2.5-1.7.9-2.9 3 .2z"/><path d="M7.8 12.3l2.8 2.8 5.6-5.8" fill="none" stroke="#fff" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/></svg>`,
  check: (c, s = 14) => `<svg width="${s}" height="${s}" viewBox="0 0 24 24"><path d="M4 12.5 9.5 18 20 6.5" fill="none" stroke="${c}" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"/></svg>`,
  checkCircle: (c, s = 18) => `<svg width="${s}" height="${s}" viewBox="0 0 24 24"><circle cx="12" cy="12" r="11" fill="${c}"/><path d="M7 12.5l3.2 3.2L17 8.8" fill="none" stroke="#fff" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/></svg>`,
  circle: (c, s = 18) => `<svg width="${s}" height="${s}" viewBox="0 0 24 24"><circle cx="12" cy="12" r="10" fill="none" stroke="${c}" stroke-width="1.8"/></svg>`,
  plus: (c, s = 20) => `<svg width="${s}" height="${s}" viewBox="0 0 22 22"><path d="M11 3v16M3 11h16" stroke="${c}" stroke-width="2.2" stroke-linecap="round"/></svg>`,
  copy: c => `<svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="1.9" stroke-linejoin="round"><rect x="8" y="8" width="12" height="13" rx="2.5"/><path d="M16 8V5.5A2.5 2.5 0 0 0 13.5 3h-7A2.5 2.5 0 0 0 4 5.5v9A2.5 2.5 0 0 0 6.5 17H8"/></svg>`,
  search: c => `<svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="2.2" stroke-linecap="round"><circle cx="10.5" cy="10.5" r="6.5"/><path d="m16 16 5 5"/></svg>`,
  chevron: c => `<svg width="8" height="13" viewBox="0 0 8 13"><path d="m1.5 1.5 5 5-5 5" fill="none" stroke="${c}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/></svg>`,
  back: c => `<svg width="11" height="18" viewBox="0 0 12 20"><path d="M10 2 2 10l8 8" fill="none" stroke="${c}" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/></svg>`,
  // Tab bar and row symbols (simplified SF Symbols)
  house: c => `<svg width="25" height="25" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="1.8" stroke-linejoin="round"><path d="M3.5 10.5 12 3.5l8.5 7V20a1 1 0 0 1-1 1H15v-6H9v6H4.5a1 1 0 0 1-1-1z"/></svg>`,
  shield: c => `<svg width="25" height="25" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="1.8" stroke-linejoin="round"><path d="M12 2.5 4 5.5v6c0 5 3.4 8.6 8 10 4.6-1.4 8-5 8-10v-6z"/><rect x="9" y="10.5" width="6" height="5" rx="1"/><path d="M10.3 10.5V9a1.7 1.7 0 0 1 3.4 0v1.5"/></svg>`,
  approve: c => `<svg width="25" height="25" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="9.5"/><path d="m7.8 12.3 2.8 2.8 5.6-5.8"/></svg>`,
  phone: (c, s = 25) => `<svg width="${s}" height="${s}" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="1.8"><rect x="6" y="2" width="12" height="20" rx="3"/><path d="M10.5 18.5h3" stroke-linecap="round"/></svg>`,
  person: c => `<svg width="25" height="25" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="1.8"><circle cx="12" cy="12" r="9.5"/><circle cx="12" cy="10" r="3.2"/><path d="M6.3 18.4c1.3-2 3.3-3 5.7-3s4.4 1 5.7 3"/></svg>`,
  key: c => `<svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="2" stroke-linecap="round"><circle cx="8" cy="12" r="4"/><path d="M12 12h9M18 12v3M21 12v2"/></svg>`,
  logout: c => `<svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M14 4H6a1 1 0 0 0-1 1v14a1 1 0 0 0 1 1h8M10 12h10M17 9l3 3-3 3"/></svg>`,
  warn: c => `<svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3 4 6v5.5c0 4.6 3.1 8 8 9.5 4.9-1.5 8-4.9 8-9.5V6z"/><path d="M12 8v4.5M12 16h.01"/></svg>`,
  mail: c => `<svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="2" stroke-linejoin="round"><rect x="3" y="5" width="18" height="14" rx="2"/><path d="m3.5 6 8.5 7 8.5-7"/></svg>`,
  idcard: c => `<svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="2"><rect x="2.5" y="5" width="19" height="14" rx="2"/><circle cx="8.5" cy="11" r="2"/><path d="M5.5 16c.6-1.3 1.6-2 3-2s2.4.7 3 2M14 10h5M14 13.5h4" stroke-linecap="round"/></svg>`,
  faceid: c => `<svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="2" stroke-linecap="round"><path d="M3 8V5a2 2 0 0 1 2-2h3M16 3h3a2 2 0 0 1 2 2v3M21 16v3a2 2 0 0 1-2 2h-3M8 21H5a2 2 0 0 1-2-2v-3M9 9v1.5M15 9v1.5M12 9v4.5h-1M9 16.5s1 1 3 1 3-1 3-1"/></svg>`,
  list: c => `<svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="2" stroke-linecap="round"><rect x="3" y="3.5" width="18" height="17" rx="2.5"/><path d="M7.5 9h9M7.5 12.5h9M7.5 16h6"/></svg>`,
};

const status = c => `<div class="status" style="color:${c.text}"><span>9:41</span><span class="row" style="gap:6px">
  <svg width="18" height="11" viewBox="0 0 18 11" fill="${c.text}"><rect x="0" y="7" width="3" height="4" rx="1"/><rect x="5" y="5" width="3" height="6" rx="1"/><rect x="10" y="2.5" width="3" height="8.5" rx="1"/><rect x="15" y="0" width="3" height="11" rx="1"/></svg>
  <svg width="25" height="12" viewBox="0 0 25 12"><rect x="0.5" y="0.5" width="21" height="11" rx="3.5" fill="none" stroke="${c.text}" opacity=".4"/><rect x="2" y="2" width="18" height="8" rx="2" fill="${c.text}"/></svg></span></div>`;

// Extra symbols for the 1:1 design screens
Object.assign(ic, {
  wallet: c => `<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="1.8" stroke-linejoin="round"><rect x="3" y="6" width="18" height="14" rx="3"/><path d="M3 10h18M6 6l9-3 2 3"/><circle cx="16.5" cy="14.5" r="1.2" fill="${c}"/></svg>`,
  lock: c => `<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="1.8"><rect x="5" y="10.5" width="14" height="10" rx="2"/><path d="M8.5 10.5V8a3.5 3.5 0 0 1 7 0v2.5"/></svg>`,
  bell: c => `<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="1.8" stroke-linejoin="round"><path d="M6 16.5V11a6 6 0 0 1 12 0v5.5l1.5 2h-15z"/><path d="M10 20.5a2 2 0 0 0 4 0"/></svg>`,
  tri: c => `<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="1.8" stroke-linejoin="round"><path d="M12 3.5 2.8 19.5h18.4z"/><path d="M12 10v4M12 17h.01" stroke-linecap="round"/></svg>`,
  laptop: (c, s = 16) => `<svg width="${s}" height="${s}" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="1.8"><rect x="4" y="5" width="16" height="11" rx="1.5"/><path d="M2 19h20" stroke-linecap="round"/></svg>`,
  globe: c => `<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="1.8"><circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3c3 3.5 3 14.5 0 18M12 3c-3 3.5-3 14.5 0 18"/></svg>`,
  info: c => `<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="1.8"><circle cx="12" cy="12" r="9"/><path d="M12 11v6M12 7.5h.01" stroke-linecap="round"/></svg>`,
  clock: c => `<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="1.8" stroke-linecap="round"><circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/></svg>`,
  x: c => `<svg width="15" height="15" viewBox="0 0 16 16"><path d="M2 2l12 12M14 2 2 14" stroke="${c}" stroke-width="2" stroke-linecap="round"/></svg>`,
  torch: c => `<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="1.8" stroke-linejoin="round"><path d="M7 3h10v4l-2 3v11H9V10L7 7z"/><path d="M12 13v3" stroke-linecap="round"/></svg>`,
  camera: c => `<svg width="24" height="24" viewBox="0 0 24 24" fill="${c}"><path d="M8.5 5 10 3h4l1.5 2H19a2 2 0 0 1 2 2v11a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2z"/><circle cx="12" cy="12.5" r="3.6" fill="#fff"/></svg>`,
  keyboard: c => `<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="1.8"><rect x="2.5" y="6" width="19" height="12" rx="2"/><path d="M6 10h.01M9.5 10h.01M13 10h.01M16.5 10h.01M7 14h10" stroke-linecap="round"/></svg>`,
  passport: c => `<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="1.8"><rect x="5" y="2.5" width="14" height="19" rx="2"/><circle cx="12" cy="10" r="3.2"/><path d="M9 17h6" stroke-linecap="round"/></svg>`,
  car: c => `<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="1.8" stroke-linejoin="round"><path d="M4 16v-4l2-5h12l2 5v4z"/><circle cx="7.5" cy="16.5" r="1.5"/><circle cx="16.5" cy="16.5" r="1.5"/></svg>`,
  dot: (c, s = 8) => `<span style="display:inline-block;width:${s}px;height:${s}px;border-radius:50%;background:${c};flex:none"></span>`,
  houseFill: c => `<svg width="23" height="23" viewBox="0 0 24 24" fill="${c}"><path d="M3.5 10.5 12 3.5l8.5 7V20a1 1 0 0 1-1 1H15v-6H9v6H4.5a1 1 0 0 1-1-1z"/></svg>`,
});

const C = {
  page: '#FFFFFF', bg: '#FFFFFF', surface: '#FFFFFF', card: '#F4F5F7', muted: '#EBEDF0', sep: '#E9EBEF', text: '#171717', text2: '#858B95',
  primary: '#0E2A3F', blue: '#2B57A0', tonal: '#CAE3FD', highlight: '#EAF0F9', success: '#00C985', successText: '#00794F', successSoft: '#E5F9F1', danger: '#D92D4A',
  dangerSoft: '#FCEBEE', warning: '#B86E00',
};
const c = C;

const tabs = active => {
  const items = [['Home', active === 'Home' ? ic.houseFill : ic.house], ['Authenticator', ic.shield], ['Profile', ic.person]];
  return `<div class="fade"></div><div class="glassbar">${items.map(([n, f]) => {
    const on = n === active, col = on ? c.blue : c.text2;
    return `<div class="gtab" style="color:${col};${on ? 'background:rgba(0,0,0,.05)' : ''}">${f(col).replace(/width="25" height="25"/, 'width="23" height="23"')}<span>${n}</span></div>`;
  }).join('')}</div>`;
};

const phone = (label, inner, { tab, page = c.page, dark = false } = {}) =>
  `<figure><figcaption>${label}</figcaption><div class="phone" style="background:${page}">${status(dark ? { text: '#fff' } : c)}<div class="scroll">${inner}</div>${tab ? tabs(tab) : ''}<div class="home" style="background:${dark && tab !== 'Home' ? '#fff' : c.text}"></div></div></figure>`;

// Diro-style header: small back link, then a large bold left-aligned title and a grey subtitle.
const nav = (title, sub, left = 'back') => `<div class="nav">${left ? `<div class="navl"><span class="glassbtn">${left === 'x' ? ic.x(c.text) : ic.back(c.text)}</span></div>` : ''}<div class="navt">${title}</div>${sub ? `<div class="navs">${sub}</div>` : ''}</div>`;
const cardBox = (inner, pad = '14px 16px', extra = '') => `<div class="card" style="padding:${pad};${extra}">${inner}</div>`;
const chev = ic.chevron('#B5BAC2');
const sect = (title, rows) => `<div class="sect">${title}</div>${cardBox(rows.join('<div class="div"></div>'), '0 16px')}`;
const srow = (icon, title, { cap, capColor = c.successText, value, chevron = false, toggle } = {}) =>
  `<div class="srow">${icon}<div style="flex:1"><div style="font-size:15px">${title}</div>${cap ? `<div class="cap" style="color:${capColor}">${cap}</div>` : ''}</div>${value ? `<span style="color:${c.text2};font-size:12px;white-space:nowrap">${value}</span>` : ''}${toggle !== undefined ? `<div class="toggle ${toggle ? 'on' : ''}"><div></div></div>` : ''}${chevron ? chev : ''}</div>`;
const btn = (t, style = 'primary') => `<div class="btn ${style}">${t}</div>`;
// Service logo from logo.dev (fetch-logos.js), on a white tile as in the app; letter tile if not fetched.
const logoCache = (() => { try { return JSON.parse(fs.readFileSync(path.join(__dirname, '.logo-cache.json'), 'utf8')); } catch { return {}; } })();
const brandIcon = (() => { try { return 'data:image/png;base64,' + fs.readFileSync(path.join(repo, 'Authenticatie/Assets.xcassets/BrandAuthentic.imageset/BrandAuthentic.png')).toString('base64'); } catch { return null; } })();
const logo = (domain, l, s = 30) => logoCache[domain]
  ? `<div class="mono" style="width:${s}px;height:${s}px;background:#fff;overflow:hidden"><img src="${logoCache[domain]}" style="width:${Math.round(s * .72)}px;height:${Math.round(s * .72)}px;object-fit:contain"></div>`
  : mono(l, s);
const mono = (l, s = 30) => `<div class="mono" style="width:${s}px;height:${s}px;font-size:${s * .45}px">${l}</div>`;
const capOk = t => `${ic.checkCircle(c.success, 13)} ${t}`;
const ring = (pct, s, inner, col = c.primary, w = 5) => {
  const r = (s - w) / 2, len = 2 * Math.PI * r;
  return `<div style="position:relative;width:${s}px;height:${s}px;flex:none"><svg width="${s}" height="${s}" style="transform:rotate(-90deg)"><circle cx="${s / 2}" cy="${s / 2}" r="${r}" fill="none" stroke="${c.sep}" stroke-width="${w}"/><circle cx="${s / 2}" cy="${s / 2}" r="${r}" fill="none" stroke="${col}" stroke-width="${w}" stroke-linecap="round" stroke-dasharray="${len * pct} ${len}"/></svg><div class="ringin">${inner}</div></div>`;
};

// ---------- Sheet 1: Home, Authenticator, Lock, Push approval ----------
const qa = (icon, t) => `<div style="flex:1;display:flex;flex-direction:column;align-items:center;gap:6px"><div style="width:48px;height:48px;border-radius:50%;background:${c.card};display:flex;align-items:center;justify-content:center">${icon}</div><div style="font-size:10.5px;text-align:center;line-height:1.2">${t}</div></div>`;
const sh = (t, a) => `<div class="row" style="justify-content:space-between;margin:18px 0 8px"><div style="font-weight:600;font-size:16px">${t}</div>${a ? `<span style="color:${c.blue};font-size:12px;font-weight:600">${a}</span>` : ''}</div>`;
const sm = (f, col = c.primary) => f(col).replace(/width="\d+" height="\d+"/, 'width="20" height="20"');
const home = phone('Home', `<div style="padding:6px 16px 0">
  <div class="row" style="gap:10px"><div style="flex:1">${wordmark(c, 15)}</div><div style="width:36px;height:36px;border-radius:50%;background:#fff;border:1px solid #E3E6EA;display:flex;align-items:center;justify-content:center">${ic.qrscan(c.text).replace(/width="\d+" height="\d+"/, 'width="17" height="17"')}</div><div style="width:36px;height:36px;border-radius:50%;background:${c.primary};color:#fff;display:flex;align-items:center;justify-content:center;font-weight:600">A</div></div>
  <div style="font-size:30px;font-weight:700;margin:14px 0 4px">Good morning</div>
</div>
<div style="position:relative;background:#fff;padding:12px 16px 120px">
  <div style="font-weight:600;font-size:16px;margin-bottom:10px">Quick actions</div>
  <div class="row" style="align-items:flex-start">${qa(sm(ic.qrscan), 'Scan to<br>log in')}${qa(sm(ic.shield), 'Codes')}${qa(ic.phone(c.primary, 20), 'Devices')}${qa(ic.wallet(c.primary), 'EU Wallet')}${qa(sm(ic.person), 'Identity')}</div>
  <div class="card" style="background:${c.highlight};padding:14px 16px;margin-top:16px"><div class="row" style="align-items:flex-start;gap:10px">${ic.dot(c.warning, 10)}<div style="flex:1;margin-top:-4px"><div class="b" style="color:${c.blue}">Verification submitted</div><div class="s">Not verified yet · waiting for review</div></div>${chev}</div></div>
  ${sh('Your accounts', 'See all')}${cardBox(`<div class="row" style="justify-content:space-between"><div class="row" style="gap:7px">${[['github.com', 'G'], ['google.com', 'G'], ['slack.com', 'S'], ['figma.com', 'F']].map(([d, l]) => logo(d, l)).join('')}</div>${chev}</div><div class="s" style="margin-top:8px">4 accounts linked</div>`)}
  ${sh('Recent activity', 'See all')}${cardBox(`${[[ic.person, 'Signed in · This device', '2m ago'], [ic.laptop, 'Device removed · 203.0.113.20', '10:24 AM']].map(([f, t, w], i) => `<div class="row" style="gap:10px;${i ? 'margin-top:10px;' : ''}font-size:13px">${f(c.text2).replace(/width="\d+" height="\d+"/, 'width="16" height="16"')}<span style="flex:1">${t}</span><span class="s">${w}</span></div>`).join('')}`)}
</div>`, { tab: 'Home', page: '#fff' });

const totp = (l, n, e, code, sec, d) => cardBox(`<div class="row" style="gap:10px;align-items:flex-start">${logo(d, l, 34)}<div style="flex:1"><div class="b">${n}</div><div class="s">${e}</div></div>${ring(sec / 30, 30, `<span style="font-size:10px;color:${c.successText}">${sec}</span>`, c.success, 2.5)}</div><div class="row" style="justify-content:space-between;align-items:flex-end;margin-top:4px"><div class="code">${code}</div>${ic.copy(c.text2)}</div>`, '14px 16px 10px');
const auth = phone('Authenticator', `<div style="padding:0 16px 120px"><div style="font-size:30px;font-weight:700;margin:10px 0 12px">Authenticator</div>
  <div class="search">${ic.search(c.text2)}<span>Search accounts…</span></div>
  ${totp('G', 'GitHub', 'name@example.com', '482 915', 19, 'github.com')}${totp('G', 'Google Workspace', 'name@example.com', '731 062', 19, 'google.com')}${totp('S', 'Slack', 'name@example.com', '194 835', 19, 'slack.com')}${totp('F', 'Figma', 'name@example.com', '602 489', 19, 'figma.com')}
  ${btn(`${ic.plus(c.text, 15)}&nbsp; Add account`, 'outline')}</div>`, { tab: 'Authenticator' });

const approvalScreen = `${nav('Security Approval')}<div style="padding:14px 16px">
  ${cardBox(`<div class="row" style="gap:10px">${mono('D', 30)}<span style="font-weight:500">Diro sign-in attempt</span></div>`, '10px 12px')}
  <div style="text-align:center;font-size:21px;font-weight:600;margin:12px 0 10px">Are you trying to log in?</div>
  ${cardBox(['Code: K7Q-4M2', 'Device: Safari on Mac', 'Location: Amsterdam, NL', 'IP: 203.0.113.24', 'Time: now'].map(t => `<div style="margin:4px 0"><b>${t.split(':')[0]}:</b>${t.split(':').slice(1).join(':')}</div>`).join(''))}
  <div class="s" style="text-align:center;margin:10px 6px 0">Only approve if you started this yourself and the code matches the one on the other screen.</div>
  <div style="display:flex;justify-content:center;margin:6px 0 4px">${ic.laptop('#B5BAC2', 64)}</div>
  ${btn('Yes, Approve with Face ID')}${btn('No, Reject', 'outline')}<div class="s" style="text-align:center;margin-top:10px">Expires in 01:45</div>
</div>`;
const approval = phone('Log in with AUTHENTIC (approval)', approvalScreen, { page: c.bg });

const lock = phone('Security Verification (app lock)', `<div class="nav"><div class="navt">Security Verification</div></div>
  <div style="display:flex;flex-direction:column;align-items:center;padding:150px 30px 0;text-align:center">${ic.faceid(c.primary).replace('width="17" height="17"', 'width="80" height="80"').replace('stroke-width="2"', 'stroke-width="1"')}
  <div style="font-size:21px;font-weight:600;margin-top:22px">AUTHENTIC is locked</div><div class="s" style="margin-top:6px">Use Face ID, Touch ID or your device passcode to see your codes.</div></div>
  <div style="position:absolute;left:16px;right:16px;bottom:40px">${btn('Confirm Verification')}</div>`, { page: c.bg });

// ---------- Sheet 2: Devices, Security settings, Profile, Log, Scan QR ----------
const devices = phone('Trusted Devices', `${nav('Trusted Devices', 'Manage your authenticated devices')}<div style="padding:12px 16px 120px">
  <div style="font-weight:500;margin:4px 0 10px">2 Active Devices</div>
  ${cardBox(`<div class="row" style="gap:12px;align-items:flex-start">${ic.phone(c.text, 24)}<div><div class="b">This iPhone</div><div class="s" style="color:${c.successText}">This device · Active now</div></div></div><div class="s" style="margin-top:10px">iOS 26.1<br>Last activity: Just now</div>`)}
  ${cardBox(`<div class="row" style="gap:12px;align-items:flex-start">${ic.laptop(c.text, 24)}<div><div class="b">iPad</div><div class="s">Signed in 12 Dec 2026</div></div></div><div class="s" style="margin-top:10px">iPadOS 26.1<br>Last activity: 2 hours ago<br>IP: 203.0.113.20</div><div class="div" style="margin:12px 0"></div><div style="text-align:center;color:${c.danger};font-weight:500">Revoke Access</div>`)}
  <div style="position:absolute;left:16px;right:16px;bottom:96px">${btn(`${ic.plus('#fff', 14)}&nbsp; Pair New Device`)}</div></div>`, { tab: 'Profile' });

const settings = phone('Security Settings', `${nav('Security Settings')}<div style="padding:6px 16px 120px">
  ${sect('Access &amp; Biometrics', [srow(ic.faceid(c.text), 'Face ID', { toggle: true }), srow(ic.lock(c.text), 'Auto-Lock', { value: 'After 1 Minute', chevron: true })])}
  ${sect('Advanced Security', [srow(ic.key(c.text), 'Security Keys (FIDO2)', { cap: 'Not available yet', capColor: c.text2 }), srow(ic.phone(c.text, 18), 'Code storage', { cap: 'On this device only, in the iOS Keychain.', capColor: c.text2 })])}
  ${sect('Notifications', [srow(ic.bell(c.text), 'Push Alerts for Approvals', { cap: 'Not available yet', capColor: c.text2 }), srow(ic.tri(c.text), 'Critical Login Warnings', { cap: 'Not available yet', capColor: c.text2 })])}
  <div class="s" style="margin:6px 4px">Push alerts need the approval service, which isn't live yet.</div></div>`, { tab: 'Profile' });

const profile = phone('Profile &amp; Verification', `${nav('Profile &amp; Verification', '', null)}<div style="padding:10px 16px 120px">
  ${cardBox(`<div class="row" style="gap:12px"><div class="avatar" style="width:46px;height:46px;font-size:20px">A</div><div><div class="b">alex@example.com</div><div class="s">AUTHENTIC account</div></div></div><div class="chip" style="background:${c.muted};color:${c.text2}">${ic.clock(c.text2).replace('width="18" height="18"', 'width="13" height="13"')} Identity verification pending</div>`)}
  ${sect('Verification Documents', [srow(ic.idcard(c.text), 'Passport', { cap: `${ic.clock(c.text2).replace('width="18" height="18"', 'width="12" height="12"')} Pending review`, capColor: c.text2, chevron: true }), srow(ic.faceid(c.text), 'Face Match &amp; Biometrics', { cap: 'Not available yet', capColor: c.text2 })])}
  ${sect('Contact Info', [srow(ic.mail(c.text), 'Email: alex****@example.com', { cap: capOk('Verified') })])}
  ${sect('Security', [srow(ic.shield(c.text).replace(/width="25" height="25"/, 'width="18" height="18"'), 'Security Settings', { chevron: true }), srow(ic.phone(c.text, 18), 'Trusted Devices', { chevron: true }), srow(ic.list(c.text), 'Security Log', { chevron: true })])}
  ${btn('Sign Out', 'outline')}</div>`, { tab: 'Profile' });

const entry = (day, time, dot, title, origin, tag, tone) => `<div class="row" style="align-items:flex-start;gap:10px;margin-bottom:10px"><div style="width:62px;text-align:right;padding-top:10px;font-size:12px"><b>${day}</b><br><span class="s">${time}</span></div>
  ${cardBox(`<div class="row" style="gap:8px">${ic.dot(dot)}<b style="font-size:14px">${title}</b></div><div class="s" style="margin:3px 0 6px 16px">${origin}</div><span class="tag" style="margin-left:16px;background:${tone === 'ok' ? c.successSoft : tone === 'bad' ? c.dangerSoft : c.muted};color:${tone === 'ok' ? c.successText : tone === 'bad' ? c.danger : c.text2}">${tag}</span>`, '10px 12px', 'flex:1;margin:0;border-radius:12px')}</div>`;
const log = phone('Security Log', `${nav('Security Log', 'All recent authentication events')}<div style="padding:10px 16px 120px">
  <div class="row" style="gap:8px;margin-bottom:14px">${['All', 'Logins', 'Devices', 'Alerts'].map((t, i) => `<span class="fchip" style="${i === 0 ? `border:1.5px solid ${c.primary}` : ''}">${t}</span>`).join('')}</div>
  ${entry('Today', '10:42 AM', c.success, 'Signed in', 'This device', 'Success', 'ok')}
  ${entry('Today', '10:24 AM', '#B5BAC2', 'Device removed', '203.0.113.20', 'Removed', 'n')}
  ${entry('Yesterday', '4:15 PM', c.success, 'Signed in', '203.0.113.20', 'Success', 'ok')}
  ${entry('Dec 12', '11:08 AM', c.danger, 'Blocked sign-in attempt', '198.51.100.7', 'Blocked', 'bad')}</div>`, { tab: 'Profile' });

const qr = phone('Add Account (Scan QR)', `${nav('Scan QR Code', 'Two-step setup code or AUTHENTIC login code', 'x')}
  <div style="background:#2B2F33;height:360px;position:relative;display:flex;align-items:center;justify-content:center">
    <div style="position:relative;width:200px;height:200px;margin-top:-50px">${['tl', 'tr', 'bl', 'br'].map(k => `<div class="corner ${k}"></div>`).join('')}<div class="qr"></div><div class="scanline"></div></div>
    <div class="qrinfo">${ic.info('#fff')}<span>Setup codes add an account; login codes open an approval</span></div></div>
  <div style="padding:20px 16px;text-align:center"><div class="s" style="font-size:13px;margin-bottom:16px">Hold your camera up to the QR code provided by the service (GitHub, Google, etc.)</div>
  <div class="row" style="gap:10px">${btn('Enter Setup Key Manually', 'outline" style="flex:1;margin:0')}<div class="btn outline" style="width:54px;margin:0">${ic.torch(c.text)}</div></div></div>`, { page: c.bg });

// ---------- Sheet 3: identity flow ----------
const docRow = (icon, t, s, sel) => `<div class="drow" style="${sel ? `border:1.5px solid ${c.primary}` : ''}"><div class="tile">${icon}</div><div style="flex:1"><div class="b">${t}</div><div class="s">${s}</div></div>${sel ? ic.checkCircle(c.success, 20) : chev}</div>`;
const select = phone('1. Select Document', `${nav('Verify Your Identity', 'Choose an official document to verify your account', 'x')}<div style="padding:12px 16px">
  <div class="infobox">${ic.clock(c.text2)}<span>Scanning takes about 2 minutes.<br>Have your physical document ready.</span></div>
  ${docRow(ic.passport(c.text), 'Passport', 'Any country', true)}${docRow(ic.idcard(c.text), 'UAE Emirates ID', 'Card issued in the UAE')}${docRow(ic.idcard(c.text), 'European ID card', 'EU/EEA national ID card')}<div style="opacity:.5">${docRow(ic.car(c.text), 'Driving licence', 'Not supported yet')}</div>${docRow(ic.idcard(c.text), 'Residence permit', 'Card with machine-readable lines')}
  <div style="position:absolute;left:0;right:0;bottom:30px;padding:0 16px;border-top:1px solid ${c.sep};padding-top:12px"><div class="row s" style="gap:8px;margin-bottom:12px;font-size:12px">${ic.lock(c.text2)}Read on this device. Images aren't stored or uploaded.</div>${btn('Continue')}</div></div>`, { page: c.bg });

const specimen = `<div class="doc"><div class="dhead">UTOPIA · PASSPORT</div><div class="row" style="gap:10px;align-items:flex-start"><div class="dphoto"></div><div class="dlines">${'<i></i>'.repeat(6)}</div></div><div class="mrz">P&lt;UTOSPECIMEN&lt;&lt;TEST&lt;PERSON&lt;&lt;&lt;&lt;&lt;&lt;&lt;&lt;&lt;&lt;&lt;&lt;<br>X123456785UTO9001158F3412318&lt;&lt;&lt;&lt;&lt;&lt;&lt;&lt;&lt;&lt;</div></div>`;
const scan = phone('2. Scan Document', `${nav('Scan Passport', 'Align the photo page inside the frame')}
  <div style="background:#3A3530;height:440px;position:relative;display:flex;justify-content:center;padding-top:50px">
    <div style="position:relative;width:300px;height:212px">${['tl', 'tr', 'bl', 'br'].map(k => `<div class="corner ${k}" style="border-color:${c.success}"></div>`).join('')}<div style="position:absolute;inset:10px">${specimen}</div></div>
    <div class="tipchip">Keep document flat · Ensure good lighting</div>
    <div class="tooltip">All lines read correctly. Tap the shutter.</div></div>
  <div style="background:#000;height:120px;display:flex;align-items:center;justify-content:space-between;padding:0 30px"><div class="cbtn">${ic.keyboard('#fff')}</div><div class="shutter"><div>${ic.camera(c.text)}</div></div><div class="cbtn">${ic.torch('#fff')}</div></div>`, { page: '#000', dark: true });

const review = phone('3. Review Capture', `${nav('Review Scan', 'Check if all details are clearly legible')}<div style="padding:10px 16px">
  ${cardBox(`<div style="padding:10px">${specimen}</div><div class="div"></div><div style="padding:12px 14px">${['All lines are sharp and read correctly', 'This is a passport', 'Valid until 18 December 2034'].map(t => `<div class="row" style="gap:8px;margin:7px 0;font-size:14px">${ic.checkCircle(c.success, 17)}${t}</div>`).join('')}</div>`, '0')}
  <div class="sect">Details read from your document</div>${cardBox([['Surname', 'SPECIMEN'], ['Given names', 'TEST PERSON'], ['Document number', 'X12345678'], ['Expiry date', '18 December 2034']].map(([k, v]) => `<div class="row" style="justify-content:space-between;padding:9px 0;font-size:13px;border-bottom:1px solid ${c.sep}"><span class="s">${k}</span><b>${v}</b></div>`).join(''), '2px 16px')}
  <div style="position:absolute;left:16px;right:16px;bottom:30px">${btn('My ID is Readable')}${btn('Retake Photo', 'outline')}</div></div>`, { page: c.bg });

const selfie = phone('4. Selfie &amp; Face Match (not available)', `${nav('Take a Selfie', 'Confirm that you are the document owner')}
  <div style="background:${c.muted};height:270px;position:relative;display:flex;align-items:center;justify-content:center"><div style="width:180px;height:240px;border:2px dashed #B5BAC2;border-radius:50%"></div><div class="tipchip" style="bottom:16px">The selfie check isn't available yet</div></div>
  <div style="text-align:center;padding:20px 28px"><div style="font-size:21px;font-weight:600">Not available yet</div><div class="s" style="margin-top:6px">Liveness and face match need a certified provider. You can submit your document now; your identity stays unverified until these checks are done.</div></div>
  <div style="position:absolute;left:16px;right:16px;bottom:30px"><div class="s" style="text-align:center;font-size:12px;margin-bottom:8px">Only the document type is sent. The details you scanned stay on this device.</div>${btn('Submit Document for Review')}</div>`, { page: c.bg });

const processing = phone('5. Processing Verification', `<div class="nav"><div class="navt">Processing Verification</div></div><div style="padding:30px 16px;display:flex;flex-direction:column;align-items:center">
  ${ring(2 / 6, 120, ic.list(c.primary).replace('width="17" height="17"', 'width="40" height="40"').replace('stroke-width="2"', 'stroke-width="1.4"'), c.success, 6)}
  <div style="font-size:21px;font-weight:600;margin:20px 0 16px">Waiting for Review</div>
  ${cardBox([['Document scanned on this device', 1], ['Submitted for review', 1], ['Document is genuine · waiting', 0], ['Details are consistent · waiting', 0], ['Liveness check · not available yet', 2], ['Face matches the document · not available yet', 2]].map(([t, d]) => `<div class="row" style="gap:8px;margin:7px 0;font-size:13px;color:${d === 1 ? c.successText : c.text2}">${d === 1 ? ic.checkCircle(c.success, 15) : ic.clock(c.text2).replace('width="18" height="18"', 'width="15" height="15"')}${t}</div>`).join(''), '10px 14px', 'width:100%;box-sizing:border-box')}
  <div style="position:absolute;left:16px;right:16px;bottom:30px"><div class="s" style="text-align:center;margin-bottom:10px">Your identity is not verified yet. You'll see the result in Profile.</div>${btn('Return to Dashboard')}</div></div>`, { page: c.bg });

const css = `*{box-sizing:border-box}body{margin:0;background:#EEF0F3;font-family:-apple-system,"SF Pro Text",Inter,"Helvetica Neue",Arial,sans-serif;color:${c.text};padding:40px 30px 50px}
h1{display:flex;flex-direction:column;align-items:center;gap:8px;margin:0 0 30px;font-size:15px;font-weight:400;color:#5b616b}
.grid{display:flex;gap:28px;justify-content:center;flex-wrap:wrap}figure{margin:0;display:flex;flex-direction:column;align-items:center;gap:12px}
figcaption{font-size:16px;font-weight:500;color:#333;max-width:310px;text-align:center}
.phone{width:310px;height:672px;border-radius:46px;border:9px solid #1d1f22;position:relative;overflow:hidden;box-shadow:0 20px 50px rgba(0,0,0,.18);font-size:14px}
.status{height:44px;display:flex;justify-content:space-between;align-items:center;padding:0 26px;font-weight:600;font-size:14px}
.scroll{position:absolute;top:44px;bottom:0;left:0;right:0;overflow:hidden}.home{position:absolute;bottom:7px;left:50%;width:110px;height:4px;border-radius:3px;transform:translateX(-50%)}
.row{display:flex;align-items:center}.b{font-weight:600;font-size:14px}.s{color:${c.text2};font-size:12px;line-height:1.4}
.card{background:${c.card};border-radius:14px;margin-bottom:10px}.div{height:1px;background:#E4E7EB}
.pill{flex:1;height:42px;border-radius:21px;display:flex;align-items:center;justify-content:center;gap:6px;font-weight:600;font-size:13px}
.avatar{border-radius:50%;background:#fff;color:${c.primary};border:1px solid ${c.sep};display:flex;align-items:center;justify-content:center;font-weight:600}
.mono{border:1px solid ${c.sep};border-radius:9px;display:flex;align-items:center;justify-content:center;font-weight:600;background:#fff}
.ringin{position:absolute;inset:0;display:flex;align-items:center;justify-content:center}.bul{display:flex;flex-direction:column;gap:5px;font-size:12px}
.fade{position:absolute;left:0;right:0;bottom:0;height:110px;background:linear-gradient(to bottom,transparent,${c.page} 70%)}
.glassbar{position:absolute;left:22px;right:22px;bottom:22px;height:60px;border-radius:30px;display:flex;align-items:center;justify-content:space-around;padding:0 6px;background:rgba(255,255,255,.7);backdrop-filter:blur(14px);border:1px solid rgba(255,255,255,.9);box-shadow:0 8px 30px rgba(0,0,0,.12)}
.gtab{flex:1;height:50px;border-radius:25px;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:2px;font-size:10px;font-weight:500}
.search{height:40px;border-radius:12px;background:${c.card};display:flex;align-items:center;gap:8px;padding:0 10px;color:${c.text2};margin-bottom:12px}
.code{font-size:30px;font-weight:700;color:${c.primary};letter-spacing:.5px;font-variant-numeric:tabular-nums}
.btn{height:46px;border-radius:23px;display:flex;align-items:center;justify-content:center;font-weight:600;font-size:15px;margin-top:10px}
.btn.primary{background:${c.primary};color:#fff}.btn.outline{background:#fff;border:1px solid #D5DADD;color:${c.primary}}.btn.secondary{background:${c.tonal};color:${c.primary}}
.nav{padding:4px 16px 8px;position:relative;background:#fff}.navl{display:flex;align-items:center;margin-bottom:8px;height:38px}.glassbtn{width:38px;height:38px;border-radius:50%;display:flex;align-items:center;justify-content:center;background:rgba(255,255,255,.72);backdrop-filter:blur(12px);box-shadow:0 1px 1px rgba(0,0,0,.04),0 4px 14px rgba(14,42,63,.12),inset 0 0 0 .5px rgba(255,255,255,.9);border:.5px solid rgba(14,42,63,.08)}
.navt{font-weight:700;font-size:26px;letter-spacing:-.3px}.navs{font-size:12px;color:${c.text2};margin-top:2px}
.sect{font-size:11px;color:${c.text2};text-transform:uppercase;margin:16px 4px 6px;letter-spacing:.3px}
.srow{display:flex;align-items:center;gap:12px;min-height:48px;padding:6px 0}.cap{font-size:12px;display:flex;align-items:center;gap:4px;margin-top:2px}
.toggle{width:46px;height:28px;border-radius:14px;background:${c.sep};position:relative}.toggle.on{background:${c.success}}.toggle div{position:absolute;top:2px;left:2px;width:24px;height:24px;border-radius:50%;background:#fff;box-shadow:0 1px 3px rgba(0,0,0,.2)}.toggle.on div{left:20px}
.chip{margin-top:12px;border-radius:10px;padding:7px 10px;font-size:12px;display:flex;align-items:center;gap:6px}
.tag{display:inline-block;font-size:11px;font-weight:500;padding:3px 8px;border-radius:6px}.fchip{border-radius:16px;padding:6px 13px;font-size:12px;background:${c.card}}
.corner{position:absolute;width:30px;height:30px;border:3px solid ${c.success}}.tl{top:0;left:0;border-right:0;border-bottom:0;border-radius:12px 0 0 0}.tr{top:0;right:0;border-left:0;border-bottom:0;border-radius:0 12px 0 0}.bl{bottom:0;left:0;border-right:0;border-top:0;border-radius:0 0 0 12px}.br{bottom:0;right:0;border-left:0;border-top:0;border-radius:0 0 12px 0}
.qr{position:absolute;inset:26px;border-radius:8px;background:#fff repeating-conic-gradient(#111 0 25%,#fff 0 50%) 0 0/18px 18px;opacity:.85}
.scanline{position:absolute;left:-10px;right:-10px;top:96px;height:2px;background:linear-gradient(90deg,transparent,${c.success},transparent);box-shadow:0 0 8px ${c.success}}
.qrinfo{position:absolute;left:16px;right:16px;bottom:16px;border:1px solid rgba(255,255,255,.2);background:rgba(255,255,255,.12);border-radius:10px;padding:10px 12px;color:#fff;display:flex;gap:10px;font-size:12px}
.infobox{background:${c.muted};border-radius:12px;padding:10px 12px;display:flex;gap:10px;font-size:12px;margin-bottom:12px}
.drow{display:flex;align-items:center;gap:10px;background:${c.card};border-radius:12px;padding:7px 10px;margin-bottom:7px}.tile{width:34px;height:34px;border-radius:10px;background:${c.muted};display:flex;align-items:center;justify-content:center}
.doc{background:linear-gradient(135deg,#F3EEDC,#E4EAD8);border-radius:8px;padding:10px;font-size:7px;color:#4a4a4a}.dhead{font-weight:700;letter-spacing:.5px;margin-bottom:6px}
.dphoto{width:52px;height:64px;background:linear-gradient(#C9C2B6,#9C948A);border-radius:4px}.dlines{flex:1;display:flex;flex-direction:column;gap:5px}.dlines i{display:block;height:5px;background:rgba(0,0,0,.15);border-radius:2px}
.mrz{font-family:"OCR B","Courier New",monospace;font-size:7.4px;margin-top:8px;letter-spacing:.2px;color:#222}
.tipchip{position:absolute;bottom:110px;left:50%;transform:translateX(-50%);background:rgba(0,0,0,.5);color:#fff;font-size:12px;padding:6px 10px;border-radius:8px;white-space:nowrap}
.tooltip{position:absolute;bottom:30px;left:30px;right:30px;background:rgba(255,255,255,.95);border-radius:12px;padding:12px;text-align:center;font-weight:500;font-size:14px}
.shutter{width:74px;height:74px;border-radius:50%;border:4px solid #fff;display:flex;align-items:center;justify-content:center}.shutter div{width:60px;height:60px;border-radius:50%;background:#fff;display:flex;align-items:center;justify-content:center}
.cbtn{width:46px;height:46px;border-radius:50%;background:rgba(255,255,255,.15);display:flex;align-items:center;justify-content:center}
.note{margin-top:14px;font-size:11px;color:${c.warning};text-align:center}`;

const sheet = (subtitle, screens) => `<!doctype html><html><head><meta charset="utf-8"><style>${css}</style></head><body><h1>${wordmark(c, 40)}<span>${subtitle}</span></h1><div class="grid">${screens.join('')}</div>
<p style="text-align:center;color:#7a808a;font-size:12px;margin-top:26px">Mockup drawn from the app's tokens and layouts, not a device screenshot (the app has not been built in Xcode here). Names, e-mail, IP addresses and the "Utopia" passport are sample data.</p></body></html>`;

// ---------- EU Digital Identity Wallet ----------
const docCard = (icon, t, sub) => `<div class="card row" style="background:${c.highlight};padding:14px 16px;gap:12px">${`<div style="width:40px;height:40px;border-radius:50%;background:rgba(255,255,255,.75);display:flex;align-items:center;justify-content:center;flex:none">${icon}</div>`}<div style="flex:1"><div class="b" style="color:${c.blue}">${t}</div><div class="s">${sub}</div></div>${chev}</div>`;
const euWallet = phone('EU Wallet', `${nav('EU Wallet', 'European Digital Identity')}<div style="padding:8px 16px 120px">
  <div class="card" style="background:${c.highlight};color:${c.blue};font-size:12px;padding:12px 14px">Test environment: documents come from the EU reference issuer and have no legal value.</div>
  ${sh('Your documents')}${docCard(ic.person(c.blue).replace(/width="\d+" height="\d+"/, 'width="20" height="20"'), 'Personal ID (PID)', 'EUDI Issuer · Valid until 15 Mar 2027')}${docCard(ic.car(c.blue), 'Driving licence (mDL)', 'EUDI Issuer · Valid until 15 Dec 2027')}
  ${sh('Add a document')}${cardBox([['Personal ID (PID)', 'Name, date of birth, nationality'], ['Driving licence (mDL)', 'ISO 18013-5 mobile driving licence']].map(([t, d]) => `<div class="row" style="gap:12px;padding:6px 0"><div class="tile">${ic.passport(c.text)}</div><div style="flex:1"><div style="font-size:14px">${t}</div><div class="s">${d}</div></div><div style="width:22px;height:22px;border-radius:50%;background:${c.blue};color:#fff;display:flex;align-items:center;justify-content:center;font-weight:700">+</div></div>`).join('<div class="div"></div>'), '6px 16px')}
</div>`, { tab: 'Profile' });
const tg = on => `<div class="toggle ${on ? 'on' : ''}" style="${on ? `background:${c.blue}` : ''}"><div></div></div>`;
const share = phone('Share data (OpenID4VP)', `${nav('Share data', 'EU Digital Identity Wallet', 'x')}<div style="padding:8px 16px">
  <div class="card" style="background:${c.highlight};padding:14px 16px"><div class="b" style="color:${c.blue};font-size:16px">Example Car Rental B.V.</div><div style="margin:6px 0"><span class="tag" style="background:${c.successSoft};color:${c.successText}">${ic.check(c.successText, 11)} Verified by the EU trusted list</span></div><div class="s">asks to see the details below. Only share if you started this yourself.</div></div>
  <div class="sect">Driving licence (mDL)</div>${cardBox([['Family name', 'Required'], ['Driving privileges', 'Required'], ['Portrait', 1], ['Age over 21', 0]].map(([t, r]) => `<div class="row" style="justify-content:space-between;min-height:42px"><span>${t}</span>${typeof r === 'string' ? `<span class="s">${r}</span>` : tg(r)}</div>`).join('<div class="div"></div>'), '2px 16px')}
  <div style="position:absolute;left:16px;right:16px;bottom:30px">${btn('Share with Face ID')}${btn("Don't share", 'outline')}</div></div>`, { page: c.bg });

// Sign-in: welcome → email → code → passkey (Views/Onboarding). The app shows only the wordmark until
// the official symbol file is supplied, so the mockup does too.
const wordOnly = h => fs.readFileSync(path.join(repo, 'brand/wordmark/Wordmark-Indigo.svg'), 'utf8')
  .replace(/fill="#[0-9A-Fa-f]{6}"/g, `fill="${c.primary}"`)
  .replace(/width="[^"]+" height="[^"]+"/, `height="${h}" style="display:block;margin:0 auto"`);
const bottom = inner => `<div style="position:absolute;left:20px;right:20px;bottom:30px">${inner}</div>`;
const welcome = phone('Welcome', `<div style="height:640px;display:flex;flex-direction:column;align-items:center;justify-content:center;padding-bottom:80px">${wordOnly(30)}<div class="s" style="margin-top:12px">Your secure sign-in for Diraco</div></div>
  ${bottom(`${btn('Sign in')}<div class="s" style="text-align:center;font-size:11px;margin-top:14px;padding:0 14px">By signing in, you accept our <b style="color:${c.text}">Terms of Use</b> and <b style="color:${c.text}">Privacy Policy</b>.</div>`)}`);
const field = (t, ph) => `<div class="card" style="padding:14px 16px;margin-top:16px"><span style="${ph ? `color:${c.text2}` : ''}">${t}</span></div>`;
const emailStep = phone('Email', `${nav('')}<div style="padding:6px 20px">${wordOnly(16).replace('margin:0 auto', 'margin:0')}<div style="font-size:26px;font-weight:700;margin-top:22px">Let’s verify your email</div><div class="s" style="margin-top:22px">Your email</div>${field('sam@example.com').replace('margin-top:16px', 'margin-top:6px')}</div>${bottom(btn('Continue'))}`);
const box = d => `<div style="width:42px;height:52px;border-radius:12px;background:${c.card};display:flex;align-items:center;justify-content:center;font-size:22px;font-weight:600">${d}</div>`;
const codeStep = phone('Email code', `${nav('')}<div style="padding:6px 20px"><div style="font-size:26px;font-weight:700">Verify your email</div><div class="s" style="margin-top:6px">Please check your inbox and enter the 6-digit code we’ve just sent to:</div><div class="b" style="margin-top:4px">sam@example.com</div><div class="row" style="gap:8px;margin-top:22px">${['4', '8', '2', '9', '1', '3'].map(box).join('')}</div><div style="color:${c.text2};font-size:13px;font-weight:600;margin-top:18px">Resend a new code in 42s</div></div>`);
const keyIcon = `<div style="width:104px;height:104px;border-radius:50%;background:${c.tonal};display:flex;align-items:center;justify-content:center;margin:0 auto"><svg width="46" height="46" viewBox="0 0 24 24" fill="none" stroke="${c.primary}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="9" cy="7" r="4"/><path d="M2 21v-1a6 6 0 0 1 9-5.2"/><circle cx="17" cy="15" r="2.5"/><path d="M17 17.5V22M17 20h2"/></svg></div>`;
const keyStep = (label, t, m, b) => phone(label, `<div style="height:600px;display:flex;flex-direction:column;justify-content:center;text-align:center;padding:0 28px">${keyIcon}<div style="font-size:22px;font-weight:600;margin-top:28px">${t}</div><div class="s" style="margin-top:6px">${m}</div><div class="b" style="margin-top:12px">sam@example.com</div></div>${bottom(btn(b))}`);
const passkeyCreate = keyStep('Passkey: first sign-in', 'Create your passkey', 'From now on you sign in with your email code and this passkey. It stays on your device, protected by Face ID.', 'Create passkey');
const passkeyUse = keyStep('Passkey: every sign-in after', 'Confirm with your passkey', 'Your email code is correct. Use your passkey to finish signing in.', 'Use passkey');

// Secure Browser (Views/Browser): government sign-in only, private, sandboxed.
const govSites = [['digid.nl', 'DigiD', 'digid.nl', 'Sign in to the Dutch government'], ['overheid.nl', 'MijnOverheid', 'mijn.overheid.nl', 'Your messages and personal data'], ['belastingdienst.nl', 'Belastingdienst', 'belastingdienst.nl', 'Taxes and benefits'], ['uwv.nl', 'UWV', 'uwv.nl', 'Work and income']];
const flagImg = code => `<img src="data:image/svg+xml;base64,${fs.readFileSync(path.join(repo, 'brand/flags/svg', code + '.svg')).toString('base64')}" style="width:21px;height:14px;border-radius:3px;box-shadow:0 0 0 .5px #D5DADD">`;
const countryChips = [['NL', 'Netherlands'], ['BE', 'Belgium'], ['DE', 'Germany'], ['FR', 'France'], ['ES', 'Spain']].map(([f, n], i) => `<span style="flex:none;height:32px;border-radius:16px;padding:0 12px;display:flex;align-items:center;gap:6px;font-size:12.5px;${i === 0 ? `background:${c.primary};color:#fff;font-weight:600` : `background:${c.card}`}">${flagImg(f)} ${n}</span>`).join('');
const lockSm = col => `<svg width="10" height="11" viewBox="0 0 24 26" style="vertical-align:-1px"><rect x="3" y="11" width="18" height="13" rx="3" fill="${col}"/><path d="M7 11V8a5 5 0 0 1 10 0v3" fill="none" stroke="${col}" stroke-width="3"/></svg>`;
const govRow = ([d, n, u, det], i) => `<div class="row" style="gap:12px;padding:11px 0;${i ? 'border-top:1px solid #E3E6EA' : ''}">${logo(d, n[0], 40)}<div style="flex:1;min-width:0"><div class="b" style="font-size:14px">${n}</div><div style="font-size:12px;color:#00794F;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">${lockSm('#00794F')} ${u}</div><div class="s" style="font-size:11px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">${det}</div></div><span style="flex:none;background:${c.tonal};color:${c.primary};border-radius:15px;height:28px;padding:0 11px;display:flex;align-items:center;font-size:12px;font-weight:600">Log in</span></div>`;
const browserTools = `<div style="position:absolute;left:0;right:0;bottom:0;height:78px;background:#fff;border-top:1px solid #E3E6EA;display:flex;justify-content:space-around;padding-top:14px;color:${c.text2};font-size:20px"><span>${ic.back(c.text2)}</span><span style="transform:scaleX(-1)">${ic.back(c.text2)}</span><span>${ic.house(c.text2).replace('width="25" height="25"', 'width="21" height="21"')}</span><span><svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="${c.text2}" stroke-width="1.8" stroke-linecap="round"><path d="M20 12a8 8 0 1 1-2.3-5.6"/><path d="M20 4v5h-5"/></svg></span><span><svg width="26" height="26" viewBox="0 0 24 24" fill="none" stroke="${c.text}" stroke-width="1.6" stroke-linecap="round"><circle cx="12" cy="12" r="10"/><path d="m8.5 8.5 7 7M15.5 8.5l-7 7"/></svg></span></div>`;
const browserStart = phone('Secure Browser', `<div style="padding:6px 16px 0">
  <div class="row" style="gap:8px"><div style="flex:1;min-width:0">${wordmark(c, 15)}</div><div style="flex:none;width:36px;height:36px;border-radius:50%;background:#fff;border:1px solid #E3E6EA;display:flex;align-items:center;justify-content:center">${ic.x(c.text)}</div></div>
  <div style="font-size:30px;font-weight:700;margin:14px 0 2px">Secure Browser</div><div class="s" style="font-size:13px;margin-bottom:16px">Government sign-in only. Nothing is saved.</div>
  <div style="background:${c.card};border-radius:26px;height:50px;display:flex;align-items:center;gap:10px;padding:0 16px;color:${c.text2};font-size:14px">${ic.search(c.text2)}<span style="flex:1;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">Search or enter address</span></div>
  <div style="padding:20px 0 100px"><div style="font-weight:600;font-size:16px;margin-bottom:10px">Government sign-in</div>
  <div style="display:flex;gap:8px;overflow:hidden;margin:0 -16px 12px 0">${countryChips}</div>
  <div style="background:${c.card};border-radius:14px;padding:0 14px">${govSites.map(govRow).join('')}</div></div></div>${browserTools}`);
const browserPage = phone('Secure Browser: page + blocked link', `<div class="row" style="padding:6px 16px 8px;gap:10px">${logo('digid.nl', 'D', 32)}<div style="flex:1"><div class="b" style="font-size:13px">${lockSm(c.success)} www.digid.nl</div><div class="s" style="font-size:11px">DigiD · Netherlands · private</div></div><span style="width:32px;height:32px;border-radius:50%;background:${c.card};display:flex;align-items:center;justify-content:center">${ic.x(c.text)}</span></div>
  <div style="background:#F3F6FA;height:560px;padding:26px 20px"><div style="font-size:22px;font-weight:700;margin-bottom:6px">Inloggen bij overheid</div><div class="s" style="margin-bottom:18px">Page content from the government site appears here.</div>${cardBox('<div style="height:120px"></div>')}</div>
  <div style="position:absolute;left:14px;right:14px;top:290px;background:rgba(255,255,255,.96);border-radius:18px;padding:14px 16px;box-shadow:0 8px 24px rgba(0,0,0,.12);display:flex;gap:10px;font-size:13px"><span style="flex:none">${ic.warn(c.danger)}</span><span>Blocked: ads.example.com is not a government sign-in site.</span></div>${browserTools}`);

const sheets = [
  ['AUTHENTIC-app-preview.png', sheet('Home, Authenticator, Log in with AUTHENTIC &amp; Verification', [home, auth, approval, lock])],
  ['AUTHENTIC-security-preview.png', sheet('Security &amp; Settings', [devices, settings, profile, log, qr])],
  ['AUTHENTIC-identity-preview.png', sheet('Identity &amp; Document Verification Flow', [select, scan, review, selfie, processing])],
  ['AUTHENTIC-signin-preview.png', sheet('Sign in: email, email code, passkey', [welcome, emailStep, codeStep, passkeyCreate, passkeyUse])],
  ['AUTHENTIC-browser-preview.png', sheet('Secure Browser: government sign-in only', [browserStart, browserPage])],
  ['AUTHENTIC-wallet-preview.png', sheet('EU Digital Identity Wallet', [euWallet, share])],
];

// App Store / landing screenshots: 1320 x 2868 (iPhone 6.9"), headline above a phone that
// runs off the bottom edge. Same mockup screens; sample data only.
const shot = (headline, sub, screen, dark = false) => {
  const bg = dark ? 'linear-gradient(180deg,#2D69B4,#5F92CC 60%,#B4D3EF)' : '#F4F5F7';
  const fg = dark ? '#FFFFFF' : c.text;
  const mark = wordmark(dark ? { ...c, primary: '#FFFFFF' } : c, 15);
  return `<!doctype html><html><head><meta charset="utf-8"><style>${css}
body{padding:0;width:440px;height:956px;overflow:hidden;background:${bg};display:flex;flex-direction:column;align-items:center}
.mk{margin-top:52px}.hl{font-size:31px;font-weight:700;line-height:1.15;text-align:center;color:${fg};margin:22px 30px 10px;letter-spacing:-.3px}
.sl{font-size:15px;line-height:1.4;text-align:center;color:${dark ? 'rgba(255,255,255,.75)' : c.text2};margin:0 40px}
.stage{margin-top:34px;transform:scale(1.18);transform-origin:top center}figcaption{display:none}
.phone{box-shadow:0 30px 70px rgba(0,0,0,${dark ? .45 : .22})}</style></head>
<body><div class="mk">${mark}</div><div class="hl">${headline}</div><div class="sl">${sub}</div><div class="stage">${screen}</div></body></html>`;
};

const shots = [
  ['01-home.png', shot('Your security,<br>at a glance', 'Identity, devices, accounts and activity in one calm overview.', home)],
  ['02-codes.png', shot('Two-step codes,<br>kept on your iPhone', 'Codes are stored in the iOS Keychain and never leave the device.', auth)],
  ['03-approve.png', shot('Log in with<br>one look', 'Scan the QR on the website, check the code, approve with Face ID.', approval, true)],
  ['04-scan.png', shot('Scan to add<br>or to log in', 'One scanner for two-step setup codes and AUTHENTIC login codes.', qr)],
  ['05-devices.png', shot('Every device,<br>under your control', 'See where you are signed in and remove access in one tap.', devices)],
  ['06-identity.png', shot('Verify your<br>identity', 'Scan your passport or ID card. Nothing is marked verified until every check passes.', select, true)],
];

(async () => {
  const b = await chromium.launch();
  if (process.argv[4] === '--marketing') {
    const m = await b.newPage({ viewport: { width: 440, height: 956 }, deviceScaleFactor: 3 });
    for (const [file, html] of shots) {
      const f = path.join(out, file.replace('.png', '.html'));
      fs.writeFileSync(f, html);
      await m.goto('file://' + f);
      await m.waitForTimeout(200);
      await m.screenshot({ path: path.join(out, file) });
      fs.unlinkSync(f);
    }
    await b.close();
    return;
  }
  const p = await b.newPage({ viewport: { width: 1840, height: 1000 }, deviceScaleFactor: 2 });
  for (const [file, html] of sheets) {
    const f = path.join(out, file.replace('.png', '.html'));
    fs.writeFileSync(f, html);
    await p.goto('file://' + f);
    await p.waitForTimeout(300);
    await p.screenshot({ path: path.join(out, file), fullPage: true });
  }
  await b.close();
})();
