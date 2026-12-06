#!/bin/sh
# Provisiona a distro do teste: Docker Engine, Node >= 22.12, git.
# Idempotente. Executado como root dentro da distro.
set -eu

log() { printf '[%s] %s\n' "$(date +%H:%M:%S)" "$*"; }

if [ ! -f /etc/alpine-release ]; then
  log "ERRO: esta versao do instalador espera Alpine; encontrado outro sistema."
  exit 2
fi
log "alpine: $(cat /etc/alpine-release)  arch: $(uname -m)"

log "apk update"
apk update >/dev/null 2>&1 || true

log "instalando pacotes base (docker, node, git)"
apk add --no-cache bash docker docker-cli-compose git curl jq make \
  nodejs npm tzdata openssl ca-certificates procps >/dev/null

# ---------------------------------------------------------------------- Node
node_major=$(node --version | sed 's/^v\([0-9]*\).*/\1/')
node_minor=$(node --version | sed 's/^v[0-9]*\.\([0-9]*\).*/\1/')
log "node: $(node --version)  npm: $(npm --version)"
if [ "$node_major" -lt 22 ] || { [ "$node_major" -eq 22 ] && [ "$node_minor" -lt 12 ]; }; then
  log "node do apk abaixo de 22.12; instalando build musl oficial"
  ver=$(curl -fsSL https://unofficial-builds.nodejs.org/download/release/index.json \
        | jq -r '[.[] | select(.version|startswith("v22."))][0].version')
  apk add --no-cache xz >/dev/null
  curl -fsSL "https://unofficial-builds.nodejs.org/download/release/${ver}/node-${ver}-linux-x64-musl.tar.xz" -o /tmp/node.tar.xz
  mkdir -p /opt/node
  tar -xJf /tmp/node.tar.xz -C /opt/node --strip-components=1
  rm -f /tmp/node.tar.xz
  ln -sf /opt/node/bin/node /usr/local/bin/node
  ln -sf /opt/node/bin/npm /usr/local/bin/npm
  ln -sf /opt/node/bin/npx /usr/local/bin/npx
  log "node agora: $(node --version)"
fi

# -------------------------------------------------------------------- Docker
# O iptables padrao do Alpine e nftables e nao conversa com o netfilter do
# kernel 5.10 que o WSL2 do Windows 10 entrega:
#   Extension addrtype revision 0 not supported, missing kernel module?
#   iptables v1.8.13 (nf_tables): CHAIN_ADD failed: chain PREROUTING
# Com xtables-legacy o bridge sobe. O Docker resolve `iptables` pelo PATH e
# /usr/sbin vem antes de /sbin, entao os dois caminhos sao trocados.
if ! command -v iptables-legacy >/dev/null 2>&1; then
  log "instalando iptables-legacy"
  apk add --no-cache iptables-legacy >/dev/null
fi
for d in /sbin /usr/sbin; do
  ln -sf /usr/sbin/iptables-legacy "$d/iptables"
  ln -sf /usr/sbin/ip6tables-legacy "$d/ip6tables" 2>/dev/null || true
done
log "iptables: $(iptables -V)"

log "preparando cgroups"
mkdir -p /sys/fs/cgroup
if ! grep -qs cgroup2 /proc/mounts; then
  mount -t cgroup2 none /sys/fs/cgroup 2>/dev/null || log 'aviso: mount cgroup2 falhou'
fi

mkdir -p /srv/librefinance/logs
git config --system --add safe.directory '*' 2>/dev/null || true

log "iniciando o dockerd"
sh "$(dirname "$0")/start-dockerd.sh"
