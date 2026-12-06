# lib/WindowsFeatures.ps1 — habilita WSL2 e VirtualMachinePlatform.

function Install-WindowsFeatures {
    $features = @('Microsoft-Windows-Subsystem-Linux', 'VirtualMachinePlatform')
    $rebootNeeded = $false

    foreach ($feature in $features) {
        $state = (Get-WindowsOptionalFeature -Online -FeatureName $feature).State
        if ($state -eq 'Enabled') {
            Write-Ok ("{0}: já habilitado" -f $feature)
            continue
        }

        Write-Log ("habilitando {0} (estado atual: {1})" -f $feature, $state)
        $result = Invoke-Capture -Exe 'dism.exe' `
            -Arguments @('/online', '/enable-feature', "/featurename:$feature", '/all', '/norestart')
        if ($result.Output) { Write-Log $result.Output }

        # 3010 = sucesso, reinício necessário
        if ($result.Code -eq 3010) {
            $rebootNeeded = $true
            Write-Ok ("{0}: habilitado (requer reinício)" -f $feature)
        } elseif ($result.Code -eq 0) {
            Write-Ok ("{0}: habilitado" -f $feature)
        } else {
            throw ("dism falhou para {0} (exit {1}). Veja o log acima." -f $feature, $result.Code)
        }
    }

    if (-not $rebootNeeded) {
        if (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') {
            $rebootNeeded = $true
        }
        if (Test-Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\PendingFileRenameOperations') {
            $rebootNeeded = $true
        }
    }

    return $rebootNeeded
}

function Test-WslReady {
    param([string]$DistroName)

    $kernel = 'C:\Windows\System32\lxss\tools\kernel'
    if (-not (Test-Path $kernel)) { return $false }

    if ((Get-WslDistros) -notcontains $DistroName) { return $false }

    $result = Invoke-Capture -Exe 'wsl.exe' -Arguments @('-d', $DistroName, '-u', 'root', '--', 'true')
    return ($result.Code -eq 0)
}
