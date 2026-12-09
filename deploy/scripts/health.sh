#!/usr/bin/env bash
# Read-only health check of the server that runs the API and the shared proxy. It changes nothing.
#
# Usage:  bash ~/portfolio/deploy/scripts/health.sh
# Output: [ OK ] / [WARN] / [FAIL] for each check and a summary at the end.
# Exit:   0 when nothing failed, 1 otherwise.
#
# Domains are read from deploy/proxy/.env (API_DOMAIN and GEDOCS_DOMAIN), so this file holds no
# real value. Override with: API_CONTAINER, STATE_VOLUME, API_DOMAIN, GEDOCS_DOMAIN, ENV_PROXY.
# See docs/maintenance.md.

set -u

API_CONTAINER="${API_CONTAINER:-api-api-1}"
STATE_VOLUME="${STATE_VOLUME:-api_api_state}"
ENV_PROXY="${ENV_PROXY:-$HOME/portfolio/deploy/proxy/.env}"

read_var() { # read_var NAME FILE: value without quotes or spaces
  [ -r "$2" ] || return 0
  grep -E "^$1=" "$2" | head -n 1 | cut -d= -f2- | tr -d "\"' \r"
}

API_DOMAIN="${API_DOMAIN:-$(read_var API_DOMAIN "$ENV_PROXY")}"
GEDOCS_DOMAIN="${GEDOCS_DOMAIN:-$(read_var GEDOCS_DOMAIN "$ENV_PROXY")}"

failures=0
warnings=0
ok() { printf '  [ OK ]  %s\n' "$*"; }
warn() {
  printf '  [WARN]  %s\n' "$*"
  warnings=$((warnings + 1))
}
fail() {
  printf '  [FAIL]  %s\n' "$*"
  failures=$((failures + 1))
}
info() { printf '          %s\n' "$*"; }
title() { printf '\n== %s ==\n' "$*"; }

printf 'Health check: %s UTC  |  %s\n' "$(date -u '+%Y-%m-%d %H:%M')" "$(uptime -p 2>/dev/null)"

title "Disk"
used=$(df --output=pcent / | tail -n 1 | tr -dc '0-9')
if [ -z "$used" ]; then
  warn "could not read the disk usage"
elif [ "$used" -ge 85 ]; then
  fail "disk at ${used}% (clean now: docs/maintenance.md, incidents)"
elif [ "$used" -ge 70 ]; then
  warn "disk at ${used}% (remove old images and logs)"
else
  ok "disk at ${used}%"
fi

title "Memory and swap"
available=$(free -m | awk '/^Mem:/ {print $7}')
swap_used=$(free -m | awk '/^Swap:/ {if ($2 > 0) print int($3 * 100 / $2); else print 0}')
if [ "${available:-0}" -lt 200 ]; then
  fail "available memory ${available} MiB (containers may be killed)"
elif [ "${available:-0}" -lt 400 ]; then
  warn "available memory ${available} MiB"
else
  ok "available memory ${available} MiB"
fi
if [ "${swap_used:-0}" -ge 50 ]; then
  warn "swap ${swap_used}% used (the instance is short of memory)"
else
  ok "swap ${swap_used}% used"
fi

docker_ready=false
api_exists=false
if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
  docker_ready=true
fi

