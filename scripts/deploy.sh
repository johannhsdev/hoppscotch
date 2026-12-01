#!/usr/bin/env bash

# Primer despliegue:
#   curl -fsSL https://raw.githubusercontent.com/johannhsdev/hoppscotch/main/scripts/deploy.sh | bash
# Actualizaciones:
#   cd hoppscotch && bash scripts/deploy.sh

set -euo pipefail

REPO_URL="${HOPPSCOTCH_REPO_URL:-https://github.com/johannhsdev/hoppscotch.git}"
SCRIPT_PATH="${BASH_SOURCE[0]:-}"

if [ -n "$SCRIPT_PATH" ] && [ -f "$(dirname "$SCRIPT_PATH")/../compose.yml" ]; then
    ROOT_DIR="$(cd "$(dirname "$SCRIPT_PATH")/.." && pwd)"
else
    ROOT_DIR="$PWD/hoppscotch"

    if [ ! -d "$ROOT_DIR/.git" ]; then
        echo "Cloning $REPO_URL..."
        git clone "$REPO_URL" "$ROOT_DIR"
    fi

    exec bash "$ROOT_DIR/scripts/deploy.sh" "$@"
fi

cd "$ROOT_DIR"

ENV_FILE="$ROOT_DIR/.env"
# shellcheck source=scripts/_env.sh
source "$ROOT_DIR/scripts/_env.sh"

if git rev-parse --abbrev-ref '@{u}' > /dev/null 2>&1; then
    if [ -z "$(git status --porcelain --untracked-files=no)" ]; then
        echo "Updating repository..."
        git pull --ff-only || echo "git pull failed; continuing with local copy."
    else
        echo "Tracked local changes found; skipping git pull."
    fi
fi

if [ ! -f "$ENV_FILE" ]; then
    echo "Creating .env from .env.example..."
    cp .env.example "$ENV_FILE"
fi

chmod 600 "$ENV_FILE"
bash scripts/generate-secrets.sh > /dev/null
mkdir -p backups

HAS_TTY=0
if { : < /dev/tty; } 2> /dev/null; then
    HAS_TTY=1
fi

if env_missing CLOUDFLARE_TUNNEL_TOKEN && [ "$HAS_TTY" = "1" ]; then
    echo
    echo "Cloudflare Zero Trust -> Networks -> Tunnels -> hoppscotch -> token"
    read -rsp "CLOUDFLARE_TUNNEL_TOKEN: " tunnel_token < /dev/tty
    echo > /dev/tty
    env_set CLOUDFLARE_TUNNEL_TOKEN "$tunnel_token"
fi

if env_missing CLOUDFLARE_TUNNEL_TOKEN; then
    echo "Falta CLOUDFLARE_TUNNEL_TOKEN en $ENV_FILE"
    echo "Editalo y vuelve a ejecutar: bash scripts/deploy.sh"
    exit 1
fi

PENDING="$(grep -nE '=change-me$' "$ENV_FILE" || true)"
if [ -n "$PENDING" ]; then
    echo "Valores pendientes en .env:"
    echo "$PENDING"
    exit 1
fi

echo "Pulling images..."
docker compose pull --quiet

echo "Starting PostgreSQL and applying migrations..."
docker compose up -d postgres

if ! docker compose up migration; then
    echo "Migration failed:"
    docker compose logs --tail 50 migration
    exit 1
fi

echo "Starting Hoppscotch and Cloudflare Tunnel..."
docker compose up -d hoppscotch cloudflared --remove-orphans

echo "Waiting for Hoppscotch..."
READY=0
for _ in $(seq 1 60); do
    STATUS="$(docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' hoppscotch_app 2>/dev/null || true)"
    if [ "$STATUS" = "healthy" ]; then
        READY=1
        break
    fi
    sleep 2
done

if [ "$READY" != "1" ]; then
    echo "Hoppscotch did not become healthy:"
    docker compose logs --tail 80 hoppscotch
    exit 1
fi

HOPPSCOTCH_URL="$(env_get HOPPSCOTCH_URL)"

echo "Checking the public URL..."
PUBLIC_READY=0
for _ in $(seq 1 12); do
    if curl -fsS -o /dev/null --max-time 10 "$HOPPSCOTCH_URL/backend/health"; then
        PUBLIC_READY=1
        break
    fi
    sleep 5
done

if [ "$PUBLIC_READY" = "1" ]; then
    echo "Public URL OK."
else
    echo "The app is healthy locally, but $HOPPSCOTCH_URL does not answer yet."
    echo "Check the Cloudflare Public Hostname -> http://hoppscotch:80."
fi

echo
docker compose ps --format 'table {{.Name}}\t{{.Status}}'
echo
echo "Hoppscotch: $HOPPSCOTCH_URL"
echo "Admin:      $HOPPSCOTCH_URL/admin"
echo
echo "El primer usuario que inicia sesion en /admin se convierte en administrador."
