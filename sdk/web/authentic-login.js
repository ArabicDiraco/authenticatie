/*! "Log in with AUTHENTIC" button + QR for websites (e.g. auth.diraco.com). No dependencies.
 *
 * Talks ONLY to your own backend (which holds the client secret and uses @authic/login-server):
 *   POST startUrl  {channel}  -> {id, qrSvg, displayCode, appLink, expiresAt}
 *   GET  statusUrl            -> {status, channel?, redirect?}   (pending|claimed|approved|rejected|expired)
 * Your backend must tie the request to this browser (HttpOnly cookie) and verify the approval
 * (verifyApproval) before it creates a session. This widget never decides anything by itself.
 *
 *   <div id="authentic"></div>
 *   <script src="/authentic-login.js"></script>
 *   <script>AuthenticLogin.mount('#authentic', { startUrl: '/authentic/start', statusUrl: '/authentic/status',
 *     onApproved: r => location.href = r.redirect || '/' })</script>
 */
(function (global) {
  'use strict';

  var CSS = '' +
    '.authentic{font-family:-apple-system,BlinkMacSystemFont,"SF Pro Text",Inter,"Segoe UI",Arial,sans-serif;color:#171717;max-width:340px}' +
    '.authentic *{box-sizing:border-box}' +
    '.authentic-btn{width:100%;height:48px;border:0;border-radius:10px;background:#112E40;color:#fff;font-size:16px;font-weight:600;display:flex;align-items:center;justify-content:center;gap:10px;cursor:pointer}' +
    '.authentic-btn:hover{background:#0d2433}.authentic-btn:focus-visible{outline:3px solid #00C985;outline-offset:2px}.authentic-btn[disabled]{opacity:.6;cursor:default}' +
    '.authentic-btn.outline{background:#fff;color:#171717;border:1px solid #E9EBEF;margin-top:10px}' +
    '.authentic-mark{width:22px;height:22px;border-radius:6px;background:#fff;color:#112E40;font-weight:800;font-size:14px;display:flex;align-items:center;justify-content:center;position:relative}' +
    '.authentic-mark i{position:absolute;right:-4px;bottom:-4px;width:11px;height:11px;border-radius:50%;background:#00C985;border:2px solid #112E40}' +
    '.authentic-card{border:1px solid #E9EBEF;border-radius:14px;padding:20px;text-align:center;background:#fff}' +
    '.authentic-qr{width:220px;height:220px;margin:4px auto 12px;display:block;image-rendering:pixelated}' +
    '.authentic-code{font-size:26px;font-weight:700;letter-spacing:2px;color:#112E40;font-variant-numeric:tabular-nums;margin:6px 0}' +
    '.authentic-s{font-size:13px;color:#858B95;line-height:1.45}.authentic-ok{color:#00794F}.authentic-err{color:#D92D4A}' +
    '.authentic-title{font-size:16px;font-weight:600;margin:0 0 6px}';

  function injectCss() {
    if (document.getElementById('authentic-login-css')) return;
    var s = document.createElement('style');
    s.id = 'authentic-login-css';
    s.textContent = CSS;
    document.head.appendChild(s);
  }

  function el(tag, cls, text) {
    var e = document.createElement(tag);
    if (cls) e.className = cls;
    if (text != null) e.textContent = text;
    return e;
  }

  /** Returns the link only if it opens the AUTHENTIC app (authentic:) or an https page. */
  function safeAppLink(link) {
    try {
      var u = new URL(String(link));
      return u.protocol === 'authentic:' || u.protocol === 'https:' ? u.href : null;
    } catch (e) { return null; }
  }

  function isPhone() {
    return /iPhone|iPod|Android.+Mobile/.test(navigator.userAgent);
  }

  function mount(target, options) {
    var root = typeof target === 'string' ? document.querySelector(target) : target;
    if (!root) throw new Error('AuthenticLogin: element not found');
    var o = Object.assign({ label: 'Log in with AUTHENTIC', pollMs: 1500, channel: isPhone() ? 'app' : 'qr' }, options || {});
    injectCss();
    root.classList.add('authentic');
    var timer = null, tick = null, stopped = false;

    function clear() { clearTimeout(timer); clearInterval(tick); root.textContent = ''; }

    function button(label, cls, onClick) {
      var b = el('button', 'authentic-btn' + (cls ? ' ' + cls : ''));
      b.type = 'button';
      if (!cls) {
        var m = el('span', 'authentic-mark', 'A');
        m.appendChild(el('i'));
        m.setAttribute('aria-hidden', 'true');
        b.appendChild(m);
      }
      b.appendChild(document.createTextNode(label));
      b.addEventListener('click', onClick);
      return b;
    }

    function idle() {
      clear();
      root.appendChild(button(o.label, '', start));
    }

    function message(title, text, cls, retry) {
      clear();
      var c = el('div', 'authentic-card');
      c.appendChild(el('p', 'authentic-title ' + (cls || ''), title));
      if (text) c.appendChild(el('p', 'authentic-s', text));
      root.appendChild(c);
      if (retry) root.appendChild(button('Try again', 'outline', start));
    }

    function start() {
      clear();
      var b = button('Starting…', '', function () {});
      b.disabled = true;
      root.appendChild(b);
      fetch(o.startUrl, { method: 'POST', credentials: 'same-origin', headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ channel: o.channel }) })
        .then(function (r) { if (!r.ok) throw new Error('start ' + r.status); return r.json(); })
        .then(show)
        .catch(function () { message('Couldn’t start', 'Check your connection and try again.', 'authentic-err', true); });
    }

    function show(req) {
      clear();
      var c = el('div', 'authentic-card');
      if (o.channel === 'qr') {
        c.appendChild(el('p', 'authentic-title', 'Scan with the AUTHENTIC app'));
        var img = el('img', 'authentic-qr');
        // As an <img>, the SVG can't run script.
        img.src = 'data:image/svg+xml;base64,' + btoa(unescape(encodeURIComponent(req.qrSvg)));
        img.alt = 'QR code to log in with AUTHENTIC';
        c.appendChild(img);
      } else {
        c.appendChild(el('p', 'authentic-title', 'Approve in the AUTHENTIC app'));
      }
      c.appendChild(el('p', 'authentic-s', 'Check that the app shows this code:'));
      c.appendChild(el('div', 'authentic-code', req.displayCode));
      var left = el('p', 'authentic-s');
      c.appendChild(left);
      root.appendChild(c);
      if (o.channel === 'app') {
        // Only follow an AUTHENTIC app link (or https fallback), never javascript:/data: from a bad response.
        var appLink = safeAppLink(req.appLink);
        if (!appLink) return message('Couldn’t start', 'Unexpected sign-in link. Please try again.', 'authentic-err', true);
        root.appendChild(button('Open AUTHENTIC', 'outline', function () { location.href = appLink; }));
        location.href = appLink;
      }
      var end = Date.parse(req.expiresAt);
      function countdown() {
        var s = Math.max(0, Math.round((end - Date.now()) / 1000));
        left.textContent = 'Expires in ' + Math.floor(s / 60) + ':' + ('0' + (s % 60)).slice(-2);
      }
      countdown();
      tick = setInterval(countdown, 1000);
      poll();
    }

    function poll() {
      if (stopped) return;
      fetch(o.statusUrl, { credentials: 'same-origin', headers: { accept: 'application/json' } })
        .then(function (r) { if (!r.ok) throw new Error('status ' + r.status); return r.json(); })
        .then(function (s) {
          if (s.status === 'approved') {
            message('You’re logged in', s.channel === 'app' ? 'Approved in the AUTHENTIC app.' : 'Approved by scanning with AUTHENTIC.', 'authentic-ok');
            if (o.onApproved) o.onApproved(s);
          } else if (s.status === 'rejected') {
            message('Login rejected', 'The request was rejected in the AUTHENTIC app.', 'authentic-err', true);
            if (o.onRejected) o.onRejected(s);
          } else if (s.status === 'expired') {
            message('Code expired', 'Start again to get a new code.', '', true);
          } else {
            if (s.status === 'claimed' && !root.querySelector('.authentic-claimed')) {
              var p = el('p', 'authentic-s authentic-claimed authentic-ok', 'Opened on your phone. Waiting for approval…');
              root.querySelector('.authentic-card').appendChild(p);
            }
            timer = setTimeout(poll, o.pollMs);
          }
        })
        .catch(function () { timer = setTimeout(poll, o.pollMs * 2); });
    }

    // resume: true on your return page (mobile web, after AUTHENTIC sends the user back).
    if (o.resume) {
      clear();
      var c = el('div', 'authentic-card');
      c.appendChild(el('p', 'authentic-title', 'Checking your approval\u2026'));
      root.appendChild(c);
      poll();
    } else {
      idle();
    }
    return { start: start, destroy: function () { stopped = true; clear(); } };
  }

  global.AuthenticLogin = { mount: mount, version: '1.0.0' };
})(typeof window !== 'undefined' ? window : this);
