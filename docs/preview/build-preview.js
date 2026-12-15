// Renders a browser mockup of the AUTHENTIC iOS screens from the app's design tokens.
// Usage: node build.js <repo> <outdir>
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');

const repo = process.argv[2];
const out = process.argv[3];
const wm = (variant, h) => fs.readFileSync(path.join(repo, `brand/wordmark/Wordmark-${variant}.svg`), 'utf8')
  .replace(/width="[^"]+" height="[^"]+"/, `height="${h}" style="display:block"`);

const T = {
  indigo: '#271F70', green: '#00F28A', darkIndigo: '#17134D', bg: '#F6F7FC', surface: '#FFFFFF',
  muted: '#F6F7FC', sep: '#E5E5F0', text: '#17134D', text2: '#8585A0', danger: '#D92D4A',
};
const D = { bg: '#0C0A2B', surface: '#17134D', muted: '#221C5E', sep: '#2E2774', text: '#FFFFFF', text2: '#A3A3C2', interactive: '#00F28A', danger: '#FF5C72' };

const icon = {
  back: c => `<svg width="12" height="20" viewBox="0 0 12 20"><path d="M10 2 2 10l8 8" fill="none" stroke="${c}" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/></svg>`,
  gear: c => `<svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="1.8"><circle cx="12" cy="12" r="3.2"/><path d="M19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1.1-1.5 1.7 1.7 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.5-1.1 1.7 1.7 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.8.3H9a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.8V9a1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z"/></svg>`,
  plus: c => `<svg width="22" height="22" viewBox="0 0 22 22"><path d="M11 3v16M3 11h16" stroke="${c}" stroke-width="2.2" stroke-linecap="round"/></svg>`,
  arrow: c => `<svg width="18" height="18" viewBox="0 0 18 18"><path d="M5 13 13 5M6.5 5H13v6.5" fill="none" stroke="${c}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/></svg>`,
  check: (c, s = 12) => `<svg width="${s}" height="${s}" viewBox="0 0 24 24"><path d="M4 12.5 9.5 18 20 6.5" fill="none" stroke="${c}" stroke-width="3.4" stroke-linecap="round" stroke-linejoin="round"/></svg>`,
  faceid: c => `<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="2" stroke-linecap="round"><path d="M3 8V5a2 2 0 0 1 2-2h3M16 3h3a2 2 0 0 1 2 2v3M21 16v3a2 2 0 0 1-2 2h-3M8 21H5a2 2 0 0 1-2-2v-3M9 9v1.5M15 9v1.5M12 9v4.5h-1M9 16.5s1 1 3 1 3-1 3-1"/></svg>`,
};

const status = (c) => `<div class="status" style="color:${c}"><span>9:41</span><span class="sicons">
  <svg width="18" height="11" viewBox="0 0 18 11" fill="${c}"><rect x="0" y="7" width="3" height="4" rx="1"/><rect x="5" y="5" width="3" height="6" rx="1"/><rect x="10" y="2.5" width="3" height="8.5" rx="1"/><rect x="15" y="0" width="3" height="11" rx="1"/></svg>
  <svg width="25" height="12" viewBox="0 0 25 12"><rect x="0.5" y="0.5" width="21" height="11" rx="3.5" fill="none" stroke="${c}" opacity=".4"/><rect x="2" y="2" width="18" height="8" rx="2" fill="${c}"/><rect x="23" y="4" width="1.5" height="4" rx=".75" fill="${c}" opacity=".4"/></svg></span></div>`;
const home = c => `<div class="home" style="background:${c}"></div>`;

function phone(label, bg, inner, dark = false) {
  return `<figure><div class="phone" style="background:${bg}">${status(dark ? '#fff' : T.text)}${inner}${home(dark ? '#fff' : T.text)}</div><figcaption>${label}</figcaption></figure>`;
}

const pill = (text, opts = {}) => `<div class="pill" style="background:${opts.bg || T.green};color:${opts.fg || T.darkIndigo};opacity:${opts.disabled ? .45 : 1}">${opts.icon || ''}${text}</div>`;

// --- Screens ---------------------------------------------------------------

const splash = phone('1 · Splash', T.indigo, `
  <div class="center col" style="gap:12px">${wm('White', 32)}
    <div style="color:${T.green};font-size:13px;font-weight:500;letter-spacing:1px">Verify. Trust. Secure.</div>
    <div class="dots" style="margin-top:20px"><i></i><i style="opacity:.6"></i><i style="opacity:.25"></i></div>
  </div>`, true);