title "Containers"
if [ "$docker_ready" = true ]; then
  while IFS='|' read -r name status; do
    [ -z "$name" ] && continue
    case "$status" in
      *unhealthy*) warn "$name: $status" ;;
      Exited* | Restarting* | Created* | Dead*) fail "$name: $status" ;;
      Up*) ok "$name: $status" ;;
      *) warn "$name: $status" ;;
    esac
  done < <(docker ps -a --format '{{.Names}}|{{.Status}}')

  if docker inspect "$API_CONTAINER" >/dev/null 2>&1; then
    api_exists=true
    health=$(docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' "$API_CONTAINER")
    if [ "$health" = "healthy" ]; then
      ok "API ($API_CONTAINER) is healthy"
    else
      fail "API ($API_CONTAINER) health: $health"
    fi
    info "image: $(docker inspect -f '{{.Config.Image}}' "$API_CONTAINER")"
    if docker inspect -f '{{.HostConfig.LogConfig.Config}}' "$API_CONTAINER" | grep -q 'max-size'; then
      ok "log rotation is set on the API container"
    else
      warn "no log rotation on the API container (/etc/docker/daemon.json, then recreate it)"
    fi
  else
    fail "container $API_CONTAINER does not exist"
  fi

  if docker volume inspect "$STATE_VOLUME" >/dev/null 2>&1; then
    ok "state volume $STATE_VOLUME exists (never prune it)"
  else
    warn "state volume $STATE_VOLUME not found (check docker volume ls)"
  fi

  printf '\n  Docker disk usage:\n'
  docker system df 2>/dev/null | sed 's/^/    /'
else
  fail "docker is not available to this user"
fi

title "Operating system"
if [ -f /var/run/reboot-required ]; then
  warn "a reboot is pending (do it in the maintenance window)"
else
  ok "no reboot pending"
fi
upgradable=$(apt list --upgradable 2>/dev/null | grep -vc '^Listing' || true)
if [ "${upgradable:-0}" -gt 0 ]; then
  warn "${upgradable} package(s) to upgrade (monthly window; security fixes sooner)"
else
  ok "no pending packages"
fi
if systemctl is-enabled unattended-upgrades >/dev/null 2>&1; then
  ok "unattended-upgrades is enabled"
else
  warn "unattended-upgrades is NOT enabled"
fi

title "Certificates"
if [ -z "${API_DOMAIN}${GEDOCS_DOMAIN}" ]; then
  warn "no domains: check $ENV_PROXY or pass API_DOMAIN and GEDOCS_DOMAIN"
elif ! command -v openssl >/dev/null 2>&1; then
  warn "openssl is not installed"
else
  for domain in $API_DOMAIN $GEDOCS_DOMAIN; do
    expires=$(echo | timeout 10 openssl s_client -servername "$domain" -connect "$domain:443" 2>/dev/null |
      openssl x509 -noout -enddate 2>/dev/null | cut -d= -f2)
    if [ -z "$expires" ]; then
      fail "$domain: could not read the certificate"
      continue
    fi
    days=$((($(date -d "$expires" +%s) - $(date +%s)) / 86400))
    if [ "$days" -lt 10 ]; then
      fail "$domain: expires in ${days} days (Caddy should have renewed it)"
    elif [ "$days" -lt 21 ]; then
      warn "$domain: expires in ${days} days"
    else
      ok "$domain: expires in ${days} days"
    fi
  done
fi

title "Retention job (last 36 h)"
retention=$(journalctl -t portfolio-retention --since "36 hours ago" --no-pager -o cat 2>/dev/null)
last_line=$(printf '%s\n' "$retention" | tail -n 1)
if [ -z "$retention" ]; then
  warn "no record of the retention job (check crontab -l)"
elif printf '%s' "$last_line" | grep -qF '"msg": "chat_log_purged"'; then
  ok "last run: $last_line"
else
  # Covers chat_log_purge_failed, retention_database_url_not_set and a job that never started.
  fail "the last run did not report chat_log_purged: $last_line"
fi
if printf '%s\n' "$retention" | grep -qF '"msg": "chat_log_purge_incomplete"'; then
  warn "chat_log_purge_incomplete: rows are left, run the job again"
fi

title "API events (last 24 h)"
if [ "$api_exists" = true ]; then
  events=$(docker logs --since 24h "$API_CONTAINER" 2>&1)
  count() { printf '%s\n' "$events" | grep -cF "\"msg\": \"$1\"" || true; }
  check_event() { # check_event warn|fail EVENT HINT
    local found
    found=$(count "$2")
    if [ "$found" -gt 0 ]; then
      "$1" "$2: $found ($3)"
    else
      ok "$2: 0"
    fi
  }

  info "chats completed: $(count chat_completed)"
  info "visitor quota reached: $(count visitor_model_quota_reached)"
  info "token budget warnings: $(count budget_used)"
  check_event fail provider_request_failed "retired model, wrong model name or bad key"
  check_event warn provider_failed "Groq quota or outage"
  check_event warn guard_unavailable "GUARD_MODEL fails, messages pass unchecked by it"
  check_event warn prompt_leak_blocked "an answer tried to reveal the instructions"
  check_event warn chat_log_failed "check Neon and DATABASE_URL"
  check_event warn chat_log_task_failed "the log writer crashed"
  check_event warn chat_log_dropped "rows lost, the database is slow or down"
  check_event warn state_save_failed "the state volume is not writable"
  check_event warn state_load_failed "the state file was unreadable"
  check_event warn unhandled_error "read the log by request_id"
else
  warn "could not read the API log"
fi

printf '\nSummary: %d failure(s), %d warning(s)\n' "$failures" "$warnings"
[ "$failures" -eq 0 ]
