#!/usr/bin/env bash

# Lee y escribe .env sin hacer source. Asi los secretos con caracteres
# especiales no se interpretan como codigo de shell.

env_get() {
    local key="$1"
    local file="${2:-$ENV_FILE}"

    grep -E "^${key}=" "$file" | tail -n 1 | cut -d= -f2- | sed -e 's/^"//' -e 's/"$//'
}

env_set() {
    local key="$1"
    local value="$2"
    local file="${3:-$ENV_FILE}"
    local tmp

    tmp="$(mktemp)"

    awk -v k="$key" -v v="$value" '
        BEGIN { done = 0 }
        $0 ~ "^" k "=" { print k "=" v; done = 1; next }
        { print }
        END { if (!done) print k "=" v }
    ' "$file" > "$tmp"

    cp "$tmp" "$file"
    rm -f "$tmp"
}

env_missing() {
    local value
    value="$(env_get "$1")"
    [ -z "$value" ] || [ "$value" = "change-me" ]
}
