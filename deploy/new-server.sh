#!/usr/bin/env bash
# Makes the secrets for a NEW, empty AUTHENTIC server. Never use it to replace a running one:
# with other keys, saved names, recovery codes and the links with other services stop working.
set -euo pipefail
cd "$(dirname "$0")"
umask 077
for f in .env secrets.env clients.env; do
  if [ -e "$f" ]; then echo "$f already exists; nothing changed." >&2; exit 1; fi
done
read -rsp "Password of the no-reply@authic.org mailbox: " mail; echo
[ -n "$mail" ] || { echo "The password is required." >&2; exit 1; }

echo "DB_PASSWORD=$(openssl rand -hex 24)" > .env
{
  # One line with \n: Compose turns that back into line breaks inside double quotes.
  echo "Auth__SigningKeyPem=\"$(openssl ecparam -name prime256v1 -genkey -noout | openssl pkcs8 -topk8 -nocrypt | awk '{printf "%s\\n", $0}')\""
  echo "Auth__OtpPepper=$(openssl rand -base64 32)"
  echo "UserData__FieldKeys__k1=$(openssl rand -base64 32)"
  echo "UserData__ActiveFieldKey=k1"
  # Single quotes: nothing inside is interpreted.
  echo "Email__Smtp__Password='${mail//\'/\\\'}'"
} > secrets.env
cp clients.env.example clients.env
echo "Made .env, secrets.env and clients.env. Keep a copy of the first two somewhere safe, offline."
