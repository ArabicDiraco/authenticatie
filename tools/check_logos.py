# Checks that common issuer names resolve to a real logo.dev logo, with the same rules as
# ServiceLogos.domain(for:) in the app (keep both in sync).
# Usage: LOGO_DEV_TOKEN=pk_... python3 tools/check_logos.py
import json, os, re, subprocess, sys, concurrent.futures as cf
from urllib.parse import urlparse
known=json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'Authenticatie', 'Resources', 'ServiceDomains.json')))
mail={"gmail.com","googlemail.com","outlook.com","hotmail.com","live.com","icloud.com","me.com","yahoo.com","proton.me","protonmail.com","aol.com","gmx.com","gmx.net","ziggo.nl","kpnmail.nl","hotmail.nl","live.nl"}
noise=set("inc inc. llc ltd ltd. gmbh bv b.v. nv n.v. corp corp. corporation co co. account accounts login log-in sign-in signin sso 2fa mfa otp auth authenticator verification security enterprise business online app the".split())
def domain(name):
    raw=name.strip().lower()
    if not raw: return None
    if '@' in raw:
        host=raw.split('@')[-1]
        if '.' not in host or host in mail: return None
        return known.get(host,host)
    if '://' in raw: raw=urlparse(raw).hostname or raw
    if raw.startswith('www.'): raw=raw[4:]
    if raw in known: return known[raw]
    if '.' in raw and ' ' not in raw and all(c.isalnum() or c in '.-' for c in raw): return raw
    raw=re.sub(r'\(.*?\)',' ',raw)
    for sep in [' - ',' | ',' – ',':',',']: raw=raw.split(sep)[0]
    words=[w for w in re.split(r'[ \t]+',raw) if w and w not in noise]
    if not words: return None
    j=' '.join(words)
    if j in known: return known[j]
    if words[0] in known: return known[words[0]]
    c=''.join(ch for ch in ''.join(words) if ch.isalnum())
    if c in known: return known[c]
    return c+'.com' if len(c)>=2 else None
issuers=["GitHub","GitHub, Inc.","Google","Google Workspace","Microsoft","Microsoft account","Amazon Web Services","AWS","Amazon","Slack","Figma","Dropbox","Discord","Twitter","X","Facebook","Instagram","LinkedIn","Reddit","Coinbase","Binance","Kraken","Bitvavo","PayPal","Stripe","Cloudflare","DigitalOcean","Heroku","GitLab","Bitbucket","Atlassian","Okta","1Password","Bitwarden","LastPass","Proton","Epic Games","Steam","Nintendo Account","PlayStation Network","Ubisoft","Battle.net","Adobe ID","Salesforce","Shopify","WordPress.com","npm","PyPI","Docker Hub","Vercel","Netlify","Twitch","Zoom","Notion","Canva","OpenAI","Revolut","N26","bunq","Wise","DigiD","Namecheap","GoDaddy","TransIP","Hetzner Online","OVHcloud","Sentry","Datadog","Twilio","Mailchimp","Zendesk","HubSpot","Uber","Airbnb","Booking.com","eBay","Etsy","Bol.com","Coolblue","Hugging Face","Patreon","Kickstarter","Robinhood","eToro","DEGIRO","Interactive Brokers","Trading 212","Crypto.com","KuCoin","Gemini","Ledger","accounts.google.com","https://github.com/login","jan@acme-corp.nl","me@gmail.com","Arabic Diraco","AUTHENTIC"]
K=os.environ['LOGO_DEV_TOKEN']  # publishable key (pk_...)
def check(i):
    d=domain(i)
    if not d: return i,d,'-'
    r=subprocess.run(['curl','-s','-o','/dev/null','-w','%{http_code}','--max-time','15',f'https://img.logo.dev/{d}?token={K}&size=64&format=png&fallback=404'],capture_output=True,text=True)
    return i,d,r.stdout
with cf.ThreadPoolExecutor(12) as ex: res=list(ex.map(check,issuers))
ok=[r for r in res if r[2]=='200']; print(f"logo found: {len(ok)} of {len(res)}")
for r in res:
    if r[2]!='200': print('  no logo:',r)
