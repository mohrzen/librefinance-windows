# Decisões de arquitetura

Registro do porquê de cada escolha. Todas foram validadas em uma instalação real
(Windows 10 Pro 22H2, build 19045, i5-8350U, 15,8 GB, Alpine 3.25, Docker 29.10.1).

## 1. PowerShell, não `.exe`

**Decisão:** scripts `.ps1` com atalhos `.cmd` para duplo clique.

O instalador faz três coisas que um binário não simplifica: habilita recursos do
Windows via DISM, importa uma distro WSL e instala um MSI. Nenhuma delas fica
mais fácil dentro de um `.exe`; o binário só empacota as mesmas chamadas.

Contra o `.exe`:

- **SmartScreen e antivírus**: executável não assinado é bloqueado com muito mais
  frequência que um `.ps1`, e o usuário final não consegue auditar o conteúdo.
- **Assinatura**: eliminar o aviso exige certificado de code signing (~US$ 300/ano).
- **Diagnóstico**: quando falha, o script mostra a linha exata; o `.exe` mostra um
  código de erro.
- **Manutenção**: corrigir uma URL de rootfs é um commit; no `.exe` é rebuild e
  redistribuição.

O `.cmd` resolve a usabilidade (duplo clique, sem janela fechando) sem esconder nada.

**Alternativa futura:** se houver demanda por instalação silenciosa em escala,
gerar um `.exe` com Inno Setup **a partir dos mesmos scripts**, mantendo o `.ps1`
como fonte da verdade.

## 2. WSL2 + Docker Engine, não Docker Desktop

Docker Desktop resolveria o daemon, mas:

- exige ~2 GB extras e licença comercial própria para empresas maiores;
- não resolve o problema real: os bind mounts e o `docker.sock` que o
  `proxy-coordinator` do NCDD usa continuam exigindo semântica POSIX.

Com Docker Engine dentro da WSL, o `docker.sock` existe em `/var/run/docker.sock`
como qualquer Linux, e o script `proxy-coordinator.sh` roda sem adaptação.

**Custo:** sem GUI, sem `docker` no PowerShell. O acesso é `wsl -d librefinance`.

## 3. Alpine, não Ubuntu

| | Alpine 3.25 | Ubuntu 24.04 |
| --- | --- | --- |
| rootfs | 4 MB | 101 MB |
| provisionamento | ~5 min | ~8 min |
| Node | 26.13.1 do `apk` | precisa tarball (≥ 22.12) |

Alpine foi a distro validada de ponta a ponta. O ganho de tempo é real no
bootstrap, mas **não** no que domina a instalação: o clone do `nextcloud/server`
com submódulos leva ~16 min nas duas.

O ponto de atenção: o `iptables` do Alpine é nftables, e o kernel 5.10 do WSL2
não aceita a chamada. Ubuntu 24.04 usa `iptables-nft` e provavelmente falharia
igual — o problema é do **kernel**, não da distro. Por isso a correção de
`xtables-legacy` está no `wsl/setup.sh` e não num script específico do Alpine.

**Se quiser migrar para Ubuntu:** o caminho já foi mapeado (rootfs
`ubuntu-24.04-minimal-cloudimg-amd64-root.tar.xz`, que vem em `.tar.xz` e exige
`7zr` porque o `tar.exe` do Windows não tem xz). Não está incluído nesta versão
para não entregar caminho não testado.

## 4. SQLite, não MySQL

O `dev-worker` do NCDD aceita `DB_TYPE=sqlite` e dispensa um container inteiro
(~600 MB de imagem + RAM). O LibreFinance roda as 24 migrações em SQLite sem
ajuste, e o próprio repositório declara testar os três bancos.

**Troca:** para reproduzir o ambiente de CI, use `DB_TYPE=mysql` no `stack.sh`.
Não testado por este instalador.

## 5. Código em `/srv/librefinance`, não em `/mnt/c`

Bind mount de `/mnt/c` (9p) é lento e não preserva permissões POSIX. O entrypoint
do Nextcloud roda `usermod --uid $HOST_UID www-data` e `chown -R www-data`, então
permissão de verdade é requisito. O código vive no ext4 da distro; o acesso pelo
Windows é `\\wsl.localhost\librefinance\srv\librefinance`.

## 6. Instalador idempotente, sem máquina de estados

Cada etapa se detecta sozinha (recurso já habilitado, kernel presente, distro
registrada, Docker instalado, app habilitado). Não há arquivo de estado: rodar o
`install.cmd` de novo após o reinício continua do ponto certo, e rodar depois de
uma instalação completa não faz nada destrutivo.

## 7. `start.cmd` separado do `install.cmd`

Sem systemd (o WSL do Windows 10 não suporta), o `dockerd` não sobe no boot da
distro. O `install.ps1` sobe o daemon, mas depois de cada reinício do Windows é
preciso religar. Separar deixa explícito que "instalar" e "iniciar" são momentos
diferentes.
