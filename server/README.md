# AUTHENTIC backend

ASP.NET Core 8 · PostgreSQL 16 · EF Core migrations. API reference: [`../API_DOCUMENTATION.md`](../API_DOCUMENTATION.md).

## Run locally

```bash
# PostgreSQL: create a database and user, then
cd server/src/Authentic.Api
export ConnectionStrings__Authentic="Host=localhost;Port=5432;Database=authentic;Username=authentic;Password=…"
ASPNETCORE_ENVIRONMENT=Development dotnet run
```

In Development the server migrates the database on start, uses temporary signing keys, and writes verification codes to the log instead of emailing them (look for `[DEV EMAIL]`).

## Tests

```bash
cd server
dotnet test
```

The integration tests need a PostgreSQL server where a role can create databases. By default they use `Host=127.0.0.1;Port=55432;Username=authentic_test;Password=authentic-test`; override with `AUTHENTIC_TEST_PG`. Every test class gets its own throwaway database.

## Configuration (production)

The server **refuses to start** outside Development if any of these is missing:

| Setting (env var) | What |
|---|---|
| `ConnectionStrings__Authentic` | PostgreSQL connection string |
| `Auth__SigningKeyPem` | ECDSA P-256 private key in PEM (`openssl ecparam -name prime256v1 -genkey -noout`) |
| `Auth__OtpPepper` | Base64 random secret, ≥ 32 bytes (`openssl rand -base64 32`) |
| `Email__Smtp__Password` | Password of the `no-reply@authic.org` mailbox (Namecheap Private Email). Host `mail.privateemail.com`, port 587 (STARTTLS) and the user name are already in `appsettings.json`; see `docs/EMAIL.md` |

Keep these in a secrets manager, never in the repository. Apply migrations as a deploy step:

```bash
dotnet tool restore
dotnet ef database update -p src/Authentic.Api
```

`UserData__FieldKeys__<id>` and `UserData__ActiveFieldKey` are required too (`openssl rand -base64 32`).

Run behind a TLS-terminating proxy. If it isn't on the same machine, set `Proxy__TrustedNetworks__0` to its network, so the client IP used for rate limiting is correct. Docker setup and step-by-step guide: [`../docs/DEPLOY.md`](../docs/DEPLOY.md).
