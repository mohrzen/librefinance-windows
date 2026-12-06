#requires -RunAsAdministrator
<#
    Para os containers do stack. Nao apaga dados nem a distro.
#>
[CmdletBinding()]
param(
    [string]$DistroName = 'librefinance',
    [string]$Worker = 'librefinance'
)

$ErrorActionPreference = 'Stop'
$repoRoot = $PSScriptRoot
. (Join-Path $repoRoot 'lib\Common.ps1')

if ((Get-WslDistros) -notcontains $DistroName) {
    Write-Warn ('Distro {0} não existe; nada a parar.' -f $DistroName)
    exit 0
}

Write-Step 'Parando containers'
$cmd = 'ids=$(docker ps -q --filter "name=ncdev-' + $Worker + '"); ' +
       'if [ -n "$ids" ]; then docker stop $ids >/dev/null && echo "containers parados"; else echo "nenhum container rodando"; fi'
$result = Invoke-Capture -Exe 'wsl.exe' -Arguments @('-d', $DistroName, '-u', 'root', '--', 'sh', '-c', $cmd)
if ($result.Output) { Write-Log $result.Output }

Write-Step 'Parando o dockerd'
$result = Invoke-Capture -Exe 'wsl.exe' -Arguments @('-d', $DistroName, '-u', 'root', '--', 'sh', '-c', 'pkill dockerd 2>/dev/null; echo dockerd parado')
if ($result.Output) { Write-Log $result.Output }

Write-Host ''
Write-Ok 'Stack parado. Dados e código preservados.'
Write-Host '  Para religar: .\start.ps1'
