#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BACKUP_DIR="$ROOT_DIR/backups"
ENV_FILE="$ROOT_DIR/.env"

mkdir -p "$BACKUP_DIR"
cd "$ROOT_DIR"

# shellcheck source=scripts/_env.sh
source "$ROOT_DIR/scripts/_env.sh"

DB_USER="$(env_get DB_USER)"
DB_NAME="$(env_get DB_NAME)"
RETENTION_DAYS="$(env_get BACKUP_RETENTION_DAYS)"
RETENTION_DAYS="${RETENTION_DAYS:-14}"
TIMESTAMP="$(date +'%Y-%m-%d_%H-%M-%S')"
FILE="$BACKUP_DIR/hoppscotch_${TIMESTAMP}.dump"

echo "Creating PostgreSQL backup..."

docker compose exec -T postgres \
    pg_dump -U "$DB_USER" -d "$DB_NAME" -Fc > "$FILE"

echo "Backup created: $FILE"

find "$BACKUP_DIR" -maxdepth 1 -type f -name 'hoppscotch_*.dump' \
    -mtime +"$RETENTION_DAYS" -print -delete

echo "Retention: $RETENTION_DAYS days."
