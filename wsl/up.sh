#!/bin/bash
# Apenas religa os containers existentes (nao clona, nao builda).
# Variaveis: BASE, WORKER
set -euo pipefail

BASE="${BASE:-/srv/librefinance}"
WORKER="${WORKER:-librefinance}"
LOG="$BASE/logs/stack.log"
mkdir -p "$BASE/logs"
log() { printf '[%s] %s\n' "$(date +%H:%M:%S)" "$*" | tee -a "$LOG"; }

if ! docker info >/dev/null 2>&1; then
  log "dockerd parado; iniciando"
  sh "$(dirname "$0")/start-dockerd.sh"
fi

if [ ! -d "$BASE/ncdd" ]; then
  log "ERRO: $BASE/ncdd nao existe; rode install.ps1"
  exit 2
fi

cd "$BASE/ncdd"
log "subindo worker $WORKER"
DB_TYPE=sqlite WORKER_READY_TIMEOUT=600 sh ./dev-worker "$WORKER" up 2>&1 | tail -n 15 | tee -a "$LOG"

log "occ status"
sh ./dev-worker "$WORKER" exec occ status 2>&1 | tee -a "$LOG"
