#!/bin/sh
# Sobe o dockerd se ainda nao estiver rodando. Sem systemd na WSL ele nao sobe sozinho.
# Saida: DOCKER_OK <versao> ou DOCKER_FAIL + fim do log.

if docker info >/dev/null 2>&1; then
  echo "DOCKER_OK $(docker version --format '{{.Server.Version}}')"
  exit 0
fi

echo "iniciando dockerd"
nohup dockerd >/var/log/dockerd.log 2>&1 &

i=0
while [ "$i" -lt 45 ]; do
  if docker info >/dev/null 2>&1; then
    echo "DOCKER_OK $(docker version --format '{{.Server.Version}}')"
    exit 0
  fi
  i=$((i + 1))
  sleep 2
done

echo "DOCKER_FAIL"
tail -n 20 /var/log/dockerd.log 2>/dev/null
exit 10
