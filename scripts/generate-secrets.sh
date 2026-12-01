#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
ENV_FILE="$ROOT_DIR/.env"

if [ ! -f "$ENV_FILE" ]; then
    echo "No existe .env (cp .env.example .env)"
    exit 1
fi

replace() {
    local key="$1"
    local value="$2"

    if grep -q "^${key}=change-me$" "$ENV_FILE"; then
        sed -i "s|^${key}=change-me$|${key}=${value}|" "$ENV_FILE"
        echo "Generated ${key}"
    fi
}

replace DB_PASSWORD "$(openssl rand -hex 24)"
# Hoppscotch exige exactamente 32 caracteres.
replace DATA_ENCRYPTION_KEY "$(openssl rand -hex 16)"

echo
echo "Pending values to fill by hand:"
grep -n '=change-me$' "$ENV_FILE" || echo "none"
