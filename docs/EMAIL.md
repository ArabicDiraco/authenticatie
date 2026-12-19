# Sign-in email (verification codes)

The API sends verification codes from **no-reply@authic.org** through Namecheap **Private Email**.

## Design

HTML email (`server/src/Authentic.Api/Email/VerificationEmailHtml.cs`) after the owner's template:
lock illustration, title, code in a grey box, the lifetime, a divider, the verified badge with "Authentic" and
a link to authic.org. The images (`Email/Assets/`) are attached inline, so mail apps show them
without loading anything from the internet. A plain-text part is sent too.

## Server settings

Already in `server/src/Authentic.Api/appsettings.json`:

| Setting | Value |
|---|---|
| `Email:Provider` | `Smtp` |
| `Email:From` | `AUTHENTIC <no-reply@authic.org>` |
| `Email:Smtp:Host` | `mail.privateemail.com` |
| `Email:Smtp:Port` | `587` (STARTTLS; .NET's `SmtpClient` does not support implicit TLS on 465) |
| `Email:Smtp:UserName` | `no-reply@authic.org` |

The **password is never committed**. Set it on the host as the secret environment variable
`Email__Smtp__Password`. Outside Development the server refuses to start without it.

## Send-only address

no-reply@authic.org only sends. The email says replies are not read, and every message carries
`Auto-Submitted: auto-generated` so other servers don't send out-of-office replies back.
Keep the MX records: many receivers reject mail from a domain without them, and bounce reports
need them. To drop anything that still arrives, add a filter in Private Email webmail
(Settings → Filters: all incoming mail → delete).

## DNS records for authic.org (at the domain's DNS provider)

| Host | Type | Priority | Value |
|---|---|---|---|
| `@` | MX | 10 | `mx1.privateemail.com` |
| `@` | MX | 10 | `mx2.privateemail.com` |
| `@` | TXT | | `v=spf1 include:spf.privateemail.com ~all` |
| `privateemail._domainkey` | TXT | | `v=DKIM1;k=rsa;p=…` (public key from the Private Email dashboard) |
| `_dmarc` | TXT | | `v=DMARC1; p=quarantine; rua=mailto:dmarc@authic.org` (recommended; start with `p=none` to monitor) |

Only one SPF record may exist for `@`. Check delivery with a test sign-in and a tool such as
mail-tester.com: SPF, DKIM and DMARC should all pass.
