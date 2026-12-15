// Downloads the service logos the mockups show from logo.dev into docs/preview/.logo-cache.json
// (git-ignored: third-party logos aren't committed). build-preview.js uses them when present.
// Usage: LOGO_DEV_TOKEN=pk_... node docs/preview/fetch-logos.js
// (behind an HTTPS proxy: NODE_USE_ENV_PROXY=1)
const fs = require('fs');
const path = require('path');
const token = process.env.LOGO_DEV_TOKEN;
if (!token || !token.startsWith('pk_')) { console.error('Set LOGO_DEV_TOKEN to the publishable key (pk_...)'); process.exit(1); }
const domains = ['github.com', 'google.com', 'slack.com', 'figma.com',
  // Secure Browser: government sign-in sites (GovBrowserPolicy.sites)
  'digid.nl', 'overheid.nl', 'belastingdienst.nl', 'uwv.nl', 'duo.nl', 'svb.nl', 'rijksoverheid.nl', 'eherkenning.nl',
  'belgium.be', 'id.bund.de', 'elster.de', 'franceconnect.gouv.fr', 'impots.gouv.fr', 'public.lu', 'oesterreich.gv.at',
  'clave.gob.es', 'agenziaentrate.gov.it', 'inps.it', 'autenticacao.gov.pt', 'eportugal.gov.pt', 'mygovid.ie', 'mitid.dk',
  'borger.dk', 'skatteverket.se', 'suomi.fi', 'eesti.ee', 'gov.pl', 'identitaobcana.cz', 'gov.cz', 'gov.gr', 'europa.eu'];
(async () => {
  const out = {};
  for (const d of domains) {
    const r = await fetch(`https://img.logo.dev/${d}?token=${token}&size=128&format=png&retina=true&fallback=404`);
    if (r.ok) out[d] = 'data:image/png;base64,' + Buffer.from(await r.arrayBuffer()).toString('base64');
    console.log(d, r.status);
  }
  fs.writeFileSync(path.join(__dirname, '.logo-cache.json'), JSON.stringify(out));
})();
