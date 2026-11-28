#!/usr/bin/env bash
# Gemeinsame Helfer für die Jugendkompass-VPS-Skripte.
set -euo pipefail

# Basisverzeichnis auf dem Server (überschreibbar für Tests).
JK_ROOT="${JK_ROOT:-/docker/jugendkompass}"
SUPABASE_DIR="$JK_ROOT/supabase"
WORK_DIR="$JK_ROOT/migration"
DB_CONTAINER="jk-db"
# Offizieller Self-Hosting-Stand, getestet für diesen Umzug.
SUPABASE_SELFHOST_TAG="self-hosted/v0.8.4"

log()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m!!\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31mFEHLER:\033[0m %s\n' "$*" >&2; exit 1; }

load_config() {
  local f="$JK_ROOT/jugendkompass.env"
  [ -f "$f" ] || die "$f fehlt. Vorlage: jugendkompass.env.example"
  set -a
  # shellcheck disable=SC1090
  . "$f"
  set +a
}

require() {
  local v
  for v in "$@"; do
    [ -n "${!v:-}" ] || die "$v ist in jugendkompass.env nicht gesetzt."
  done
}

# Ziel-Datenbank (VPS) als Superuser über den laufenden Container.
psql_vps() {
  docker exec -i "$DB_CONTAINER" psql -U supabase_admin -d postgres -v ON_ERROR_STOP=1 -X -q "$@"
}

# Quell-Datenbank (Cloud). Läuft im DB-Container, der psql 17 mitbringt.
psql_cloud() {
  docker exec -i -e PGCONNECT_TIMEOUT=15 "$DB_CONTAINER" psql "$CLOUD_DB_URL" -v ON_ERROR_STOP=1 -X -q "$@"
}

pg_dump_cloud() {
  docker exec -i "$DB_CONTAINER" pg_dump "$CLOUD_DB_URL" "$@"
}

# Setzt KEY=VALUE in einer .env-Datei (ersetzt oder hängt an).
set_env() {
  local file="$1" key="$2" value="$3" tmp
  tmp="$(mktemp)"
  if grep -q "^${key}=" "$file"; then
    awk -v k="$key" -v v="$value" 'BEGIN{FS=OFS="="} $1==k {print k "=" v; next} {print}' "$file" >"$tmp"
  else
    cat "$file" >"$tmp"
    printf '%s=%s\n' "$key" "$value" >>"$tmp"
  fi
  cat "$tmp" >"$file"
  rm -f "$tmp"
}

get_env() {
  grep "^$2=" "$1" | head -n1 | cut -d= -f2-
}

# Fügt in die Envoy-Vorlage einen Lua-Filter ein, der Anfragen mit einem der
# gesperrten JWTs (Komma-Liste) mit 401 abweist. Idempotent: ein vorhandener Block
# wird ersetzt, bei leerer Liste entfernt. Geprüft wird die Signatur (3. Teil des
# JWT), damit die Treffer unabhängig von "Bearer " und Groß-/Kleinschreibung sind.
patch_revoked_keys() {
  local tpl="$1" keys="$2" sigs="" k sig tmp
  [ -f "$tpl" ] || die "$tpl fehlt (Envoy-Gateway erwartet, Supabase-Stand prüfen)"
  for k in ${keys//,/ }; do
    sig="${k##*.}"
    [ "${#sig}" -ge 40 ] || die "REVOKED_SERVICE_ROLE_KEYS enthält keinen gültigen JWT"
    sigs="$sigs\"$sig\", "
  done
  tmp="$(mktemp)"
  awk -v sigs="$sigs" '
    /# JK_REVOKED_KEYS_BEGIN/ {skip=1; next}
    /# JK_REVOKED_KEYS_END/   {skip=0; next}
    skip {next}
    !done && sigs != "" && /^                - name: envoy.filters.http.basic_auth$/ {
      print "                # JK_REVOKED_KEYS_BEGIN (setup.sh: gesperrte Service-Keys)"
      print "                - name: envoy.filters.http.lua"
      print "                  typed_config:"
      print "                    '"'"'@type'"'"': type.googleapis.com/envoy.extensions.filters.http.lua.v3.Lua"
      print "                    inline_code: |"
      print "                      local REVOKED = { " sigs "}"
      print "                      local function revoked(v)"
      print "                        if v == nil or v == \"\" then return false end"
      print "                        for _, s in ipairs(REVOKED) do"
      print "                          if string.find(v, s, 1, true) then return true end"
      print "                        end"
      print "                        return false"
      print "                      end"
      print "                      function envoy_on_request(request_handle)"
      print "                        local h = request_handle:headers()"
      print "                        if revoked(h:get(\"authorization\")) or revoked(h:get(\"apikey\")) or revoked(h:get(\":path\")) then"
      print "                          request_handle:respond({[\":status\"] = \"401\", [\"content-type\"] = \"text/plain\"}, \"Unauthorized: key revoked\")"
      print "                        end"
      print "                      end"
      print "                # JK_REVOKED_KEYS_END"
      done=1
    }
    {print}
    END { if (sigs != "" && !done) exit 3 }
  ' "$tpl" >"$tmp" || { rm -f "$tmp"; die "Konnte Sperrfilter nicht in $tpl einfügen (Upstream geändert?)"; }
  if ! cmp -s "$tmp" "$tpl"; then
    cat "$tmp" >"$tpl"
    if [ -n "$sigs" ]; then log "Gateway: gesperrte Service-Keys eingetragen (api-gw neu starten)"
    else log "Gateway: Sperrliste entfernt (api-gw neu starten)"; fi
  fi
  rm -f "$tmp"
}

# Erzeugt ein HS256-JWT mit JWT_SECRET. $1 = Payload-JSON.
sign_jwt() {
  local b64 h p s
  b64() { openssl base64 -A | tr '+/' '-_' | tr -d '='; }
  h=$(printf '%s' '{"alg":"HS256","typ":"JWT"}' | b64)
  p=$(printf '%s' "$1" | b64)
  s=$(printf '%s' "$h.$p" | openssl dgst -sha256 -hmac "$JWT_SECRET" -binary | b64)
  printf '%s.%s.%s' "$h" "$p" "$s"
}

# Liest das Payload eines JWT (ohne Prüfung).
jwt_payload() {
  local p="${1#*.}"; p="${p%%.*}"
  p=$(printf '%s' "$p" | tr '_-' '/+')
  while [ $(( ${#p} % 4 )) -ne 0 ]; do p="$p="; done
  printf '%s' "$p" | openssl base64 -d -A
}

rand_hex() { openssl rand -hex "$1"; }

# Ohne die aus jugendkompass.env exportierten Variablen: Shell-Variablen haben bei
# docker compose Vorrang vor supabase/.env (z.B. ein alter SERVICE_ROLE_KEY).
stack() {
  (cd "$SUPABASE_DIR" && env -i PATH="$PATH" HOME="${HOME:-/root}" \
    ${DOCKER_HOST:+DOCKER_HOST="$DOCKER_HOST"} docker compose "$@")
}
