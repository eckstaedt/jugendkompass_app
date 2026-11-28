#!/usr/bin/env bash
# Prüft den Firebase-Schlüssel aus dem Functions-Container direkt bei Google.
# Gibt nur Status und Fehlertext aus, nie den Schlüssel oder das Token.
set -euo pipefail
umask 077
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
docker exec jk-functions sh -c 'printf %s "$FCM_SERVICE_ACCOUNT_JSON"' > "$d/sa.json"
jq -r .private_key "$d/sa.json" > "$d/key.pem"
email=$(jq -r .client_email "$d/sa.json")
b64() { openssl base64 -A | tr '+/' '-_' | tr -d '='; }
now=$(date +%s)
h=$(printf '{"alg":"RS256","typ":"JWT"}' | b64)
c=$(printf '{"iss":"%s","scope":"https://www.googleapis.com/auth/firebase.messaging","aud":"https://oauth2.googleapis.com/token","iat":%s,"exp":%s}' "$email" "$now" $((now+3600)) | b64)
s=$(printf '%s.%s' "$h" "$c" | openssl dgst -sha256 -sign "$d/key.pem" -binary | b64)
code=$(curl -s -o "$d/res.json" -w '%{http_code}' https://oauth2.googleapis.com/token \
  -d grant_type=urn:ietf:params:oauth:grant-type:jwt-bearer -d "assertion=$h.$c.$s")
echo "Google-Antwort: HTTP $code"
jq -r 'if .access_token then "Token erhalten (Schlüssel funktioniert)" else (.error + ": " + (.error_description // "")) end' "$d/res.json"
echo "Uhrzeit Server: $(date -u +%H:%M:%S) UTC"
