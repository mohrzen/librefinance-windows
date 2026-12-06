#requires -RunAsAdministrator
<#
    Confia na CA do proxy de desenvolvimento do NCDD no repositório do usuário.
    Vale para todos os *.localhost servidos pelo proxy (Nextcloud, Mailpit, dashboard).
    Rodar de novo se o volume librecode-dev-proxy-certs for recriado.
#>
[CmdletBinding()]
param(
    [string]$DistroName = 'librefinance'
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
. (Join-Path $repoRoot 'lib\Common.ps1')

$dir = Join-Path $repoRoot 'certs'
New-Item -ItemType Directory -Force -Path $dir | Out-Null
$ca = Join-Path $dir 'nginx-proxy-ca.crt'
$wslTarget = (ConvertTo-WslPath -WindowsPath $dir) + '/nginx-proxy-ca.crt'

Write-Host 'copiando a CA do container do proxy ...'
Invoke-Capture -Exe 'wsl.exe' -Arguments @('-d', $DistroName, '-u', 'root', '--', 'sh', '-c', "docker cp librecode-dev-proxy:/etc/nginx/certs/nginx-proxy-ca.crt $wslTarget") | Out-Null

if (-not (Test-Path $ca)) {
    Write-Host "ERRO: CA não encontrada. O proxy está rodando? (.\start.ps1)" -ForegroundColor Red
    exit 1
}

$cert = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2($ca)
Write-Host ('CA: {0}' -f $cert.Subject)
Write-Host ('    válida até {0}' -f $cert.NotAfter)

$store = New-Object System.Security.Cryptography.X509Certificates.X509Store('Root', 'CurrentUser')
$store.Open([System.Security.Cryptography.X509Certificates.OpenFlags]::ReadWrite)
if ($store.Certificates | Where-Object { $_.Thumbprint -eq $cert.Thumbprint }) {
    Write-Host 'já confiada (mesmo thumbprint)'
} else {
    $store.Add($cert)
    Write-Host ('adicionada ao CurrentUser\Root: {0}' -f $cert.Thumbprint)
}
$store.Close()

Write-Host ''
Write-Host 'Feche TODAS as janelas do navegador e abra de novo.'
Write-Host 'Firefox usa store próprio: ative security.enterprise_roots.enabled em about:config.'
