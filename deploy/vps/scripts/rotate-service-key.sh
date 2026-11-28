#!/usr/bin/env bash
# Tauscht den service_role-Key, ohne die Apps zu stören.
#
# JWT_SECRET und der anon-Key bleiben gleich (sonst funktionieren die installierten
# Apps nicht mehr). Stattdessen:
#   1. neuer service_role-JWT, signiert mit dem bisherigen JWT_SECRET
#   2. der alte Key kommt auf die Sperrliste REVOKED_SERVICE_ROLE_KEYS; das API-Gateway
#      (Envoy) weist ihn überall mit 401 ab (setup.sh baut den Filter ein)
#   3. Datenbank: Funktionen, Trigger (Webhooks), Cron-Jobs und Vault-Secrets, die den
#      alten Key enthalten, bekommen den neuen
#   4. Stack mit dem neuen Key neu starten und prüfen
#
#   sudo bash /docker/jugendkompass/scripts/rotate-service-key.sh check    # nur ansehen
#   sudo bash /docker/jugendkompass/scripts/rotate-service-key.sh rotate   # tauschen
#   sudo bash /docker/jugendkompass/scripts/rotate-service-key.sh test     # Sperre prüfen
#   sudo bash /docker/jugendkompass/scripts/rotate-service-key.sh show     # neuen Key anzeigen
#
# Keys werden nie auf der Kommandozeile übergeben und nur bei "show" ausgegeben.
set -euo pipefail
. "$(dirname "$0")/lib.sh"

load_config
require API_DOMAIN JWT_SECRET ANON_KEY SERVICE_ROLE_KEY
cfg="$JK_ROOT/jugendkompass.env"
tpl="$SUPABASE_DIR/volumes/api/envoy/lds.template.yaml"

role_of() { jwt_payload "$1" | sed -n 's/.*"role" *: *"\([^"]*\)".*/\1/p'; }
iat_of()  { jwt_payload "$1" | sed -n 's/.*"iat" *: *\([0-9]*\).*/\1/p'; }

# Prüft, ob ein Key mit JWT_SECRET signiert ist (sonst wäre JWT_SECRET falsch).
signed_with_secret() {
  local t="$1" b64 s
  b64() { openssl base64 -A | tr '+/' '-_' | tr -d '='; }
  s=$(printf '%s' "${t%.*}" | openssl dgst -sha256 -hmac "$JWT_SECRET" -binary | b64)
  [ "$s" = "${t##*.}" ]
}

# Zählt Stellen in der DB, die einen Key enthalten (Key kommt über stdin, nicht argv).
db_count() {
  psql_vps -At <<SQL
\\o /dev/null
select set_config('jk.k', \$k\$$1\$k\$, false);
\\o
select
  (select count(*) from pg_proc where prosrc like '%' || current_setting('jk.k') || '%') || ' Funktionen, ' ||
  (select count(*) from pg_trigger where encode(tgargs, 'escape') like '%' || current_setting('jk.k') || '%') || ' Trigger, ' ||
  (select count(*) from cron.job where command like '%' || current_setting('jk.k') || '%') || ' Cron-Jobs, ' ||
  (select count(*) from vault.decrypted_secrets where decrypted_secret like '%' || current_setting('jk.k') || '%') || ' Vault-Secrets';
SQL
}

http_code() {  # $1 = Pfad, weitere Argumente = curl-Optionen
  local path="$1"; shift
  curl -s -o /dev/null -w '%{http_code}' --max-time 15 "$@" "https://$API_DOMAIN$path" || true
}

