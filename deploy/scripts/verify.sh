#!/usr/bin/env bash
# External smoke test of the site, the API and the Gedocs demo. It only sends GET, HEAD and OPTIONS
# requests to public URLs, so it spends no model quota. Runs from any machine with curl.
#
# Usage:  bash deploy/scripts/verify.sh yourdomain.com
#         DOMAIN=yourdomain.com bash deploy/scripts/verify.sh
# Optional: API_HOST (default api.<domain>), GEDOCS_HOST (default gedocs.<domain>, empty skips it).
# Exit:   0 when every check passed, 1 when one failed, 2 when the domain is missing.
# See docs/maintenance.md.

set -u

DOMAIN="${1:-${DOMAIN:-}}"
if [ -z "$DOMAIN" ]; then
  echo "Usage: bash verify.sh yourdomain.com" >&2
  exit 2
fi
API_HOST="${API_HOST:-api.$DOMAIN}"
GEDOCS_HOST="${GEDOCS_HOST-gedocs.$DOMAIN}"

failures=0
check() { # check NAME GOT EXPECTED
  if [ "$2" = "$3" ]; then
    printf '  [ OK ]  %s\n' "$1"
  else
    printf '  [FAIL]  %s (got: %s, expected: %s)\n' "$1" "$2" "$3"
    failures=$((failures + 1))
  fi
}
status() { curl -s -o /dev/null -w '%{http_code}' --max-time 15 "$@"; }
has() { # has PATTERN HEADERS: yes, no, or no-response (so a dead server is never a pass)
  if [ -z "$2" ]; then
    echo no-response
  elif grep -qi -- "$1" <<<"$2"; then
    echo yes
  else
    echo no
  fi
}
only_if() { # only_if STATUSES HEADERS VALUE: VALUE only when the status line matches STATUSES
  local code
  code=$(head -n 1 <<<"$2" | tr -d '\r' | awk '{print $2}')
  if [[ "$code" =~ ^($1)$ ]]; then
    echo "$3"
  else
    echo "not-evaluable($code)"
  fi
}

printf 'Checking %s, %s %s\n' "$DOMAIN" "$API_HOST" "$GEDOCS_HOST"

printf '\n== Site ==\n'
check "GET / answers 200" "$(status "https://$DOMAIN/")" 200
check "GET /es/ answers 200" "$(status "https://$DOMAIN/es/")" 200
check "GET /en/ answers 200" "$(status "https://$DOMAIN/en/")" 200
check "unknown path answers 404" "$(status "https://$DOMAIN/no-such-page")" 404
check "www redirects to the apex (301)" \
  "$(curl -s -o /dev/null -w '%{http_code} %{redirect_url}' --max-time 15 "https://www.$DOMAIN/es/")" \
  "301 https://$DOMAIN/es/"
headers=$(curl -sI --max-time 15 "https://$DOMAIN/es/")
check "Content-Security-Policy is present" "$(has '^content-security-policy:' "$headers")" yes
check "X-Frame-Options is DENY" "$(has '^x-frame-options: *deny' "$headers")" yes
check "Strict-Transport-Security is present" "$(has '^strict-transport-security:' "$headers")" yes

printf '\n== API ==\n'
check "GET /health answers 200" "$(status "https://$API_HOST/health")" 200
headers=$(curl -si --max-time 15 "https://$API_HOST/health")
check "no Server header" "$(only_if 200 "$headers" "$(has '^server:' "$headers")")" no
check "Strict-Transport-Security is present" "$(has '^strict-transport-security:' "$headers")" yes
check "/docs is closed (404)" "$(status "https://$API_HOST/docs")" 404
check "/openapi.json is closed (404)" "$(status "https://$API_HOST/openapi.json")" 404
code=$(status "http://$API_HOST/health")
if [ "$code" = 301 ] || [ "$code" = 308 ]; then
  code=redirect
fi
check "http redirects to https" "$code" redirect
headers=$(curl -si --max-time 15 -X OPTIONS "https://$API_HOST/api/chat" \
  -H "Origin: https://$DOMAIN" -H "Access-Control-Request-Method: POST")
check "CORS allows https://$DOMAIN" "$(has "^access-control-allow-origin: https://$DOMAIN" "$headers")" yes
headers=$(curl -si --max-time 15 -X OPTIONS "https://$API_HOST/api/chat" \
  -H "Origin: https://evil.example" -H "Access-Control-Request-Method: POST")
check "CORS refuses another origin" \
  "$(only_if '200|204|400' "$headers" "$(has '^access-control-allow-origin:' "$headers")")" no

if [ -n "$GEDOCS_HOST" ]; then
  printf '\n== Gedocs demo ==\n'
  check "GET /login answers 200" "$(status "https://$GEDOCS_HOST/login")" 200
fi

echo
if [ "$failures" -eq 0 ]; then
  echo "Result: everything passed."
else
  echo "Result: $failures check(s) failed."
fi
[ "$failures" -eq 0 ]
