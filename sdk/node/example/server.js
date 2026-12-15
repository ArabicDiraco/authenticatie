// Reference backend for a website such as auth.diraco.com, using "Log in with AUTHENTIC".
// Run (development): AUTHENTIC_BASE=http://127.0.0.1:5080 AUTHENTIC_CLIENT_ID=diraco-dev \
//   AUTHENTIC_CLIENT_SECRET=dev-only-diraco-secret node sdk/node/example/server.js   -> http://localhost:5173
//
// What it shows:
// - the client secret stays here; the browser only talks to /authentic/*,
// - each login request is bound to the browser that started it (HttpOnly cookie), so nobody can
//   finish someone else's login by polling their request id,
// - the approval is verified (signature + request + client) before a session is created,
// - you learn HOW the user approved: channel "qr" (scanned on the web) or "app" (Diro app button).
import { createServer } from 'node:http';
import { readFileSync } from 'node:fs';
import { randomBytes } from 'node:crypto';
import { fileURLToPath } from 'node:url';
import { AuthenticLogin } from '../authentic-login.js';

const PORT = Number(process.env.PORT || 5173);
const RETURN_URL = `http://localhost:${PORT}/authentic/return`; // must be registered for the client
const authentic = new AuthenticLogin({
  baseUrl: process.env.AUTHENTIC_BASE || 'https://api.authic.org',
  clientId: process.env.AUTHENTIC_CLIENT_ID,
  clientSecret: process.env.AUTHENTIC_CLIENT_SECRET,
});

const pending = new Map();   // browser nonce -> { id, expiresAt }
const sessions = new Map();  // session id -> { subject, email, channel }
const widget = readFileSync(fileURLToPath(new URL('../../web/authentic-login.js', import.meta.url)));

const cookies = req => Object.fromEntries((req.headers.cookie || '').split(';').filter(Boolean)
  .map(c => c.trim().split('=')).map(([k, ...v]) => [k, decodeURIComponent(v.join('='))]));
const send = (res, status, body, headers = {}) => {
  const isJson = typeof body !== 'string' && !Buffer.isBuffer(body);
  res.writeHead(status, { 'content-type': isJson ? 'application/json' : 'text/html; charset=utf-8',
    'cache-control': 'no-store', 'x-content-type-options': 'nosniff', ...headers });
  res.end(isJson ? JSON.stringify(body) : body);
};
const cookie = (name, value, maxAge) =>
  `${name}=${value}; HttpOnly; SameSite=Lax; Path=/; Max-Age=${maxAge}`; // add "; Secure" on https

const page = (body) => `<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Diro (demo)</title><style>body{font-family:-apple-system,Inter,Arial;background:#F5F6F8;display:flex;justify-content:center;padding:60px 16px}
main{background:#fff;border:1px solid #E9EBEF;border-radius:16px;padding:28px;width:380px}h1{font-size:22px;margin:0 0 6px}p{color:#858B95;font-size:14px}</style></head>
<body><main>${body}</main><script src="/authentic-login.js"></script></body></html>`;

createServer(async (req, res) => {
  const url = new URL(req.url, `http://localhost:${PORT}`);
  const c = cookies(req);
  try {
    if (req.method === 'GET' && url.pathname === '/authentic-login.js') {
      return send(res, 200, widget, { 'content-type': 'text/javascript; charset=utf-8' });
    }

    if (req.method === 'POST' && url.pathname === '/authentic/start') {
      let raw = '';
      for await (const chunk of req) { raw += chunk; if (raw.length > 1000) return send(res, 413, {}); }
      const channel = JSON.parse(raw || '{}').channel === 'app' ? 'app' : 'qr';
      const created = await authentic.createLoginRequest({
        channel,
        returnUrl: channel === 'app' ? RETURN_URL : undefined,
        requester: { ip: req.socket.remoteAddress, userAgent: String(req.headers['user-agent'] || '').slice(0, 200) },
      });
      const nonce = randomBytes(24).toString('base64url');
      pending.set(nonce, { id: created.id, expiresAt: Date.parse(created.expiresAt) });
      const { id, qrSvg, displayCode, appLink, expiresAt } = created;
      return send(res, 200, { id, qrSvg, displayCode, appLink, expiresAt }, { 'set-cookie': cookie('authentic_pending', nonce, 180) });
    }

    if (req.method === 'GET' && url.pathname === '/authentic/status') {
      const p = pending.get(c.authentic_pending);
      if (!p) return send(res, 404, { status: 'expired' });
      const state = await authentic.getLoginRequest(p.id);
      if (state.status !== 'approved') {
        if (state.status !== 'pending' && state.status !== 'claimed') pending.delete(c.authentic_pending);
        return send(res, 200, { status: state.status });
      }
      const user = authentic.verifyApproval(state, { id: p.id }); // throws unless genuine
      pending.delete(c.authentic_pending);
      const sid = randomBytes(32).toString('base64url');
      sessions.set(sid, user);
      // channel tells you whether they scanned the QR (web) or used the button in the Diro app.
      return send(res, 200, { status: 'approved', channel: user.channel, redirect: '/' },
        { 'set-cookie': [cookie('sid', sid, 3600), cookie('authentic_pending', '', 0)] });
    }

    if (req.method === 'GET' && url.pathname === '/authentic/return') {
      // Back from the AUTHENTIC app (mobile web). The query string is only a hint; the status
      // call above is what counts.
      return send(res, 200, page(`<h1>Diro</h1><div id="a"></div><script>addEventListener('load',()=>AuthenticLogin.mount('#a',{resume:true,statusUrl:'/authentic/status',onApproved:r=>location.href=r.redirect}))</script>`));
    }

    if (req.method === 'POST' && url.pathname === '/logout') {
      sessions.delete(c.sid);
      return send(res, 303, '', { location: '/', 'set-cookie': cookie('sid', '', 0) });
    }

    if (req.method === 'GET' && url.pathname === '/') {
      const user = sessions.get(c.sid);
      if (user) {
        const how = user.channel === 'app' ? 'the AUTHENTIC button in the Diro app' : 'scanning the QR code with AUTHENTIC';
        const esc = s => String(s ?? '').replace(/[&<>"']/g, ch => `&#${ch.charCodeAt(0)};`);
        return send(res, 200, page(`<h1>Welcome</h1><p id="who">Signed in as ${esc(user.email)} via ${how}.</p>
<p>Subject for Diro: <code>${esc(user.subject)}</code></p><form method="post" action="/logout"><button>Log out</button></form>`));
      }
      return send(res, 200, page(`<h1>Log in to Diro</h1><p>Use the AUTHENTIC app on your phone.</p><div id="a"></div>
<script>addEventListener('load',()=>AuthenticLogin.mount('#a',{startUrl:'/authentic/start',statusUrl:'/authentic/status',onApproved:r=>setTimeout(()=>location.href=r.redirect,600)}))</script>`));
    }
    send(res, 404, { error: 'not_found' });
  } catch (e) {
    console.error(e);
    send(res, 502, { error: 'authentic_unavailable' });
  }
}).listen(PORT, () => console.log(`Diro demo on http://localhost:${PORT}`));
