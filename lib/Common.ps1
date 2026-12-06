# lib/Common.ps1 — logging, elevação e execução de comandos nativos.
# Compatível com Windows PowerShell 5.1 (padrão do Windows 10/11).

$script:LogFile = $null

function Initialize-Log {
    param([Parameter(Mandatory)][string]$Path)
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Path) | Out-Null
    $script:LogFile = $Path
    Set-Content -Path $Path -Encoding UTF8 -Value ("==== librefinance-windows {0} ====" -f (Get-Date -Format o))
}

function Write-Log {
    param([string]$Message, [string]$Level = 'INFO')
    $line = '[{0}] {1,-5} {2}' -f (Get-Date -Format 'HH:mm:ss'), $Level, $Message
    switch ($Level) {
        'OK'   { Write-Host $line -ForegroundColor Green }
        'WARN' { Write-Host $line -ForegroundColor Yellow }
        'ERRO' { Write-Host $line -ForegroundColor Red }
        default { Write-Host $line }
    }
    if ($script:LogFile) { Add-Content -Path $script:LogFile -Encoding UTF8 -Value $line }
}

function Write-Step { param([string]$Title) Write-Host ''; Write-Log ('== ' + $Title) }
function Write-Ok   { param([string]$M) Write-Log $M 'OK' }
function Write-Warn { param([string]$M) Write-Log $M 'WARN' }
function Write-Fail { param([string]$M) Write-Log $M 'ERRO' }

function Test-Admin {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

<#
    Executa um comando nativo capturando stdout E stderr sem que o stderr
    derrube o script. Com $ErrorActionPreference='Stop', qualquer linha que o
    git/curl/docker escreva em stderr vira erro terminante no PowerShell 5.1 —
    por isso a preferência é relaxada apenas dentro desta função.
#>
function Invoke-Capture {
    param(
        [Parameter(Mandatory)][string]$Exe,
        [string[]]$Arguments = @()
    )

    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $output = & $Exe @Arguments 2>&1
        $code = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $previous
    }

    $lines = @()
    foreach ($item in $output) {
        if ($null -eq $item) { continue }
        $lines += [string]$item
    }

    return [pscustomobject]@{
        Code   = $code
        Output = ($lines -join [Environment]::NewLine).TrimEnd()
    }
}

function Invoke-Native {
    param(
        [Parameter(Mandatory)][string]$Exe,
        [string[]]$Arguments = @(),
        [switch]$AllowFail
    )
    Write-Log ('>> {0} {1}' -f $Exe, ($Arguments -join ' '))
    $result = Invoke-Capture -Exe $Exe -Arguments $Arguments
    if ($result.Output) { Write-Log $result.Output }
    if ($result.Code -ne 0 -and -not $AllowFail) {
        throw ('{0} falhou com exit {1}' -f $Exe, $result.Code)
    }
    return $result.Code
}

function Get-WslDistros {
    $list = @()
    $result = Invoke-Capture -Exe 'wsl.exe' -Arguments @('-l', '-q')
    foreach ($line in ($result.Output -split "`r?`n")) {
        $name = ($line -replace "`0", '').Trim()
        if ($name) { $list += $name }
    }
    return $list
}

# Converte C:\caminho\arquivo em /mnt/c/caminho/arquivo
function ConvertTo-WslPath {
    param([Parameter(Mandatory)][string]$WindowsPath)
    $full = (Resolve-Path -LiteralPath $WindowsPath).Path
    $drive = $full.Substring(0, 1).ToLower()
    $rest = $full.Substring(2) -replace '\\', '/'
    return ('/mnt/{0}{1}' -f $drive, $rest)
}
