#!/bin/bash
# Clona o NCDD e o LibreFinance, builda o frontend, sobe o stack e habilita o app.
# Variaveis: BASE, WORKER, NCDD_REF, LIBRE_REF
set -euo pipefail

BASE="${BASE:-/srv/librefinance}"
WORKER="${WORKER:-librefinance}"
NCDD_REF="${NCDD_REF:-main}"
LIBRE_REF="${LIBRE_REF:-main}"
NCDD_REPO="${NCDD_REPO:-https://github.com/LibreCodeCoop/nextcloud-docker-development}"
LIBRE_REPO="${LIBRE_REPO:-https://github.com/LibreCodeCoop/librefinance}"

LOG="$BASE/logs/stack.log"
mkdir -p "$BASE/logs"
log() { printf '[%s] %s\n' "$(date +%H:%M:%S)" "$*" | tee -a "$LOG"; }

log "BASE=$BASE WORKER=$WORKER NCDD_REF=$NCDD_REF LIBRE_REF=$LIBRE_REF"

# ------------------------------------------------------------------- docker
if ! docker info >/dev/null 2>&1; then
  log "dockerd parado; iniciando"
  sh "$(dirname "$0")/start-dockerd.sh"
fi
log "docker $(docker version --format '{{.Server.Version}}') / compose $(docker compose version --short 2>/dev/null || echo '?')"

# --------------------------------------------------------------- repositorios
cd "$BASE"
if [ ! -d ncdd/.git ]; then
  log "clonando nextcloud-docker-development"
  git clone --depth 1 --branch "$NCDD_REF" "$NCDD_REPO" ncdd
else
  log "ncdd presente ($(git -C ncdd rev-parse --short HEAD))"
fi

APPS="$BASE/ncdd/.workers/$WORKER/volumes/nextcloud/apps-extra"
mkdir -p "$APPS"
if [ ! -d "$APPS/librefinance/.git" ]; then
  log "clonando librefinance"
  git clone --depth 1 --branch "$LIBRE_REF" "$LIBRE_REPO" "$APPS/librefinance"
else
  log "librefinance presente ($(git -C "$APPS/librefinance" rev-parse --short HEAD))"
fi

# --------------------------------------------------------------------- build
cd "$APPS/librefinance"
if [ ! -d node_modules ]; then
  log "npm ci"
  npm ci --include=dev --no-audit --no-fund 2>&1 | tail -n 5 | tee -a "$LOG"
fi
log "npm run build"
npm run build 2>&1 | tail -n 12 | tee -a "$LOG"
log "artefatos: $(ls js css 2>/dev/null | tr '\n' ' ')"
chown -R 1000:1000 "$APPS/librefinance" 2>/dev/null || true

# -------------------------------------------------------------------- stack
cd "$BASE/ncdd"
log "subindo containers (primeira vez clona o Nextcloud master: 15-20 min)"
DB_TYPE=sqlite WORKER_READY_TIMEOUT=1800 sh ./dev-worker "$WORKER" up 2>&1 | tail -n 25 | tee -a "$LOG"

log "occ status"
sh ./dev-worker "$WORKER" exec occ status 2>&1 | tee -a "$LOG"

log "habilitando librefinance"
sh ./dev-worker "$WORKER" exec occ app:enable librefinance 2>&1 | tee -a "$LOG" || log "app:enable retornou erro (pode ja estar habilitado)"

log "apps habilitados"
sh ./dev-worker "$WORKER" exec occ app:list --enabled 2>&1 | grep -i librefinance | tee -a "$LOG" || true

# ---------------------------------------------------------------- verificacao
URL="https://ncdev-$WORKER.localhost"
log "verificando $URL/status.php"
for i in $(seq 1 30); do
  code=$(curl -sk -o /dev/null -w '%{http_code}' --max-time 5 "$URL/status.php" || echo 000)
  if [ "$code" = "200" ]; then
    log "STATUS_OK 200"
    break
  fi
  sleep 5
done
curl -sk --max-time 10 "$URL/status.php" | head -c 300 | tee -a "$LOG" || true
echo | tee -a "$LOG"
log "fim"
