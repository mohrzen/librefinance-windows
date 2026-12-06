#requires -RunAsAdministrator
<#
    Religa o stack depois de reiniciar o Windows.
    Numa WSL sem systemd o dockerd nao sobe sozinho, por isso ele e iniciado aqui.
#>
[CmdletBinding()]
param(
    [string]$DistroName = 'librefinance',
    [string]$Worker = 'librefinance',
    [string]$StackBase = '/srv/librefinance'
)

$ErrorActionPreference = 'Stop'
$repoRoot = $PSScriptRoot

. (Join-Path $repoRoot 'lib\Common.ps1')
. (Join-Path $repoRoot 'lib\Distro.ps1')
. (Join-Path $repoRoot 'lib\Stack.ps1')

$logDir = Join-Path $env:LOCALAPPDATA 'librefinance-windows'
Initialize-Log -Path (Join-Path $logDir 'start.log')

try {
    if ((Get-WslDistros) -notcontains $DistroName) {
        throw ('Distro {0} não existe. Rode install.ps1 primeiro.' -f $DistroName)
    }

    Start-DockerDaemon -DistroName $DistroName -RepoRoot $repoRoot

    Write-Step 'Subindo os containers'
    $script = Join-Path $repoRoot 'wsl\up.sh'
    $wslPath = ConvertTo-WslPath -WindowsPath $script
    $envArgs = @("BASE=$StackBase", "WORKER=$Worker")
    $result = Invoke-Capture -Exe 'wsl.exe' -Arguments (@('-d', $DistroName, '-u', 'root', '--', 'env') + $envArgs + @('bash', $wslPath))
    foreach ($line in ($result.Output -split "`r?`n")) { if ($line) { Write-Log $line } }

    $url = Get-StackUrl -Worker $Worker
    $http = Test-StackHttp -DistroName $DistroName -Url $url
    Write-Host ''
    Write-Ok ('{0} -> HTTP {1}' -f $url, $http)
    Write-Host '  Usuário admin / senha admin'
    if ($http -ne '200') { exit 1 }
}
catch {
    Write-Fail $_.Exception.Message
    exit 1
}
