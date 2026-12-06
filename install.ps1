<#
.SYNOPSIS
    Instala o LibreFinance (app do Nextcloud) para testes em uma maquina Windows.

.DESCRIPTION
    Habilita WSL2, importa uma distro Alpine, instala Docker Engine e Node,
    clona nextcloud-docker-development e librefinance, builda o frontend,
    sobe o stack com SQLite e habilita o app.

    Idempotente: rode de novo depois de um reinicio e ele continua de onde parou.

.PARAMETER DistroName
    Nome da distro no WSL. Padrao: librefinance.

.PARAMETER InstallRoot
    Onde ficam o rootfs, o vhdx e os logs no Windows. Padrao: C:\librefinance.

.PARAMETER Worker
    Id do worker do dev-worker do NCDD. Define o hostname ncdev-<worker>.localhost.

.EXAMPLE
    .\install.ps1
    Instalacao padrao.

.EXAMPLE
    .\install.ps1 -Worker dev -SkipStack
    Prepara o ambiente sem subir o stack.
#>
[CmdletBinding()]
param(
    [string]$DistroName = 'librefinance',
    [string]$InstallRoot = 'C:\librefinance',
    [string]$Worker = 'librefinance',
    [string]$StackBase = '/srv/librefinance',
    [string]$NcddRef = 'main',
    [string]$LibreRef = 'main',
    [switch]$SkipStack,
    [switch]$ForceDistroReinstall,
    [switch]$NoPause
)

$ErrorActionPreference = 'Stop'
$repoRoot = $PSScriptRoot

. (Join-Path $repoRoot 'lib\Common.ps1')
. (Join-Path $repoRoot 'lib\Preflight.ps1')
. (Join-Path $repoRoot 'lib\WindowsFeatures.ps1')
. (Join-Path $repoRoot 'lib\Distro.ps1')
. (Join-Path $repoRoot 'lib\Stack.ps1')

$logDir = Join-Path $env:LOCALAPPDATA 'librefinance-windows'
$logPath = Join-Path $logDir 'install.log'
Initialize-Log -Path $logPath

function Wait-Exit {
    param([int]$Code)
    if (-not $NoPause -and $Host.Name -eq 'ConsoleHost') {
        Write-Host ''
        Read-Host 'Pressione Enter para fechar'
    }
    exit $Code
}

function Show-RebootInstructions {
    Write-Host ''
    Write-Warn 'O Windows precisa reiniciar para ativar o WSL2.'
    Write-Host ''
    Write-Host '  1. Reinicie agora'
    Write-Host '  2. Rode este instalador de novo (ele continua de onde parou)'
    Write-Host ''
    Write-Host ('  Log: {0}' -f $logPath)
}

Write-Host ''
Write-Host '  LibreFinance no Windows - instalador' -ForegroundColor Cyan
Write-Host '  Nextcloud 36 dev + app librefinance via WSL2/Docker' -ForegroundColor DarkGray
Write-Host ''

# ------------------------------------------------------------------ elevacao
$elevationDisabled = ($env:LIBREFINANCE_NO_ELEVATE -eq '1')
if (-not (Test-Admin) -and -not $elevationDisabled) {
    Write-Log 'elevando para administrador (UAC)'
    $argLine = '-NoProfile -ExecutionPolicy Bypass -File "{0}" -DistroName "{1}" -InstallRoot "{2}" -Worker "{3}" -StackBase "{4}" -NcddRef "{5}" -LibreRef "{6}"' -f `
        $PSCommandPath, $DistroName, $InstallRoot, $Worker, $StackBase, $NcddRef, $LibreRef
    if ($SkipStack) { $argLine += ' -SkipStack' }
    if ($ForceDistroReinstall) { $argLine += ' -ForceDistroReinstall' }
    try {
        Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList $argLine | Out-Null
    } catch {
        Write-Fail 'Elevação cancelada. Clique com o botão direito em install.cmd e escolha "Executar como administrador".'
        Wait-Exit 1
    }
    exit 0
}

try {
    Invoke-Preflight -InstallRoot $InstallRoot

    # --------------------------------------------------------- recursos do Windows
    Write-Step 'Habilitando WSL2'
    $rebootNeeded = Install-WindowsFeatures
    if ($rebootNeeded) {
        Show-RebootInstructions
        Wait-Exit 0
    }

    # ------------------------------------------------------------------- kernel
    Write-Step 'Kernel do WSL2'
    Install-WslKernel -InstallRoot $InstallRoot

    # -------------------------------------------------------------------- distro
    Write-Step 'Distro do WSL2'
    Install-Distro -DistroName $DistroName -InstallRoot $InstallRoot -Force:$ForceDistroReinstall
    Set-WslConfiguration -DistroName $DistroName

    if (-not (Test-WslReady -DistroName $DistroName)) {
        throw ("A distro {0} não respondeu. Reinicie o Windows e rode o instalador de novo." -f $DistroName)
    }
    Write-Ok 'WSL2 operacional'

    # ------------------------------------------------------------ provisionamento
    Write-Step 'Docker Engine e Node dentro da distro'
    $setup = Join-Path $repoRoot 'wsl\setup.sh'
    $code = Invoke-DistroScript -DistroName $DistroName -ScriptPath $setup
    if ($code -ne 0) { throw ('Provisionamento falhou (exit {0}).' -f $code) }

    # --------------------------------------------------------------------- stack
    if ($SkipStack) {
        Write-Step 'Resumo'
        Write-Ok 'Ambiente pronto (-SkipStack: stack não foi iniciado)'
        Write-Host '  Para subir depois: .\start.ps1'
        Wait-Exit 0
    }

    Start-DockerDaemon -DistroName $DistroName -RepoRoot $repoRoot
    $code = Deploy-Stack -DistroName $DistroName -Worker $Worker -Base $StackBase -NcddRef $NcddRef -LibreRef $LibreRef
    if ($code -ne 0) { throw ('O stack não subiu (exit {0}). Veja o log acima.' -f $code) }

    # ---------------------------------------------------------------- verificacao
    $url = Get-StackUrl -Worker $Worker
    $http = Test-StackHttp -DistroName $DistroName -Url $url
    if ($http -eq '200') {
        Write-Ok ('Nextcloud respondendo em {0}' -f $url)
    } else {
        Write-Warn ('{0} respondeu HTTP {1}; os containers podem ainda estar iniciando.' -f $url, $http)
    }

    Write-Host ''
    Write-Host '  Instalação concluída' -ForegroundColor Green
    Write-Host ('  Nextcloud : {0}' -f $url)
    Write-Host '  Usuário   : admin'
    Write-Host '  Senha     : admin'
    Write-Host ''
    Write-Host '  O certificado é autoassinado: o navegador vai avisar até você confiar na CA.'
    Write-Host '  Para confiar: .\scripts\trust-ca.ps1 (ou aceite o aviso do navegador).'
    Write-Host ''
    Write-Host '  Depois de reiniciar o Windows, religue com: .\start.ps1'
    Write-Host ('  Log: {0}' -f $logPath)
    Wait-Exit 0
}
catch {
    Write-Fail $_.Exception.Message
    if ($_.ScriptStackTrace) { Write-Log $_.ScriptStackTrace }
    Write-Host ''
    Write-Host ('  Falhou. Log completo: {0}' -f $logPath)
    Write-Host '  Consulte docs\TROUBLESHOOTING.md'
    Wait-Exit 1
}
