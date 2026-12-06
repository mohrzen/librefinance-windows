# LibreFinance no Windows

Instalador para **testar o [LibreFinance](https://github.com/LibreCodeCoop/librefinance)
em uma máquina Windows** — sem Linux, sem Docker Desktop e sem WSL configurado à mão.

O componente pesado é o [`nextcloud-docker-development`](https://github.com/LibreCodeCoop/nextcloud-docker-development)
(NCDD). Este repositório automatiza o que ele exige: WSL2, Docker Engine, Node,
clone dos dois repositórios, build do frontend e habilitação do app.

> **Status:** ambiente de desenvolvimento, não de produção. O LibreFinance é um
> *development preview*; roda com SQLite, senha `admin` e certificado autoassinado.

## Instalação

1. Baixe este repositório (`git clone` ou *Download ZIP*) e extraia.
2. Clique com o botão direito em **`install.cmd`** → **Executar como administrador**.
3. Se ele pedir **reinício**, reinicie e rode o `install.cmd` de novo — o
   instalador é idempotente e continua de onde parou.
4. Abra <https://ncdev-librefinance.localhost> — usuário `admin`, senha `admin`.

Tempo: ~2 min até o reinício, **20–30 min** na primeira subida (o Nextcloud master
e seus submódulos são clonados dentro do container).

### Pela linha de comando

```powershell
.\install.ps1                        # instalação padrão
.\install.ps1 -Worker dev            # hostname ncdev-dev.localhost
.\install.ps1 -StackBase /srv/outro  # onde os repositórios ficam dentro da WSL
.\install.ps1 -SkipStack             # prepara o ambiente sem subir o stack
.\install.ps1 -InstallRoot D:\nc     # vhdx, rootfs e logs em outro disco
.\install.ps1 -ForceDistroReinstall  # refaz a distro do zero
```

## Requisitos

| Item | Mínimo | Observação |
| --- | --- | --- |
| Windows | 10 21H2 (19044) ou 11, 64-bit | testado em Windows 10 Pro 22H2 |
| Permissão | administrador (UAC) | DISM e kernel do WSL2 exigem |
| Disco | 12 GB livres | o stack ocupa ~5 GB |
| RAM | 8 GB (16 recomendado) | Docker + Nextcloud + build |
| Firmware | VT-x/AMD-V habilitado | verificado pelo instalador |

## O que o instalador faz

| Etapa | Ação |
| --- | --- |
| 1 | Confere Windows, virtualização, disco e portas 80/443 |
| 2 | Habilita `Microsoft-Windows-Subsystem-Linux` e `VirtualMachinePlatform` (pede reinício) |
| 3 | Instala o **kernel do WSL2** (`wsl_update_x64.msi`) — não vem com o Windows |
| 4 | Importa o **Alpine 3.25** (rootfs de 4 MB) como distro WSL2 |
| 5 | Instala **Docker Engine**, **Node 22+** e git dentro da distro |
| 6 | Corrige o `iptables` para o kernel do WSL2 (ver *Problemas comuns*) |
| 7 | Clona NCDD + LibreFinance, roda `npm ci` e `npm run build` |
| 8 | Sobe o stack com SQLite e habilita o app (`occ app:enable librefinance`) |

## Operação

| Comando | O que faz |
| --- | --- |
| `start.cmd` | religa o dockerd e os containers após reiniciar o Windows |
| `stop.cmd` | para os containers (mantém código e banco) |
| `uninstall.cmd` | remove a distro, os arquivos e o certificado da CA |
| `scripts\trust-ca.ps1` | confia na CA do proxy para acabar com o aviso de certificado |

Depois de reiniciar o Windows é **obrigatório** rodar `start.cmd`: a distro volta
parada e, sem systemd, o Docker não sobe sozinho.

## Certificado

O proxy do NCDD usa uma CA própria, gerada na primeira subida. O navegador avisa
até você confiar nela:

```powershell
.\scripts\trust-ca.ps1
```

Depois **feche todas as janelas do navegador** — Chrome e Edge leem a store de
certificados só na inicialização. Firefox é caso à parte: ative
`security.enterprise_roots.enabled` em `about:config`.

Se o volume `librecode-dev-proxy-certs` for recriado, a CA muda e é preciso rodar
o script de novo.

## Por que PowerShell e não um `.exe`?

Decisão registrada em [docs/DECISIONS.md](docs/DECISIONS.md). Resumo:

| Critério | `.exe` | PowerShell |
| --- | --- | --- |
| SmartScreen / antivírus | binário não assinado é bloqueado com frequência | alerta, mas o script é auditável |
| Assinatura de código | certificado pago (~US$ 300/ano) | não se aplica |
| Transparência | caixa fechada | texto legível |
| Atualização | republicar o binário | `git pull` |
| O trabalho real | DISM + `wsl --import` + MSI | idêntico |

O instalador orquestra comandos nativos e **exige reinício** — um `.exe` não
elimina nenhuma dessas etapas, só esconde o que está sendo executado. O `install.cmd`
dá o duplo clique sem esconder o código.

## Problemas comuns

| Sintoma | Causa e solução |
| --- | --- |
| `WSL 2 requer uma atualização para seu componente kernel` | falta o MSI do kernel. O instalador baixa; se falhar, instale `wsl_update_x64.msi` à mão e reinicie |
| `wsl --install` falha com exit `-1` | o Windows 10 traz `wsl.exe` 1.0, que não baixa distro. Este instalador importa o rootfs direto |
| `bad interpreter: /bin/sh^M` | clone feito no Windows com `core.autocrlf=true`. Abra o terminal dentro da WSL, não no PowerShell |
| `mkdir: not found` no build | `npm run build` do LibreFinance usa `mkdir -p`/`mv`, que são POSIX. Rode dentro da WSL |
| `iptables ... addrtype revision 0 not supported` | `iptables` nftables do Alpine contra o kernel 5.10 do WSL2. O instalador troca para `xtables-legacy` |
| `502 Bad Gateway` logo após subir | o `php-fpm` ainda não assumiu; aguarde 1–2 min |
| `ERR_CERT_AUTHORITY_INVALID` | rode `scripts\trust-ca.ps1` e reinicie o navegador por completo |
| Docker para depois de reiniciar | esperado sem systemd: use `start.cmd` |

Detalhes e diagnósticos em [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md).

## Limitações conhecidas

- **SQLite** apenas; MySQL/MariaDB/PostgreSQL não foram testados por este instalador.
- **Sem Docker Desktop**: sem GUI, sem `docker` no PowerShell (use `wsl -d librefinance`).
- **Windows 10 exige a correção de `iptables`**: o kernel 5.10 do WSL2 não aceita
  o nftables que o Alpine 3.25 traz. Em versões novas do WSL (kernel 6.x) isso
  tende a desaparecer.
- **Não cobre**: Xdebug, profiles opcionais (eurooffice, playwright, signal,
  whatsapp), múltiplos workers simultâneos, `composer test:unit` e a suíte Playwright.

## Estrutura

```
install.cmd / install.ps1     entrada e orquestração
start.cmd   / start.ps1       religar após reboot
stop.ps1 / uninstall.ps1      parar / remover
lib/
  Common.ps1                  logging, elevação, helpers
  Preflight.ps1               checagens de ambiente
  WindowsFeatures.ps1         DISM: WSL2 + VirtualMachinePlatform
  Distro.ps1                  kernel, import do Alpine, wsl.conf
  Stack.ps1                   dockerd, clone/build/up, verificação HTTP
wsl/
  setup.sh                    Docker Engine + Node + correção de iptables
  start-dockerd.sh            sobe o daemon (sem systemd)
  stack.sh                    instalação completa do stack
  up.sh                       apenas religa containers
scripts/trust-ca.ps1          confia na CA do proxy
docs/                         decisões e troubleshooting
```

## Licença

A definir pelos mantenedores. O LibreFinance é AGPL-3.0-or-later; este
instalador apenas o consome.
