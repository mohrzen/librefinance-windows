# Solução de problemas

Todos os comandos assumem a distro padrão (`librefinance`). Ajuste se usou outro
nome no `-DistroName`.

## Onde olhar primeiro

| O quê | Onde |
| --- | --- |
| Log do instalador | `%LOCALAPPDATA%\librefinance-windows\install.log` |
| Log do stack | `\\wsl.localhost\librefinance\srv\librefinance\logs\stack.log` |
| Log do dockerd | `wsl -d librefinance -u root -- tail -50 /var/log/dockerd.log` |
| Log do Nextcloud | `wsl -d librefinance -u root -- docker logs --tail 50 ncdev-librefinance-nextcloud-1` |

Entrar na distro: `wsl -d librefinance`.

## A instalação parou pedindo reinício

Esperado. A habilitação do WSL2 só vale após reiniciar. Reinicie e rode
`install.cmd` de novo — nada é refeito.

## `WSL 2 requer uma atualização para seu componente kernel`

O MSI do kernel não está instalado. O `install.ps1` baixa de
`https://wslstorestorage.blob.core.windows.net/wslblob/wsl_update_x64.msi`.

Se a rede bloquear:

```powershell
# baixe manualmente e instale
msiexec /i wsl_update_x64.msi /qn
# confirme
Test-Path C:\Windows\System32\lxss\tools\kernel
```

## `wsl --install` retorna exit `-1`

O Windows 10 traz `wsl.exe` 1.0, que não baixa distro pela Store nem aceita
`--version`. Este instalador não usa `--install`: ele importa o rootfs do Alpine
com `wsl --import`. Se você tentou `wsl --install` na mão, ignore e use o
`install.cmd`.

## `Acesso negado` ao rodar `wsl` de dentro de um agente/IDE

Sintoma de sandbox de processo (o `wsl.exe` usa named pipes). Rode o instalador
num terminal normal do Windows, não dentro de um agente confinado.

## Docker não sobe: `addrtype revision 0 not supported`

```
failed to register "bridge" driver: failed to add jump rules to ipv4 NAT table:
iptables v1.8.13 (nf_tables): CHAIN_ADD failed: No such file or directory
```

Causa: `iptables` sobre nftables do Alpine contra o kernel 5.10 do WSL2.
O `wsl/setup.sh` já corrige. Para conferir:

```sh
wsl -d librefinance -u root -- sh -c 'iptables -V'
# esperado: iptables v1.8.13 (legacy)
```

Se aparecer `(nf_tables)`, refaça o trecho:

```sh
apk add iptables-legacy
ln -sf /usr/sbin/iptables-legacy /usr/sbin/iptables
ln -sf /usr/sbin/ip6tables-legacy /usr/sbin/ip6tables
pkill dockerd; sleep 2; nohup dockerd >/var/log/dockerd.log 2>&1 &
```

Atenção: trocar só `/sbin/iptables` **não** basta — o Docker resolve `iptables`
pelo `PATH` e `/usr/sbin` vem antes.

## `502 Bad Gateway` no navegador

O `nginx` sobe antes do `php-fpm`. Na primeira instalação o entrypoint ainda roda
o cron inicial. Aguarde 1–2 min e recarregue.

Se persistir:

```powershell
wsl -d librefinance -u root -- docker exec ncdev-librefinance-nextcloud-1 sh -c 'ps aux | grep php-fpm'
wsl -d librefinance -u root -- docker logs --tail 30 ncdev-librefinance-nextcloud-1
```

## `ERR_CERT_AUTHORITY_INVALID`

```powershell
.\scripts\trust-ca.ps1
```

Depois feche **todos** os processos do navegador (não basta fechar a aba):

```powershell
Get-Process chrome, msedge -ErrorAction SilentlyContinue | Stop-Process -Force
```

Firefox: `about:config` → `security.enterprise_roots.enabled = true`.

## `bad interpreter: /bin/sh^M`

O repositório foi clonado no Windows com `core.autocrlf=true`, convertendo os
`.sh` para CRLF. Clone dentro da WSL:

```sh
git clone https://github.com/LibreCodeCoop/nextcloud-docker-development
```

Este repositório tem `.gitattributes` justamente para não sofrer disso.

## `mkdir: not found` / `mv: not found` no build

O `npm run build` do LibreFinance usa utilitários POSIX. Rode dentro da WSL, não
no PowerShell/Git Bash:

```sh
wsl -d librefinance -u root -- bash -lc 'cd /srv/librefinance/ncdd/.workers/librefinance/volumes/nextcloud/apps-extra/librefinance && npm run build'
```

## Docker parou depois de reiniciar o Windows

Esperado: sem systemd o daemon não sobe sozinho. Rode `start.cmd`.

## `no space left on device`

O stack usa ~5 GB (imagens 2,2 GB + projeto 1 GB + vhdx 3,7 GB). Libere espaço ou
mova o `-InstallRoot` para outro disco:

```powershell
.\install.ps1 -InstallRoot D:\librefinance
```

## Como recomeçar do zero

```powershell
.\uninstall.cmd          # remove distro, arquivos e CA
.\install.cmd            # instala de novo
```

Para refazer só a distro, mantendo os arquivos baixados:

```powershell
.\install.ps1 -ForceDistroReinstall
```
