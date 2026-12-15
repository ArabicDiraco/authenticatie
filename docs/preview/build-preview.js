// Renders a browser mockup of the AUTHENTIC iOS screens (white minimal redesign) from the app's
// design tokens and layouts. It is a mockup, not a screenshot: the app has not been built in Xcode here.
// Usage: node build-preview.js <repo> <outdir>
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');

const repo = process.argv[2];
const out = process.argv[3];

// Tokens: Authenticatie/DesignSystem/DesignSystem.swift
const L = {
  bg: '#FFFFFF', surface: '#FFFFFF', muted: '#F4F5F7', sep: '#E9EBEF', text: '#171717', text2: '#858B95',
  primary: '#112E40', onPrimary: '#FFFFFF', accent: '#271F70', success: '#00C985', successText: '#00794F',
  successSoft: '#E5F9F1', danger: '#D92D4A', dangerSoft: '#FCEBEE',
};
const D = {
  bg: '#0B0D10', surface: '#16191D', muted: '#1F2328', sep: '#2A2F35', text: '#F4F5F7', text2: '#8F96A0',
  primary: '#E9EEF2', onPrimary: '#112E40', accent: '#AFA8F5', success: '#00C985', successText: '#3BE0A6',
  successSoft: '#0F2A21', danger: '#FF5C72', dangerSoft: '#3A1820',
};

const wordmark = (c, h) => {
  const svg = fs.readFileSync(path.join(repo, 'brand/wordmark/Wordmark-Indigo.svg'), 'utf8')
    .replace(/fill="#[0-9A-Fa-f]{6}"/g, `fill="${c.text}"`)
    .replace(/width="[^"]+" height="[^"]+"/, `height="${h}" style="display:block"`);
  return `<div class="row" style="gap:${h * 0.25}px">${svg}${ic.seal(c.success, h * 1.05)}</div>`;
};

