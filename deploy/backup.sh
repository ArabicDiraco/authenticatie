#!/usr/bin/env bash
# Saves the database to backups/. Restore: see docs/DEPLOY.md.
set -euo pipefail
cd "$(dirname "$0")"
umask 077
mkdir -p backups
file="backups/authentic-$(date -u +%Y%m%d-%H%M%S).dump"
# Under a temporary name first, so a failed backup never looks like a good one.
docker compose exec -T db pg_dump -U authentic -Fc authentic > "$file.part"
mv "$file.part" "$file"
echo "Saved $file ($(du -h "$file" | cut -f1)). Copy it to another place too."