files_with() {  # Skripte, Websites, Functions und Compose-Dateien, die den Key enthalten
  grep -rlF -- "$1" "$JK_ROOT/scripts" "$JK_ROOT/sites" "$JK_ROOT/functions.env" \
    "$SUPABASE_DIR/volumes/functions" "$SUPABASE_DIR"/*.yml "$JK_ROOT"/*.yml 2>/dev/null || true
}

cmd_check() {
  log "Aktueller Service-Key: role=$(role_of "$SERVICE_ROLE_KEY"), iat=$(iat_of "$SERVICE_ROLE_KEY")"
  signed_with_secret "$SERVICE_ROLE_KEY" && log "passt zu JWT_SECRET" || die "SERVICE_ROLE_KEY passt nicht zu JWT_SECRET"
  [ "$(role_of "$ANON_KEY")" = anon ] || die "ANON_KEY ist kein anon-Key"
  log "In der Datenbank: $(db_count "$SERVICE_ROLE_KEY")"
  local f; f=$(files_with "$SERVICE_ROLE_KEY")
  [ -z "$f" ] || { warn "Dateien mit dem aktuellen Key (werden nicht automatisch geändert):"; echo "$f" | sed 's/^/   /'; }
  if [ -n "${REVOKED_SERVICE_ROLE_KEYS:-}" ]; then
    log "Gesperrte Keys: $(echo "$REVOKED_SERVICE_ROLE_KEYS" | tr ',' '\n' | grep -c .)"
    grep -q JK_REVOKED_KEYS_BEGIN "$tpl" && log "Sperrfilter im Gateway: eingebaut" || warn "Sperrfilter fehlt im Gateway (setup.sh laufen lassen)"
  else
    log "Gesperrte Keys: keine"
  fi
  local pk; pk=$(grep -rlE -- "MII[A-Za-z0-9+/]{60}" "$SUPABASE_DIR/volumes/functions" 2>/dev/null || true)
  [ -z "$pk" ] || { warn "Functions mit fest eingetragenem Firebase-Schlüssel:"; echo "$pk" | sed 's/^/   /'; }
}

cmd_rotate() {
  local old="$SERVICE_ROLE_KEY" new now stamp
  signed_with_secret "$old" || die "SERVICE_ROLE_KEY passt nicht zu JWT_SECRET – Abbruch"
  [ "$(role_of "$old")" = service_role ] || die "SERVICE_ROLE_KEY ist kein service_role-Key"
  case ",${REVOKED_SERVICE_ROLE_KEYS:-}," in *",$old,"*) die "Der aktuelle Key steht schon auf der Sperrliste";; esac

  now=$(date +%s)
  new=$(sign_jwt "{\"role\":\"service_role\",\"iss\":\"supabase\",\"iat\":$now,\"exp\":$((now + 10*365*24*3600))}")
  signed_with_secret "$new" || die "Neuer Key ist fehlerhaft"

  stamp=$(date +%Y%m%d-%H%M%S)
  mkdir -p "$WORK_DIR"
  cp -p "$cfg" "$WORK_DIR/jugendkompass.env.$stamp"
  cp -p "$SUPABASE_DIR/.env" "$WORK_DIR/supabase.env.$stamp"
  cp -p "$tpl" "$WORK_DIR/lds.template.yaml.$stamp"
  log "Sicherung: $WORK_DIR/*.$stamp"

  log "1/4 Datenbank: alten Key durch neuen ersetzen (eine Transaktion)"
  log "    vorher: $(db_count "$old")"
  psql_vps <<SQL
\\o /dev/null
select set_config('jk.old', \$k\$$old\$k\$, false), set_config('jk.new', \$k\$$new\$k\$, false);
\\o
begin;
do \$\$
declare
  o text := current_setting('jk.old');
  n text := current_setting('jk.new');
  r record;
  d text;
begin
  for r in select p.oid from pg_proc p where p.prosrc like '%' || o || '%' loop
    execute replace(pg_get_functiondef(r.oid), o, n);
    raise notice 'Funktion %', r.oid::regprocedure;
  end loop;
  for r in select t.oid, t.tgname, t.tgrelid from pg_trigger t
           where not t.tgisinternal and encode(t.tgargs, 'escape') like '%' || o || '%' loop
    d := pg_get_triggerdef(r.oid);
    execute format('drop trigger %I on %s', r.tgname, r.tgrelid::regclass);
    execute replace(d, o, n);
    raise notice 'Trigger % auf %', r.tgname, r.tgrelid::regclass;
  end loop;
  update cron.job set command = replace(command, o, n) where command like '%' || o || '%';
  for r in select id, name, decrypted_secret from vault.decrypted_secrets
           where decrypted_secret like '%' || o || '%' loop
    perform vault.update_secret(r.id, replace(r.decrypted_secret, o, n));
    raise notice 'Vault-Secret %', r.name;
  end loop;
end
\$\$;
commit;
SQL
  log "    nachher (alter Key): $(db_count "$old")"

  log "2/4 jugendkompass.env: neuer SERVICE_ROLE_KEY, alter Key auf die Sperrliste"
  set_env "$cfg" REVOKED_SERVICE_ROLE_KEYS "${REVOKED_SERVICE_ROLE_KEYS:+$REVOKED_SERVICE_ROLE_KEYS,}$old"
  set_env "$cfg" SERVICE_ROLE_KEY "$new"
  chmod 600 "$cfg"

  log "3/4 setup.sh (supabase/.env + Gateway-Sperrfilter), Stack neu starten"
  bash "$JK_ROOT/scripts/setup.sh" >/dev/null
  stack up -d --wait
  stack restart api-gw
  sleep 20

  log "4/4 Prüfen"
  load_config
  cmd_test

  local f; f=$(files_with "$old")
  [ -z "$f" ] || { warn "Diese Dateien enthalten noch den alten Key:"; echo "$f" | sed 's/^/   /'; }
  cat <<EOF

Fertig. Jetzt noch den neuen Key überall eintragen, wo er außerhalb des Servers
gebraucht wird (anzeigen mit: sudo bash $JK_ROOT/scripts/rotate-service-key.sh show):
  - GitLab: CI/CD-Variable SUPABASE_SERVICE_ROLE_KEY
  - GitHub (solange die alten Repos laufen): Secret SUPABASE_SERVICE_ROLE_KEY
  - lokale .env-Dateien (Tools, Skripte)

Zurück (nur im Notfall): Sicherungen aus $WORK_DIR/*.$stamp zurückkopieren,
setup.sh laufen lassen, Stack neu starten; die DB-Stellen mit "rotate" erneut tauschen.
EOF
}

cmd_test() {
  local rev ok=1 k code
  rev="${REVOKED_SERVICE_ROLE_KEYS:-}"
  [ -n "$rev" ] || die "Keine gesperrten Keys eingetragen"
  for k in ${rev//,/ }; do
    for args in "authorization" "apikey" "query"; do
      case $args in
        authorization) code=$(http_code "/rest/v1/posts?select=id&limit=1" -H "apikey: $ANON_KEY" -H "Authorization: Bearer $k") ;;
        apikey)        code=$(http_code "/auth/v1/admin/users?per_page=1" -H "apikey: $k") ;;
        query)         code=$(http_code "/storage/v1/bucket?apikey=$k") ;;
      esac
      if [ "$code" = 401 ]; then log "alter Key über $args: 401 (gesperrt)"
      else warn "alter Key über $args: $code (erwartet 401)"; ok=0; fi
    done
    code=$(http_code "/storage/v1/bucket" -H "apikey: $ANON_KEY" -H "Authorization: Bearer $k")
    if [ "$code" = 401 ]; then log "alter Key bei Storage: 401 (gesperrt)"
    else warn "alter Key bei Storage: $code (erwartet 401)"; ok=0; fi
  done
  code=$(http_code "/auth/v1/admin/users?per_page=1" -H "apikey: $SERVICE_ROLE_KEY" -H "Authorization: Bearer $SERVICE_ROLE_KEY")
  [ "$code" = 200 ] && log "neuer Key (Auth-Admin): 200" || { warn "neuer Key (Auth-Admin): $code (erwartet 200)"; ok=0; }
  code=$(http_code "/rest/v1/posts?select=id&limit=1" -H "apikey: $ANON_KEY")
  [ "$code" = 200 ] && log "anon-Key (App): 200" || { warn "anon-Key (App): $code (erwartet 200)"; ok=0; }
  [ "$ok" = 1 ] && log "Alles wie erwartet." || die "Prüfung fehlgeschlagen (siehe oben)"
}

case "${1:-}" in
  check)  cmd_check ;;
  rotate) cmd_rotate ;;
  test)   cmd_test ;;
  show)   printf '%s\n' "$SERVICE_ROLE_KEY" ;;
  *) die "Aufruf: rotate-service-key.sh check | rotate | test | show" ;;
esac