const ic = {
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

// iOS 26 Liquid Glass tab bar: a floating capsule over the content, the selected tab in a soft pill.
const tabs = (c, active) => {
  const items = [['Home', ic.house], ['Authenticator', ic.shield], ['Approvals', ic.approve], ['Devices', ic.phone], ['Profile', ic.person]];
  const dark = c.bg !== '#FFFFFF';
  return `<div class="fade" style="background:linear-gradient(to bottom, transparent, ${c.bg} 70%)"></div>
  <div class="glassbar" style="background:${dark ? 'rgba(38,41,46,.62)' : 'rgba(255,255,255,.62)'};border:1px solid ${dark ? 'rgba(255,255,255,.10)' : 'rgba(255,255,255,.9)'};box-shadow:0 8px 30px rgba(0,0,0,${dark ? .5 : .12}), inset 0 1px 0 ${dark ? 'rgba(255,255,255,.08)' : 'rgba(255,255,255,.95)'}">${items.map(([n, f]) => {
    const on = n === active, col = on ? c.text : c.text2;
    return `<div class="gtab" style="color:${col};${on ? `background:${dark ? 'rgba(255,255,255,.12)' : 'rgba(0,0,0,.06)'}` : ''}">${f(col).replace(/width="25" height="25"/, 'width="23" height="23"')}<span>${n}</span></div>`;
  }).join('')}</div>`;
};

const phone = (label, c, inner, active) =>
  `<figure><div class="phone" style="background:${c.bg}">${status(c)}<div class="scroll">${inner}</div>${active ? tabs(c, active) : ''}<div class="home" style="background:${c.text}"></div></div><figcaption>${label}</figcaption></figure>`;

const card = (c, inner, pad = '0 16px') => `<div class="card" style="background:${c.surface};border:1px solid ${c.sep};padding:${pad}">${inner}</div>`;
const tile = (c, svg, tone = 'neutral', s = 36) => {
  const bg = { neutral: c.muted, success: c.successSoft, danger: c.dangerSoft }[tone];
  return `<div class="tile" style="width:${s}px;height:${s}px;background:${bg}">${svg}</div>`;
};
const row = (c, t, title, sub, trailing = '', last = false) =>
  `<div class="irow" style="${last ? '' : `border-bottom:1px solid ${c.sep}`}">${t}<div style="flex:1;min-width:0"><div class="it" style="color:${c.text}">${title}</div>${sub ? `<div class="is" style="color:${c.text2}">${sub}</div>` : ''}</div>${trailing}</div>`;
const header = (c, title, action) => `<div class="shead"><span style="color:${c.text}">${title}</span>${action ? `<span style="color:${c.accent}">${action}</span>` : ''}</div>`;
const pillTag = (c, text, kind = 'secure') => {
  const [bg, fg] = kind === 'secure' ? [c.successSoft, c.successText] : [c.muted, c.text2];
  return `<span class="tag" style="background:${bg};color:${fg}">${text}</span>`;
};
const mono = (c, ch, s = 44) => `<div class="mono" style="width:${s}px;height:${s}px;font-size:${s * 0.45}px;background:${c.muted};color:${c.text}">${ch}</div>`;
const ring = (c, rem, period = 30, s = 34) => {
  const r = s / 2 - 2, C = 2 * Math.PI * r, warn = rem <= 5;
  return `<div class="ring" style="width:${s}px;height:${s}px"><svg width="${s}" height="${s}"><circle cx="${s / 2}" cy="${s / 2}" r="${r}" fill="none" stroke="${c.sep}" stroke-width="3"/><circle cx="${s / 2}" cy="${s / 2}" r="${r}" fill="none" stroke="${warn ? c.danger : c.text}" stroke-width="3" stroke-linecap="round" stroke-dasharray="${C}" stroke-dashoffset="${C * (1 - rem / period)}" transform="rotate(-90 ${s / 2} ${s / 2})"/></svg><span style="font-size:${s * 0.32}px;color:${warn ? c.danger : c.text2}">${rem}</span></div>`;
};
const button = (c, text, style = 'primary') => {
  const [bg, fg] = style === 'primary' ? [c.primary, c.onPrimary] : [c.muted, c.text];
  return `<div class="btn" style="background:${bg};color:${fg}">${text}</div>`;
};

// --- Screens --------------------------------------------------------------

const homeScreen = c => phone('Home', c, `
  <div class="pad">
    <div style="margin-top:10px">${wordmark(c, 16)}</div>
    <div class="lt" style="color:${c.text};margin-top:18px">Good morning</div>
    <div style="color:${c.text2};font-size:15px;margin-top:3px">sam@example.com</div>
    <div style="margin-top:20px">${card(c, `
      <div class="row" style="gap:14px"><div class="ring" style="width:56px;height:56px"><svg width="56" height="56"><circle cx="28" cy="28" r="25" fill="none" stroke="${c.sep}" stroke-width="6"/><circle cx="28" cy="28" r="25" fill="none" stroke="${c.success}" stroke-width="6" stroke-linecap="round" stroke-dasharray="157" stroke-dashoffset="${157 * (1 - 4 / 5)}" transform="rotate(-90 28 28)"/></svg><span style="font-size:13px;font-weight:600;color:${c.text}">4/5</span></div>
      <div><div style="font-size:17px;font-weight:600;color:${c.text}">Security checklist</div><div style="font-size:13px;color:${c.text2}">1 step left</div></div></div>
      <div style="margin-top:12px">${[['Email verified', 'sam@example.com', 1], ['Device passcode set', 'Required for Face ID and app lock', 1], ['App lock on', 'Face ID or passcode opens AUTHENTIC', 1], ['Two-step codes', '3 accounts, stored on this device only', 1], ['Identity verification', 'Not started · in Profile', 0]]
        .map(([t, d, ok]) => `<div class="row" style="gap:10px;align-items:flex-start;margin-top:7px">${ok ? ic.checkCircle(c.success) : ic.circle(c.text2)}<div><div style="font-size:14px;font-weight:500;color:${c.text}">${t}</div><div style="font-size:12px;color:${c.text2}">${d}</div></div></div>`).join('')}</div>`, '16px')}</div>
    ${header(c, 'Connected accounts', 'See all')}
    <div class="row" style="gap:14px">${['Arabic Diraco', 'GitHub', 'Mail'].map(n => `<div style="width:66px;text-align:center">${mono(c, n[0], 52)}<div style="font-size:12px;font-weight:500;color:${c.text};margin-top:6px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">${n}</div></div>`).join('')}</div>
    ${header(c, 'Recent activity', 'See all')}
    ${card(c, row(c, tile(c, ic.key(c.text)), 'Signed in', '2 minutes ago · this device') + row(c, tile(c, ic.phone(c.text, 17)), 'Device removed', 'Yesterday · 203.0.113.20', '', true))}
  </div>`, 'Home');

const codes = [['Arabic Diraco', 'sam@example.com', '482 913', 21], ['GitHub', 'sam-dev', '730 245', 21], ['Mail', 'sam@example.com', '096 117', 4]];
const authScreen = (c, label) => phone(label, c, `
  <div class="pad">
    <div class="row" style="justify-content:space-between;height:44px"><span style="color:${c.accent};font-size:17px">Edit</span>${ic.plus(c.accent)}</div>
    <div class="lt" style="color:${c.text}">Authenticator</div>
    <div class="search" style="background:${c.muted};color:${c.text2}">${ic.search(c.text2)} Search accounts</div>
    ${codes.map(([n, e, code, rem]) => `<div style="margin-top:12px">${card(c, `
      <div class="row" style="gap:12px">${mono(c, n[0])}<div style="flex:1"><div style="font-size:17px;font-weight:600;color:${c.text}">${n}</div><div style="font-size:13px;color:${c.text2}">${e}</div></div><div class="round" style="background:${c.muted}">${ic.copy(c.text)}</div></div>
      <div class="row" style="justify-content:space-between;margin-top:10px"><div class="code" style="color:${rem <= 5 ? c.danger : c.text}">${code}</div>${ring(c, rem)}</div>`, '16px')}</div>`).join('')}
    <div style="margin-top:14px">${button(c, `${ic.plus(c.text, 16)} Add account`, 'secondary')}</div>
  </div>`, 'Authenticator');

const devicesScreen = c => phone('Devices', c, `
  <div class="pad">
    <div style="height:44px"></div>
    <div class="lt" style="color:${c.text}">Devices</div>
    <div style="font-size:15px;color:${c.text2};margin-top:8px">These devices are signed in to your AUTHENTIC account. If you don't recognise one, remove it.</div>
    ${[['iPhone · iOS 17.2', 'This device', true, '15 Dec 2026 at 09:12', 'now', '203.0.113.20'], ['iPad · iOS 17.1', 'Last active 3 days ago', false, '2 Dec 2026 at 18:40', '3 days ago', '198.51.100.7']]
      .map(([n, s, cur, si, la, ip]) => `<div style="margin-top:14px">${card(c, `
        ${row(c, tile(c, ic.phone(c.text, 17)), n, s, cur ? pillTag(c, 'Current') : '', true)}
        ${[['Signed in', si], ['Last active', la], ['IP address', ip]].map(([k, v]) => `<div class="row" style="justify-content:space-between;font-size:13px;margin-top:4px"><span style="color:${c.text2}">${k}</span><span style="color:${c.text}">${v}</span></div>`).join('')}
        <div style="margin-top:12px">${button(c, cur ? 'Sign out this device' : 'Remove device', 'secondary')}</div>`, '4px 16px 16px')}</div>`).join('')}
  </div>`, 'Devices');

const profileScreen = c => phone('Profile', c, `
  <div class="pad">
    <div style="height:44px"></div>
    <div class="lt" style="color:${c.text}">Profile</div>
    <div class="row" style="gap:14px;margin-top:16px"><div class="mono" style="width:60px;height:60px;border-radius:30px;font-size:24px;background:${c.muted};color:${c.text}">S</div>
      <div><div style="font-size:17px;font-weight:600;color:${c.text}">sam@example.com</div><div style="margin-top:4px">${pillTag(c, `${ic.check(c.successText, 11)} Email verified`)}</div></div></div>
    ${header(c, 'Verification')}
    ${card(c, row(c, tile(c, ic.mail(c.successText), 'success'), 'Email address', 'Verified with a one-time code', ic.checkCircle(c.success)) + row(c, tile(c, ic.idcard(c.text)), 'Identity document', 'Passport or ID card check', `<span class="row" style="gap:8px">${pillTag(c, 'Not verified', 'neutral')}${ic.chevron(c.text2)}</span>`, true))}
    ${header(c, 'Security')}
    ${card(c, row(c, tile(c, ic.faceid(c.text)), 'Face ID / passcode lock', 'Ask every time AUTHENTIC opens', `<div class="toggle" style="background:${c.success}"><i></i></div>`) + row(c, tile(c, ic.list(c.text)), 'Security log', 'Sign-ins, removed devices and alerts', ic.chevron(c.text2)) + row(c, tile(c, ic.key(c.text)), 'Code storage', 'On this device only, in the iOS Keychain', '', true))}
    <div style="margin-top:20px">${button(c, 'Sign out', 'secondary')}</div>
  </div>`, 'Profile');

const logScreen = c => phone('Security log', c, `
  <div class="navbar"><span class="row" style="gap:6px;color:${c.accent};font-size:17px">${ic.back(c.accent)} Profile</span><span style="font-size:17px;font-weight:600;color:${c.text}">Security log</span><span style="width:60px"></span></div>
  <div class="pad">
    <div class="row" style="gap:8px;margin-top:6px">${['All', 'Sign-ins', 'Devices', 'Alerts'].map((t, i) => `<span class="chip" style="background:${i ? c.muted : c.primary};color:${i ? c.text : c.onPrimary}">${t}</span>`).join('')}</div>
    <div style="margin-top:16px">${card(c, [
      [ic.key(c.text), 'n', 'Signed in', '2 minutes ago · this device'],
      [ic.phone(c.text, 17), 'n', 'Device removed', 'Yesterday · 203.0.113.20'],
      [ic.logout(c.text), 'n', 'Signed out', '3 days ago · 198.51.100.7'],
      [ic.warn(c.danger), 'danger', 'Suspicious session ended', '5 days ago · 192.0.2.44'],
      [ic.key(c.text), 'n', 'Signed in', '12 days ago · 203.0.113.20'],
    ].map(([i, t, a, b], k, all) => row(c, tile(c, i, t === 'danger' ? 'danger' : 'neutral'), a, b, '', k === all.length - 1)).join(''))}</div>
  </div>`, 'Profile');

const approvalsScreen = c => phone('Approvals (no service yet)', c, `
  <div class="pad col" style="height:100%;align-items:center;text-align:center">
    <div style="height:44px"></div>
    <div class="lt" style="color:${c.text};align-self:flex-start">Approvals</div>
    <div style="flex:1"></div>
    ${tile(c, ic.approve(c.text), 'neutral', 64)}
    <div style="font-size:22px;font-weight:600;color:${c.text};margin-top:16px">No requests</div>
    <div style="font-size:15px;color:${c.text2};margin-top:10px;line-height:1.4">When you sign in to Arabic Diraco or approve a payment, the request will appear here. You'll see exactly what you approve — for payments the amount, currency and recipient — and confirm with Face ID.</div>
    <div style="margin-top:14px">${pillTag(c, 'Not available yet', 'neutral')}</div>
    <div style="flex:1.6"></div>
  </div>`, 'Approvals');

const emailScreen = c => phone('Sign in', c, `
  <div class="pad col" style="height:100%">
    <div style="margin-top:16px">${wordmark(c, 18)}</div>
    <div class="lt" style="color:${c.text};margin-top:32px">Let’s verify your email</div>
    <div style="margin-top:28px;font-size:13px;font-weight:500;color:${c.text2}">Your email</div>
    <div class="field" style="background:${c.surface};border:1.5px solid ${c.accent};color:${c.text}">sam@example.com<span class="caret" style="background:${c.accent}"></span></div>
    <div style="flex:1"></div>
    ${button(c, 'Continue')}
    <div style="height:40px"></div>
  </div>`);

const notes = `<ul class="notes">
<li><b>Mockup</b> drawn in a browser from the app's design tokens and layouts, not a screenshot: the app has not been built in Xcode here. SF Pro and SF Symbols are approximated.</li>
<li>Names, codes, devices and log entries are sample data for the picture. In the app, Home, Devices and the Security log show real data from the AUTHENTIC server, and the checklist counts only checks that are really true.</li>
<li>Tab bar: iOS 26 Liquid Glass — floating capsule that shrinks while scrolling (built with Xcode 26). iOS 17–18 show the classic bar.</li>
<li>Approvals shows an empty state on purpose: approving needs the signed-approval service (push + Secure Enclave key, bound to amount, currency and recipient), which isn't built yet.</li></ul>`;

const html = `<!doctype html><html><head><meta charset="utf-8"><style>
@font-face{font-family:Inter;src:local('Inter')}
*{box-sizing:border-box;margin:0}
body{font-family:Inter,-apple-system,'Segoe UI',Roboto,Helvetica,Arial,sans-serif;background:#F4F5F7;padding:36px 40px;color:#171717}
h1{display:flex;align-items:center;gap:14px;font-size:20px;font-weight:600}h1 span{color:#858B95;font-weight:500}
.notes{margin:14px 0 26px 18px;color:#5b616b;font-size:13.5px;line-height:1.5;max-width:1500px}
.grid{display:grid;grid-template-columns:repeat(4,390px);gap:34px 30px}
figure{display:flex;flex-direction:column;align-items:center;gap:12px}figcaption{font-size:14px;font-weight:600;color:#3a3f46}
.phone{position:relative;width:390px;height:844px;border-radius:52px;overflow:hidden;box-shadow:0 0 0 10px #101214,0 20px 50px rgba(0,0,0,.18)}
.status{height:50px;display:flex;justify-content:space-between;align-items:center;padding:6px 34px 0;font-weight:600;font-size:16px}
.scroll{position:absolute;top:50px;left:0;right:0;bottom:0;overflow:hidden}
.home{position:absolute;bottom:8px;left:50%;transform:translateX(-50%);width:134px;height:5px;border-radius:3px}
.fade{position:absolute;left:0;right:0;bottom:0;height:120px;pointer-events:none}
.glassbar{position:absolute;left:14px;right:14px;bottom:24px;height:64px;border-radius:32px;display:flex;align-items:center;justify-content:space-between;padding:0 6px;backdrop-filter:blur(18px) saturate(180%);-webkit-backdrop-filter:blur(18px) saturate(180%)}
.gtab{flex:1;height:54px;border-radius:27px;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:2px;font-size:10px;font-weight:600}
.row{display:flex;align-items:center}.col{display:flex;flex-direction:column}.pad{padding:0 16px}
.lt{font-size:30px;font-weight:700;letter-spacing:-.4px}
.card{border-radius:20px;box-shadow:0 2px 10px rgba(0,0,0,.03)}
.tile{border-radius:30%;display:flex;align-items:center;justify-content:center;flex-shrink:0}
.mono{border-radius:30%;display:flex;align-items:center;justify-content:center;font-weight:600;flex-shrink:0}
.irow{display:flex;align-items:center;gap:12px;padding:12px 0}.it{font-size:15px;font-weight:600}.is{font-size:13px;margin-top:2px}
.shead{display:flex;justify-content:space-between;font-size:17px;font-weight:600;margin:24px 0 12px}.shead span+span{font-size:13px}
.tag{display:inline-flex;gap:4px;align-items:center;font-size:12px;font-weight:500;padding:5px 10px;border-radius:20px;white-space:nowrap}
.ring{position:relative;flex-shrink:0}.ring span{position:absolute;inset:0;display:flex;align-items:center;justify-content:center;font-weight:500;font-variant-numeric:tabular-nums}
.code{font-size:36px;font-weight:600;font-variant-numeric:tabular-nums;letter-spacing:.5px}
.round{width:40px;height:40px;border-radius:20px;display:flex;align-items:center;justify-content:center}
.search{height:44px;border-radius:12px;display:flex;align-items:center;gap:8px;padding:0 12px;font-size:17px;margin-top:12px}
.btn{height:54px;border-radius:14px;display:flex;align-items:center;justify-content:center;gap:8px;font-size:17px;font-weight:600;width:100%}
.chip{height:34px;padding:0 16px;border-radius:17px;display:inline-flex;align-items:center;font-size:13px;font-weight:600}
.toggle{width:51px;height:31px;border-radius:16px;position:relative;flex-shrink:0}.toggle i{position:absolute;right:2px;top:2px;width:27px;height:27px;border-radius:50%;background:#fff;box-shadow:0 2px 4px rgba(0,0,0,.2)}
.navbar{height:44px;display:flex;align-items:center;justify-content:space-between;padding:0 12px}
.field{margin-top:8px;height:56px;border-radius:14px;display:flex;align-items:center;padding:0 16px;font-size:17px}.caret{width:2px;height:22px;margin-left:1px}
</style></head><body>
<h1>${wordmark(L, 20)} <span>iOS app — white minimal redesign (mockup)</span></h1>
${notes}
<div class="grid">${homeScreen(L)}${authScreen(L, 'Authenticator')}${devicesScreen(L)}${profileScreen(L)}${logScreen(L)}${approvalsScreen(L)}${authScreen(D, 'Authenticator · dark mode')}${emailScreen(L)}</div>
</body></html>`;

fs.writeFileSync(path.join(out, 'preview.html'), html);

// --- Identity verification flow ------------------------------------------

const navTitle = (c, left, title) => `<div class="navbar"><span class="row" style="gap:6px;color:${c.accent};font-size:17px">${left}</span><span style="font-size:17px;font-weight:600;color:${c.text}">${title}</span><span style="width:60px"></span></div>`;
const num = (c, n, on = true) => `<div class="mono" style="width:28px;height:28px;border-radius:14px;font-size:13px;background:${c.muted};color:${on ? c.text : c.text2}">${n}</div>`;
const warnBox = (c, t) => `<div style="display:flex;gap:8px;padding:10px 12px;border-radius:14px;background:#FFF4E0;color:#B86E00;font-size:13px;margin-top:10px">⚠︎ <span>${t}</span></div>`;

const idIntro = c => phone('1 · Intro (from Profile)', c, `
  ${navTitle(c, `${ic.back(c.accent)} Profile`, 'Identity verification')}
  <div class="pad">
    <div style="font-size:28px;font-weight:700;color:${c.text};margin-top:10px">Verify your identity</div>
    <div style="font-size:15px;color:${c.text2};margin-top:6px">Arabic Diraco needs to know it's really you before some services can be used. It takes a few minutes.</div>
    <div style="margin-top:18px">${card(c, [
      ['1', 'Choose your document', 'Passport, ID card or residence permit', 1],
      ['2', 'Scan the document', 'The machine-readable lines are read on this device', 1],
      ['3', 'Check your details', 'You confirm what was read', 1],
      ['4', 'Selfie and liveness check', 'Not available yet', 0],
      ['5', 'Review by AUTHENTIC', "You'll see the result here", 1],
    ].map(([n, t, d, on], i, a) => row(c, num(c, n, on), `<span style="color:${on ? c.text : c.text2}">${t}</span>`, d, '', i === a.length - 1)).join(''))}</div>
    <div class="row" style="gap:8px;margin-top:16px;font-size:13px;color:${c.text2}">${ic.shield(c.text2).replace(/25/g, '16')} Camera images are processed on your device and are not stored or uploaded.</div>
    <div style="margin-top:18px">${button(c, 'Start')}</div>
  </div>`);

const idChoose = c => phone('2 · Choose document', c, `
  ${navTitle(c, 'Cancel', '')}
  <div class="pad">
    <div style="font-size:28px;font-weight:700;color:${c.text};margin-top:6px">Choose your document</div>
    <div style="font-size:15px;color:${c.text2};margin-top:6px">Use a valid document in your own name.</div>
    <div style="margin-top:16px">${card(c, [
      ['Passport', 'Any country', 1], ['UAE Emirates ID', 'Card issued in the UAE', 1], ['European ID card', 'National ID card from an EU/EEA country', 1],
      ['Driving licence', "Can't be read automatically yet", 0], ['Residence permit', 'Residence card with a machine-readable zone', 1],
    ].map(([t, d, on], i, a) => `<div style="opacity:${on ? 1 : .6}">${row(c, tile(c, ic.idcard(c.text)), t, d, on ? ic.chevron(c.text2) : pillTag(c, 'Not supported yet', 'neutral'), i === a.length - 1)}</div>`).join(''))}</div>
  </div>`);

const idScan = c => phone('3 · Scan (live, on device)', { ...c, bg: '#1b1d20', text: '#fff' }, `
  <div style="position:absolute;inset:0;background:radial-gradient(ellipse at 50% 40%,#3a3d42,#121315)"></div>
  <div class="navbar" style="position:relative"><span class="row" style="gap:6px;color:#fff;font-size:17px">${ic.back('#fff')} Back</span><span style="font-size:17px;font-weight:600;color:#fff">Passport</span><span style="width:60px"></span></div>
  <div style="position:absolute;left:34px;right:34px;top:170px;height:300px;border-radius:14px;background:#e9e4d6;box-shadow:0 10px 30px rgba(0,0,0,.4);transform:rotate(-1.5deg);padding:16px;font-family:'Courier New',monospace;color:#2b2b2b">
    <div style="display:flex;gap:12px"><div style="width:84px;height:104px;background:#cfc7b3;border-radius:6px"></div><div style="font-size:11px;line-height:1.7;font-family:Inter">UTOPIA · PASSPORT<br>Surname: SPECIMEN<br>Given names: TEST PERSON<br>Date of birth: 15 JAN 1990</div></div>
    <div style="position:absolute;bottom:18px;left:12px;right:12px;font-size:10.3px;letter-spacing:.2px;line-height:1.55">P&lt;UTOSPECIMEN&lt;&lt;TEST&lt;PERSON&lt;&lt;&lt;&lt;&lt;&lt;&lt;&lt;&lt;&lt;&lt;&lt;&lt;&lt;&lt;&lt;&lt;&lt;<br>X123456785UTO9001158F3412318&lt;&lt;&lt;&lt;&lt;&lt;&lt;&lt;&lt;&lt;&lt;&lt;&lt;&lt;08</div>
  </div>
  <div style="position:absolute;left:24px;right:24px;top:405px;height:90px;border:2px dashed rgba(255,255,255,.9);border-radius:14px"></div>
  <div style="position:absolute;left:16px;right:16px;bottom:40px;background:#fff;border-radius:20px;padding:16px;text-align:center">
    <div style="font-size:15px;font-weight:500;color:${L.text}">Open the photo page and scan the two lines of letters and &lt;&lt;&lt; at the bottom.</div>
    <div style="font-size:13px;color:${c.text2};margin-top:6px">Hold steady in good light, without glare.</div>
    <div style="font-size:13px;font-weight:600;color:${c.accent};margin-top:8px">Type the lines instead</div>
  </div>`);

const idReview = (c, expired) => phone(expired ? '4b · Review — problems block submitting' : '4 · Check your details', c, `
  ${navTitle(c, `${ic.back(c.accent)} Back`, '')}
  <div class="pad">
    <div style="font-size:28px;font-weight:700;color:${c.text}">Check your details</div>
    <div style="font-size:15px;color:${c.text2};margin-top:6px">Compare these with your document. If anything is wrong, scan again.</div>
    ${expired ? warnBox(c, 'This document expired on 15 April 2012. Use a valid document.') : ''}
    <div style="margin-top:12px">${card(c, [['Surname', expired ? 'ERIKSSON' : 'SPECIMEN'], ['Given names', expired ? 'ANNA MARIA' : 'TEST PERSON'], ['Document number', expired ? 'L898902C3' : 'X12345678'], ['Nationality', 'UTO'], ['Date of birth', expired ? '12 August 1974' : '15 January 1990'], ['Sex', 'Female'], ['Expiry date', expired ? '15 April 2012' : '31 December 2034'], ['Issued by', 'UTO']]
      .map(([k, v], i, a) => `<div class="row" style="justify-content:space-between;padding:9px 0;${i < a.length - 1 ? `border-bottom:1px solid ${c.sep}` : ''}"><span style="font-size:13px;color:${c.text2}">${k}</span><span style="font-size:15px;font-weight:500;color:${c.text}">${v}</span></div>`).join(''))}</div>
    ${expired ? '' : `<div style="margin-top:12px;padding:12px;border-radius:14px;background:${c.muted};font-size:12px;color:${c.text2};line-height:1.45"><b style="color:${c.text}">What happens next</b><br>Submitting starts a review of your identity. It does not verify you yet. For now only the document type is sent; the details above stay on this device and are discarded.</div>`}
    <div class="row" style="gap:12px;margin-top:12px;opacity:${expired ? .45 : 1}"><div class="cb" style="width:22px;height:22px;border-radius:6px;display:flex;align-items:center;justify-content:center;background:${expired ? c.surface : c.accent};border:1.5px solid ${expired ? c.sep : c.accent}">${expired ? '' : ic.check('#fff', 12)}</div><span style="font-size:13px;color:${c.text}">These details match my document, and it's mine.</span></div>
    <div style="margin-top:12px;opacity:${expired ? .4 : 1}">${button(c, 'Submit for review')}</div>
    <div style="margin-top:8px">${button(c, 'Scan again', 'secondary')}</div>
  </div>`);

const idStatus = c => phone('5 · Submitted (status from server)', c, `
  ${navTitle(c, `${ic.back(c.accent)} Profile`, 'Identity verification')}
  <div class="pad"><div style="margin-top:10px">${card(c, `
    <div class="row" style="justify-content:space-between;align-items:flex-start"><div><div style="font-size:22px;font-weight:600;color:${c.text}">Submitted</div><div style="font-size:13px;color:${c.text2}">Passport</div></div>${pillTag(c, 'Pending', 'neutral')}</div>
    <div style="font-size:15px;color:${c.text2};margin-top:10px">Your verification is waiting for document processing. Your identity is not verified yet.</div>
    <div style="margin-top:10px">${['Document is genuine', 'Details are consistent', 'Liveness check', 'Face matches the document'].map((t, i) => `<div class="row" style="gap:10px;padding:10px 0;${i < 3 ? `border-bottom:1px solid ${c.sep}` : ''}">${ic.circle(c.text2)}<span style="flex:1;font-size:15px;color:${c.text}">${t}</span><span style="font-size:13px;color:${c.text2}">Pending</span></div>`).join('')}</div>
    <div style="font-size:12px;color:${c.text2};margin-top:8px">Started 15 Dec 2026 at 10:41</div>`, '16px')}</div></div>`);

const idHtml = html.replace(/<h1>[\s\S]*<\/body>/, `<h1>${wordmark(L, 20)} <span>Identity verification flow (mockup)</span></h1>
<ul class="notes"><li>Mockup from the app's tokens and layouts, not a screenshot (no Xcode build yet). Document data shown is the synthetic "Utopia" specimen used in the tests.</li>
<li>Selfie/liveness is shown as "not available yet": it needs a licensed vendor. Nothing in the app can show "Verified" unless the server reports it with all four checks passed.</li></ul>
<div class="grid">${idIntro(L)}${idChoose(L)}${idScan(L)}${idReview(L, false)}${idReview(L, true)}${idStatus(L)}</div></body>`);
fs.writeFileSync(path.join(out, 'identity.html'), idHtml);

(async () => {
  const b = await chromium.launch();
  const p = await b.newPage({ viewport: { width: 1780, height: 1000 }, deviceScaleFactor: 2 });
  await p.goto('file://' + path.join(out, 'preview.html'));
  await p.waitForTimeout(300);
  await p.screenshot({ path: path.join(out, 'AUTHENTIC-app-preview.png'), fullPage: true });
  await p.goto('file://' + path.join(out, 'identity.html'));
  await p.waitForTimeout(300);
  await p.screenshot({ path: path.join(out, 'AUTHENTIC-identity-preview.png'), fullPage: true });
  await b.close();
})();
