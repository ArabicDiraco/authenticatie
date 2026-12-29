# Putting the API live

`deploy/` runs the API, PostgreSQL and HTTPS (Caddy, automatic certificate) on one Linux server with Docker.

## A. The API is already running somewhere

`https://api.authic.org` already answers the app. **Keep its database and its secrets.** Do not run `new-server.sh` for it:
with other keys, saved names, recovery codes and the accounts linked at other services stop working.

1. Back up the database.
2. Put this version on the server the way the current one got there. `server/Dockerfile` builds an image if you need one.
3. Update the database: `dotnet ef database update -p src/Authentic.Api` (from `server/`), or start the API once with
   `Database__MigrateOnStartup=true`. The new migrations only add a column (`LoginRequestPlatform`) and a table (`RecoveryCodes`).
4. Check that these settings exist; the API refuses to start without them: `ConnectionStrings__Authentic`,
   `Auth__SigningKeyPem`, `Auth__OtpPepper`, `Email__Smtp__Password`, `UserData__FieldKeys__<id>` and `UserData__ActiveFieldKey`.
   The `UserData` keys are new if the running version is older than the user-data feature: `openssl rand -base64 32`.
5. Behind a proxy that isn't on the same machine, set `Proxy__TrustedNetworks__0` to that proxy's network. Without it the API sees
   every visitor as one address, and after 20 sign-in emails in an hour nobody can sign in.
6. Register the platforms: `Approvals__Clients__<n>__Platforms__…` under the `diraco-auth` client (`docs/LOGIN_WITH_AUTHENTIC.md`).

Moving it to `deploy/` instead: make `.env`, `secrets.env` and `clients.env` by hand with the **existing** values, and restore the
backup (below) before the first `docker compose up`.

## B. A new, empty server

Needs Docker with Compose, ports 80 and 443 open, and a DNS A/AAAA record for `api.authic.org` to the server.

```bash
git clone <this repository> authentic && cd authentic/deploy
./new-server.sh              # asks for the mailbox password, makes the secrets
nano clients.env             # register the services that use "Log in with AUTHENTIC"
docker compose up -d --build
curl https://api.authic.org/health     # {"status":"ok"}
```

Copy `.env` and `secrets.env` to a safe place offline. Losing them makes the encrypted names unreadable.
A test server under another name: `API_DOMAIN=test.example.com docker compose up -d --build`.

## Updating

```bash
./backup.sh && git pull && docker compose up -d --build
```

The API updates its database when it starts. Run `backup.sh` daily (cron) and copy the files to another place; they hold personal data.

## Restoring a backup

This replaces the current database.

```bash
docker compose up -d db && docker compose stop api
docker compose exec -T db dropdb -U authentic --if-exists authentic
docker compose exec -T db createdb -U authentic authentic
docker compose exec -T db pg_restore -U authentic -d authentic --exit-on-error < backups/<file>.dump
docker compose up -d
```

## Tested

2026-12-29, in a container: image build, start with fresh secrets, all migrations, HTTPS with a local certificate, health check,
the visitor's address behind the proxy (a forged `X-Forwarded-For` is ignored), backup and restore. Not tested: a real
server, a public certificate, and sending email from it.