const emailScreen = phone('2 · Sign in: email', T.bg, `
  <div class="pad col" style="height:100%">
    <div style="margin-top:16px">${wm('Indigo', 20)}</div>
    <div class="title" style="margin-top:32px">Let’s verify your email</div>
    <div style="margin-top:32px;font-size:13px;font-weight:500;color:${T.text2}">Your email</div>
    <div class="field" style="border:1.5px solid ${T.indigo}">sam@example.com<span class="caret"></span></div>
    <div style="flex:1"></div>
    <div class="row" style="gap:12px;margin-bottom:20px">
      <div class="cb" style="background:${T.indigo};border-color:${T.indigo}">${icon.check('#fff')}</div>
      <div style="font-size:13px;color:${T.text}">I prefer email as my primary form of feedback and contact</div>
    </div>
    ${pill('Continue')}
    <div style="height:46px"></div>
  </div>`);

const boxes = (digits, current, colors = {}) => {
  let s = '<div class="boxes">';
  for (let i = 0; i < 6; i++) {
    const d = digits[i];
    if (d !== undefined) s += `<div class="box filled" style="background:${colors.fill || T.indigo};color:#fff;box-shadow:0 4px 8px ${(colors.fill || T.indigo)}40">${d}</div>`;
    else s += `<div class="box" style="background:#fff;${i === current ? `outline:2px solid ${colors.ring || T.indigo};outline-offset:-2px` : `outline:1px solid ${T.sep};outline-offset:-1px`}"></div>`;
  }
  return s + '</div>';
};

const codeScreen = phone('3 · Sign in: code', T.bg, `
  <div class="nav">${icon.back(T.indigo)}</div>
  <div class="pad col" style="height:calc(100% - 100px)">
    <div class="title" style="margin-top:8px">Verify your email</div>
    <div style="margin-top:12px;font-size:15px;color:${T.text2};line-height:1.35">Please check your inbox and enter the 6-digit code we’ve just sent to:</div>
    <div style="margin-top:4px;font-size:17px;font-weight:600;color:${T.text}">sam@example.com</div>
    <div style="margin-top:40px">${boxes(['4', '8', '2'], 3)}</div>
    <div class="col" style="align-items:center;margin-top:44px;gap:4px">
      <div style="font-size:13px;color:${T.text2}">Didn’t receive a code?</div>
      <div style="font-size:15px;font-weight:600;color:${T.text2}">Resend a new code in 18s</div>
    </div>
    <div style="flex:1"></div>
    <div style="text-align:center;font-size:17px;font-weight:600;color:${T.indigo};margin-bottom:20px">Open email</div>
    ${pill('Verify', { disabled: true })}
    <div style="height:46px"></div>
  </div>`);

const verified = phone('4 · Email verified', T.indigo, `
  <div class="col" style="height:100%;align-items:center;padding:0 24px">
    <div style="flex:1"></div>
    <div class="badge"><div class="halo"></div><div class="disc">${icon.check(T.darkIndigo, 72)}</div></div>
    <div style="margin-top:48px;font-size:22px;font-weight:600;color:#fff">Email verified</div>
    <div style="margin-top:8px;font-size:13px;color:rgba(255,255,255,.75)">Your email address has been verified successfully</div>
    <div style="flex:2"></div>
    ${pill('Continue')}
    <div style="height:46px"></div>
  </div>`, true);

function card(c, t) {
  const frac = c.sec / 30, r = 24, circ = 2 * Math.PI * r;
  const exp = c.sec <= 5;
  const tint = exp ? t.danger : T.green;
  return `<div class="card" style="background:${t.surface};border:1px solid ${t.sep}">
    <div class="row" style="gap:14px">
      <div class="mono">${c.issuer[0]}</div>
      <div style="font-size:22px;font-weight:600;color:${t.text};flex:1">${c.issuer}</div>
      <div class="round" style="background:${t.muted}">${icon.arrow(t.text)}</div>
    </div>
    <div style="margin-top:12px;font-size:13px;color:${t.text2}">${c.name}</div>
    <div class="row" style="margin-top:8px;justify-content:space-between">
      <div style="font-size:36px;font-weight:600;font-variant-numeric:tabular-nums;color:${exp ? t.danger : t.text}">${c.code}</div>
      <div class="ring"><svg width="52" height="52"><circle cx="26" cy="26" r="${r}" fill="none" stroke="${t.sep}" stroke-width="2"/>
        <circle cx="26" cy="26" r="${r}" fill="none" stroke="${tint}" stroke-width="4" stroke-linecap="round"
        stroke-dasharray="${circ * frac} ${circ}" transform="rotate(-90 26 26)"/></svg>
        <span style="color:${exp ? t.danger : t.text}">${c.sec}</span></div>
    </div></div>`;
}

const accounts = [
  { issuer: 'Arabic Diraco', name: 'sam@example.com', code: '368 247', sec: 21 },
  { issuer: 'Amazon', name: 'sam@example.com', code: '539 349', sec: 21 },
  { issuer: 'Slack', name: 'sam@work.example', code: '071 882', sec: 4 },
];

