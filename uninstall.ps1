#requires -RunAsAdministrator
<#
    Remove a distro do WSL e os arquivos do instalador.
    ATENCAO: apaga o banco do Nextcloud e o codigo clonado dentro da distro.
#>
[CmdletBinding()]
param(
    [string]$DistroName = 'librefinance',
    [string]$InstallRoot = 'C:\librefinance',
    [switch]$KeepCa,
    [switch]$Yes
)

$ErrorActionPreference = 'Stop'
$repoRoot = $PSScriptRoot
. (Join-Path $repoRoot 'lib\Common.ps1')

if (-not $Yes) {
    Write-Warn ('Isto remove a distro {0} e a pasta {1} (banco e código inclusos).' -f $DistroName, $InstallRoot)
    $answer = Read-Host 'Digite REMOVER para confirmar'
    if ($answer -ne 'REMOVER') { Write-Host 'Cancelado.'; exit 0 }
}

if ((Get-WslDistros) -contains $DistroName) {
    Write-Step ('Removendo distro {0}' -f $DistroName)
    Invoke-Capture -Exe 'wsl.exe' -Arguments @('--unregister', $DistroName) | Out-Null
    Write-Ok 'Distro removida'
}

if (Test-Path $InstallRoot) {
    Write-Step ('Removendo {0}' -f $InstallRoot)
    Remove-Item -Recurse -Force $InstallRoot -ErrorAction SilentlyContinue
    Write-Ok 'Pasta removida'
}

if (-not $KeepCa) {
    Write-Step 'Removendo a CA do proxy do repositório do usuário'
    $store = New-Object System.Security.Cryptography.X509Certificates.X509Store('Root', 'CurrentUser')
    $store.Open([System.Security.Cryptography.X509Certificates.OpenFlags]::ReadWrite)
    $found = $store.Certificates | Where-Object { $_.Subject -like '*Nginx-Proxy Companion*' }
    foreach ($c in $found) { $store.Remove($c) }
    $store.Close()
    if ($found) { Write-Ok ('{0} certificado(s) removido(s)' -f @($found).Count) } else { Write-Ok 'nenhum certificado encontrado' }
}

Write-Host ''
Write-Ok 'Desinstalação concluída'
Write-Host '  Os recursos do Windows (WSL2) continuam habilitados.'
