# lib/Distro.ps1 — kernel do WSL2, importação da distro e provisionamento.

$script:AlpineVersion = '3.25.0'
$script:AlpineUrl = 'https://dl-cdn.alpinelinux.org/alpine/latest-stable/releases/x86_64/alpine-minirootfs-{0}-x86_64.tar.gz'
$script:KernelUrl = 'https://wslstorestorage.blob.core.windows.net/wslblob/wsl_update_x64.msi'

function Install-WslKernel {
    param([string]$InstallRoot)

    $marker = 'C:\Windows\System32\lxss\tools\kernel'
    if (Test-Path $marker) {
        Write-Ok 'Kernel do WSL2 já instalado'
        return
    }

    Write-Log 'Baixando o kernel do WSL2 (MSI oficial da Microsoft)'
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $msi = Join-Path $InstallRoot 'wsl_update_x64.msi'
    if (-not (Test-Path $msi)) {
        Invoke-WebRequest -Uri $script:KernelUrl -OutFile $msi -UseBasicParsing -TimeoutSec 900
    }

    $proc = Start-Process msiexec.exe -ArgumentList @('/i', $msi, '/qn', '/norestart') -Wait -PassThru
    if ($proc.ExitCode -ne 0) {
        throw ('Instalação do kernel falhou (msiexec exit {0}).' -f $proc.ExitCode)
    }
    if (-not (Test-Path $marker)) {
        throw 'Kernel do WSL2 não apareceu após o MSI. Reinicie e rode de novo.'
    }
    Write-Ok 'Kernel do WSL2 instalado'
}

function Install-Distro {
    param(
        [string]$DistroName,
        [string]$InstallRoot,
        [switch]$Force
    )

    if ((Get-WslDistros) -contains $DistroName) {
        if ($Force) {
            Write-Warn ('removendo distro existente {0} (-ForceDistroReinstall)' -f $DistroName)
            Invoke-Capture -Exe 'wsl.exe' -Arguments @('--unregister', $DistroName) | Out-Null
        } else {
            Write-Ok ('Distro {0} já registrada' -f $DistroName)
            return
        }
    }

    Write-Step ('Importando Alpine {0} no WSL2' -f $script:AlpineVersion)
    $tarballName = 'alpine-minirootfs-{0}-x86_64.tar.gz' -f $script:AlpineVersion
    $tarball = Join-Path $InstallRoot $tarballName
    if (-not (Test-Path $tarball)) {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $url = $script:AlpineUrl -f $script:AlpineVersion
        Write-Log ('baixando {0}' -f $url)
        Invoke-WebRequest -Uri $url -OutFile $tarball -UseBasicParsing -TimeoutSec 900
    }
    Write-Ok ('rootfs: {0:N1} MB' -f ((Get-Item $tarball).Length / 1MB))

    $vhdxDir = Join-Path $InstallRoot 'distro'
    if (Test-Path $vhdxDir) { Remove-Item -Recurse -Force $vhdxDir -ErrorAction SilentlyContinue }
    New-Item -ItemType Directory -Force -Path $vhdxDir | Out-Null

    $result = Invoke-Capture -Exe 'wsl.exe' -Arguments @('--import', $DistroName, $vhdxDir, $tarball, '--version', '2')
    Write-Log $result.Output
    if ($result.Code -ne 0) {
        throw 'Import da distro falhou. Se a mensagem citar kernel, reinicie o Windows e repita.'
    }
    Write-Ok ('Distro {0} importada em {1}' -f $DistroName, $vhdxDir)
}

function Set-WslConfiguration {
    param([string]$DistroName)

    # systemd=false: o WSL do Windows 10 nao suporta; o dockerd e iniciado pelo start-dockerd.sh
    $conf = "[boot]`nsystemd=false`n`n[user]`ndefault=root`n`n[interop]`nenabled=true`nappendWindowsPath=false`n"
    $b64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($conf))
    $result = Invoke-Capture -Exe 'wsl.exe' `
        -Arguments @('-d', $DistroName, '-u', 'root', '--', 'sh', '-c', "echo $b64 | base64 -d > /etc/wsl.conf")
    if ($result.Code -ne 0) { throw '/etc/wsl.conf não pôde ser escrito.' }

    Invoke-Capture -Exe 'wsl.exe' -Arguments @('--terminate', $DistroName) | Out-Null
    Start-Sleep -Seconds 2
    Write-Ok '/etc/wsl.conf aplicado'
}

function Invoke-DistroScript {
    param(
        [string]$DistroName,
        [string]$ScriptPath,
        [string[]]$ScriptArguments = @(),
        [switch]$UseBash
    )

    $wslPath = ConvertTo-WslPath -WindowsPath $ScriptPath
    $shell = if ($UseBash) { 'bash' } else { 'sh' }
    Write-Log ('executando {0} dentro de {1}' -f $wslPath, $DistroName)

    $arguments = @('-d', $DistroName, '-u', 'root', '--', $shell, $wslPath) + $ScriptArguments
    $result = Invoke-Capture -Exe 'wsl.exe' -Arguments $arguments
    if ($result.Output) { Write-Log $result.Output }
    return $result.Code
}
