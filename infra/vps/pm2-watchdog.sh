#!/usr/bin/env bash
set -u

LOG_FILE="/var/www/ahlafors-bryggerier/shared/logs/pm2-watchdog.log"
LOCK_FILE="/tmp/ahlafors-pm2-watchdog.lock"
PM2_SERVICE="pm2-deploy"

DOMAINS=(
  "https://ahlaforsfabriker.se/"
  "https://ahlaforsgym.se/"
  "https://ahlaforsbryggerier.se/"
)

PORTS=(
  "3000"
  "3001"
  "3002"
)

mkdir -p "$(dirname "$LOG_FILE")"

log() {
  printf '%s %s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" "$*" >> "$LOG_FILE"
}

check_port() {
  local port="$1"
  curl -fsS -I --max-time 8 "http://127.0.0.1:${port}/" >/dev/null 2>&1
}

check_domain() {
  local url="$1"
  curl -fsS -I --max-time 12 "$url" >/dev/null 2>&1
}

collect_failures() {
  local failed=0

  if ! systemctl is-active --quiet "$PM2_SERVICE"; then
    log "FAIL service $PM2_SERVICE is not active"
    failed=1
  fi

  for port in "${PORTS[@]}"; do
    if ! check_port "$port"; then
      log "FAIL local port $port"
      failed=1
    fi
  done

  for domain in "${DOMAINS[@]}"; do
    if ! check_domain "$domain"; then
      log "FAIL public URL $domain"
      failed=1
    fi
  done

  return "$failed"
}

restart_pm2_service() {
  log "ACTION restarting $PM2_SERVICE"
  sudo -n systemctl restart "$PM2_SERVICE" >> "$LOG_FILE" 2>&1
}

(
  flock -n 9 || exit 0

  if collect_failures; then
    exit 0
  fi

  restart_pm2_service
  sleep 10

  if collect_failures; then
    log "RECOVERY ok"
    exit 0
  fi

  log "RECOVERY failed"
  exit 1
) 9>"$LOCK_FILE"