function listScreen(label, dark, toast) {
  const t = dark ? { ...T, ...D } : { ...T, interactive: T.indigo };
  return phone(label, t.bg, `
    <div class="navbar">
      <div>${icon.gear(t.interactive)}</div>
      <div>${wm(dark ? 'White' : 'Indigo', 18)}</div>
      <div class="row" style="gap:16px;color:${t.interactive};font-size:17px">${icon.plus(t.interactive)}<span>Wijzig</span></div>
    </div>
    <div class="col" style="gap:12px;padding:8px 16px">${accounts.map(a => card(a, t)).join('')}</div>
    ${toast ? `<div class="toast">${icon.check(T.green, 16)}<span>Code voor Amazon gekopieerd</span></div>` : ''}`, dark);
}

const detail = phone('7 · Account details (↗)', '#E9EAF2', `
  <div class="sheet" style="background:${T.bg}">
    <div class="row" style="justify-content:space-between;padding:16px 16px 8px;font-size:17px;color:${T.indigo}">
      <span>Sluit</span><span style="font-weight:600;color:${T.text}">Amazon</span><span style="font-weight:600;opacity:.4">Bewaar</span></div>
    <div class="group col" style="align-items:center;gap:16px;padding:24px 16px">
      <div class="mono" style="width:64px;height:64px;font-size:32px;border-radius:18px">A</div>
      <div style="font-size:44px;font-weight:600;letter-spacing:4px;color:${T.text}">539349</div>
      <div class="ring"><svg width="52" height="52"><circle cx="26" cy="26" r="24" fill="none" stroke="${T.sep}" stroke-width="2"/><circle cx="26" cy="26" r="24" fill="none" stroke="${T.green}" stroke-width="4" stroke-linecap="round" stroke-dasharray="${2 * Math.PI * 24 * .7} 999" transform="rotate(-90 26 26)"/></svg><span>21</span></div>
      <div class="btn">Kopieer code</div>
    </div>
    <div class="ghead">GEGEVENS</div>
    <div class="group"><div class="frow">Amazon</div><div class="frow last">sam@example.com</div></div>
    <div class="group" style="margin-top:20px"><div class="frow"><span>Algoritme</span><span class="v">SHA1</span></div><div class="frow"><span>Cijfers</span><span class="v">6</span></div><div class="frow last"><span>Interval</span><span class="v">30 s</span></div></div>
    <div class="group" style="margin-top:20px"><div class="frow last" style="color:${T.danger}">Account verwijderen</div></div>
  </div>`);

const lock = phone('8 · Lock screen (Face ID)', T.indigo, `
  <div class="col" style="height:100%;align-items:center">
    <div style="flex:1"></div>${wm('White', 32)}
    <div style="margin-top:8px;font-size:13px;color:rgba(255,255,255,.6)">Verificatie.nl</div>
    <div style="flex:1"></div>
    <div style="width:calc(100% - 48px);margin-bottom:70px">${pill('Ontgrendelen', { icon: icon.faceid(T.darkIndigo) })}</div>
  </div>`, true);

