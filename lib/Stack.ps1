# lib/Stack.ps1 — Docker e o stack do Nextcloud/LibreFinance dentro da distro.

function Start-DockerDaemon {
    param([string]$DistroName, [string]$RepoRoot)

    Write-Step 'Iniciando o Docker Engine'
    # numa WSL sem systemd o daemon nao sobe sozinho a cada boot
    $script = Join-Path $RepoRoot 'wsl\start-dockerd.sh'
    $code = Invoke-DistroScript -DistroName $DistroName -ScriptPath $script
    if ($code -ne 0) {
        throw 'O dockerd não subiu. Veja /var/log/dockerd.log dentro da distro (wsl -d <nome> -u root).'
    }
    Write-Ok 'Docker Engine respondendo'
}

function Deploy-Stack {
    param(
        [string]$DistroName,
        [string]$Worker,
        [string]$Base = '/srv/librefinance',
        [string]$NcddRef = 'main',
        [string]$LibreRef = 'main'
    )

    Write-Step 'Clonando, buildando e subindo o stack (pode levar 20-30 min na primeira vez)'
    $script = Join-Path $PSScriptRoot '..\wsl\stack.sh'
    $script = (Resolve-Path $script).Path
    $wslPath = ConvertTo-WslPath -WindowsPath $script

    $envArgs = @(
        "BASE=$Base",
        "WORKER=$Worker",
        "NCDD_REF=$NcddRef",
        "LIBRE_REF=$LibreRef"
    )
    $arguments = @('-d', $DistroName, '-u', 'root', '--', 'env') + $envArgs + @('bash', $wslPath)

    Write-Log ('executando stack.sh com BASE={0} WORKER={1}' -f $Base, $Worker)
    $result = Invoke-Capture -Exe 'wsl.exe' -Arguments $arguments
    if ($result.Output) {
        foreach ($line in ($result.Output -split "`r?`n")) { Write-Log $line }
    }
    if ($result.Code -ne 0) {
        Write-Fail ('stack.sh terminou com exit {0}' -f $result.Code)
    }
    return $result.Code
}

function Get-StackUrl {
    param([string]$Worker, [string]$HostSuffix = 'localhost')
    return ('https://ncdev-{0}.{1}' -f $Worker, $HostSuffix)
}

function Test-StackHttp {
    param([string]$DistroName, [string]$Url)

    $cmd = "curl -sk -o /dev/null -w '%{http_code}' --max-time 10 '$Url/status.php'"
    $result = Invoke-Capture -Exe 'wsl.exe' -Arguments @('-d', $DistroName, '-u', 'root', '--', 'sh', '-c', $cmd)
    return ($result.Output -replace '\s', '')
}
