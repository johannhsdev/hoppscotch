#!/usr/bin/env bash

set -euo pipefail

if [ "$#" -ne 1 ]; then
    echo "Usage: bash scripts/restore.sh backups/hoppscotch_DATE.dump"
    exit 1
fi

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BACKUP_FILE="$1"
ENV_FILE="$ROOT_DIR/.env"

if [ ! -f "$BACKUP_FILE" ]; then
    echo "Backup not found: $BACKUP_FILE"
    exit 1
fi

cd "$ROOT_DIR"

# shellcheck source=scripts/_env.sh
source "$ROOT_DIR/scripts/_env.sh"

DB_USER="$(env_get DB_USER)"
DB_NAME="$(env_get DB_NAME)"

echo "Stopping Hoppscotch before restore..."
docker compose stop hoppscotch

echo "Restoring PostgreSQL database..."
docker compose exec -T postgres \
    pg_restore -U "$DB_USER" -d "$DB_NAME" --clean --if-exists < "$BACKUP_FILE"

echo "Applying migrations and starting Hoppscotch..."
docker compose up -d migration
docker compose up -d hoppscotch cloudflared

echo "Restore completed."