const html = `<!doctype html><html><head><meta charset="utf-8"><style>
@font-face{font-family:Inter;src:url(Inter-Regular.ttf);font-weight:400}
@font-face{font-family:Inter;src:url(Inter-Medium.ttf);font-weight:500}
@font-face{font-family:Inter;src:url(Inter-SemiBold.ttf);font-weight:600}
@font-face{font-family:Inter;src:url(Inter-Bold.ttf);font-weight:700}
*{box-sizing:border-box;margin:0}
body{font-family:Inter,sans-serif;background:#DDE0EE;padding:40px 40px 20px;width:1760px}
h1{font-size:26px;color:${T.darkIndigo};display:flex;align-items:center;gap:16px}
.note{font-size:14px;color:#55557a;margin:8px 0 28px}
.grid{display:grid;grid-template-columns:repeat(4,390px);gap:40px 36px}
figure{display:flex;flex-direction:column;align-items:center;gap:12px}
figcaption{font-size:15px;font-weight:600;color:${T.darkIndigo}}
.phone{width:390px;height:844px;border-radius:52px;position:relative;overflow:hidden;box-shadow:0 0 0 10px #111,0 0 0 11px #333,0 30px 60px rgba(23,19,77,.35);display:flex;flex-direction:column}
.status{height:54px;display:flex;justify-content:space-between;align-items:center;padding:0 34px 0 44px;font-weight:600;font-size:16px;flex-shrink:0}
.status::after{content:'';position:absolute;left:50%;top:11px;width:124px;height:36px;border-radius:20px;background:#000;transform:translateX(-50%)}
.sicons{display:flex;gap:6px;align-items:center}
.home{position:absolute;bottom:8px;left:50%;width:140px;height:5px;border-radius:3px;transform:translateX(-50%)}
.center{flex:1;display:flex;align-items:center;justify-content:center}
.col{display:flex;flex-direction:column}.row{display:flex;align-items:center}
.pad{padding:0 24px}
.title{font-size:28px;font-weight:700;color:${T.text};letter-spacing:-.3px}
.field{margin-top:8px;height:56px;border-radius:14px;background:#fff;display:flex;align-items:center;padding:0 16px;font-size:17px;color:${T.text}}
.caret{width:2px;height:22px;background:${T.indigo};margin-left:1px}
.cb{width:22px;height:22px;border-radius:6px;border:1.5px solid;display:flex;align-items:center;justify-content:center;flex-shrink:0}
.pill{width:100%;height:54px;border-radius:27px;display:flex;align-items:center;justify-content:center;gap:8px;font-size:17px;font-weight:600}
.nav{height:46px;display:flex;align-items:center;padding:0 20px}
.boxes{display:flex;gap:10px;width:100%}.box{flex:1;height:60px;border-radius:14px;display:flex;align-items:center;justify-content:center;font-size:26px;font-weight:700}
.box:not(.filled){transform:scale(.96)}
.dots{display:flex;gap:8px}.dots i{width:6px;height:6px;border-radius:3px;background:${T.green}}
.badge{position:relative;width:160px;height:160px;display:flex;align-items:center;justify-content:center}
.halo{position:absolute;width:216px;height:216px;border-radius:50%;background:rgba(0,242,138,.14)}
.disc{position:relative;width:160px;height:160px;border-radius:50%;background:${T.green};display:flex;align-items:center;justify-content:center;box-shadow:0 8px 24px rgba(0,242,138,.35)}
.navbar{height:46px;display:flex;align-items:center;justify-content:space-between;padding:0 18px}
.card{border-radius:24px;padding:20px;box-shadow:0 6px 16px rgba(23,19,77,.06)}
.mono{width:44px;height:44px;border-radius:12px;background:${T.indigo};color:#fff;font-weight:700;font-size:22px;display:flex;align-items:center;justify-content:center;box-shadow:inset 0 0 0 1px rgba(255,255,255,.12)}
.round{width:48px;height:48px;border-radius:24px;display:flex;align-items:center;justify-content:center}
.ring{position:relative;width:52px;height:52px}.ring span{position:absolute;inset:0;display:flex;align-items:center;justify-content:center;font-size:15px;font-weight:500;font-variant-numeric:tabular-nums}
.toast{position:absolute;bottom:40px;left:50%;transform:translateX(-50%);background:${T.indigo};color:#fff;border-radius:22px;padding:12px 16px;font-size:15px;font-weight:600;display:flex;gap:8px;align-items:center;white-space:nowrap;box-shadow:0 10px 20px rgba(23,19,77,.18)}
.sheet{position:absolute;top:64px;left:0;right:0;bottom:0;border-radius:12px 12px 0 0;overflow:hidden}
.group{background:#fff;margin:0 16px;border-radius:12px}
.ghead{font-size:13px;color:${T.text2};margin:22px 32px 7px}
.frow{padding:12px 16px;font-size:17px;color:${T.text};border-bottom:1px solid ${T.sep};display:flex;justify-content:space-between}.frow.last{border:0}.frow .v{color:${T.text2}}
.btn{width:100%;height:50px;border-radius:12px;background:${T.indigo};color:#fff;display:flex;align-items:center;justify-content:center;font-size:17px;font-weight:600}
</style></head><body>
<h1>${wm('Indigo', 22)} <span>iOS app — screen preview</span></h1>
<div class="note">Mockup drawn in a browser from the app's design tokens and layout. Not a screenshot of the running app: it hasn't been built in Xcode yet. SF Pro and SF Symbols are approximated with Inter and simple icons.</div>
<div class="grid">${splash}${emailScreen}${codeScreen}${verified}${listScreen('5 · Codes (tap to copy)', false, true)}${listScreen('6 · Codes, dark mode', true, false)}${detail}${lock}</div>
</body></html>`;

fs.writeFileSync(path.join(out, 'preview.html'), html);
(async () => {
  const b = await chromium.launch();
  const p = await b.newPage({ viewport: { width: 1840, height: 1000 }, deviceScaleFactor: 2 });
  await p.goto('file://' + path.join(out, 'preview.html'));
  await p.waitForTimeout(300);
  await p.screenshot({ path: path.join(out, 'AUTHENTIC-app-preview.png'), fullPage: true });
  await b.close();
})();
