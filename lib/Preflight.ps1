# lib/Preflight.ps1 — checagens antes de mexer no sistema.

function Get-OptionalCim {
    param([scriptblock]$Query)
    try { return (& $Query) } catch { return $null }
}

function Invoke-Preflight {
    param([string]$InstallRoot)

    Write-Step 'Pre-flight'

    $os = Get-OptionalCim { Get-CimInstance Win32_OperatingSystem }
    if ($os) {
        $build = [int]$os.BuildNumber
        Write-Ok ('Windows: {0} build {1}' -f $os.Caption.Trim(), $build)
        if ($build -lt 19044) {
            throw 'É preciso Windows 10 21H2 (build 19044) ou superior para o WSL2.'
        }
    } else {
        Write-Warn 'Não foi possível ler a versão do Windows (rode como administrador).'
    }

    $cpu = Get-OptionalCim { Get-CimInstance Win32_Processor | Select-Object -First 1 }
    $cs = Get-OptionalCim { Get-CimInstance Win32_ComputerSystem }

    if ($cpu) {
        Write-Ok ('CPU: {0} ({1} threads)' -f $cpu.Name.Trim(), $env:NUMBER_OF_PROCESSORS)
    }

    # Depois que o VirtualMachinePlatform e habilitado, o hypervisor da Microsoft
    # assume e o Win32_Processor passa a reportar VirtualizationFirmwareEnabled=False
    # (comportamento documentado). HypervisorPresent=True ja prova que ha VT-x/AMD-V.
    $hypervisor = ($cs -and $cs.HypervisorPresent)
    if ($hypervisor) {
        Write-Ok 'Hypervisor ativo (virtualização disponível)'
    } elseif ($cpu -and -not $cpu.VirtualizationFirmwareEnabled) {
        throw 'Virtualização desabilitada no firmware (BIOS/UEFI). Habilite VT-x/AMD-V e repita.'
    } elseif ($cpu) {
        Write-Ok 'Virtualização habilitada no firmware'
    }

    if ($cs) {
        $ramGb = [math]::Round($cs.TotalPhysicalMemory / 1GB, 1)
        Write-Ok ('RAM: {0} GB' -f $ramGb)
        if ($ramGb -lt 8) { Write-Warn 'Menos de 8 GB de RAM: o Nextcloud pode ficar lento.' }
    }

    $freeGb = [math]::Round((New-Object System.IO.DriveInfo 'C').AvailableFreeSpace / 1GB, 1)
    Write-Ok ('Espaço livre em C: {0} GB' -f $freeGb)
    if ($freeGb -lt 12) {
        Write-Warn ('Menos de 12 GB livres ({0} GB). O stack ocupa ~5 GB e o build precisa de folga.' -f $freeGb)
    }

    # Portas 80/443: o proxy do NCDD precisa delas. Se quem escuta for o proprio
    # WSL/Docker (reinstalacao com o stack no ar), nao e conflito — segue.
    $ownNames = @('wslrelay', 'wslhost', 'vmmem', 'vmmemWSL', 'docker', 'com.docker.backend', 'dockerd')
    foreach ($port in 80, 443) {
        $listener = $null
        try {
            $listener = Get-NetTCPConnection -State Listen -LocalPort $port -ErrorAction Stop |
                Where-Object { $_.LocalAddress -in @('0.0.0.0', '127.0.0.1', '::') } |
                Select-Object -First 1
        } catch { }

        if (-not $listener) { continue }

        $ownerName = ''
        try { $ownerName = (Get-Process -Id $listener.OwningProcess -ErrorAction Stop).ProcessName } catch { }
        if ($ownNames -contains $ownerName) {
            Write-Ok ('Porta {0} em uso por {1} (stack já rodando) — segue' -f $port, $ownerName)
        } else {
            throw ('A porta {0} está em uso por {1} (PID {2}). Pare o serviço antes de continuar.' -f $port, $ownerName, $listener.OwningProcess)
        }
    }

    if (-not (Test-Path $InstallRoot)) {
        New-Item -ItemType Directory -Force -Path $InstallRoot | Out-Null
    }
    Write-Ok ('Diretório base: {0}' -f $InstallRoot)
}
