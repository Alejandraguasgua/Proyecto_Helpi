# Restauración local desde respaldo cifrado AES-256-GCM de Helpi.
# Compatible con Windows PowerShell 5.1 y PowerShell 7+.

[CmdletBinding()]
param(
    [string]$Raiz = '',
    [string]$Entrada = '',
    [switch]$Forzar
)

$ErrorActionPreference = 'Stop'

if ([string]::IsNullOrWhiteSpace($Raiz)) {
    $Raiz = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\..\..')).Path
}
if ([string]::IsNullOrWhiteSpace($Entrada)) {
    $Entrada = Join-Path $Raiz 'credenciales_helpi_actualizadas.enc'
}

if (-not (Test-Path -LiteralPath $Entrada)) {
    throw "No se encontró el archivo cifrado en: $Entrada"
}

$scriptNode = Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'helpi_crypto_respaldo.js'
if (-not (Test-Path -LiteralPath $scriptNode)) {
    throw "No se encontró el módulo de descifrado en: $scriptNode"
}

$cmdNode = Get-Command node -ErrorAction SilentlyContinue
if ($null -eq $cmdNode) {
    throw 'Node.js no está disponible en el PATH.'
}

function ConvertTo-PlainTextFromSecureString {
    param([Parameter(Mandatory = $true)][Security.SecureString]$Secure)
    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($Secure)
    try {
        return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr)
    } finally {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
    }
}

function Invoke-NodeConPasswordStdin {
    param(
        [string]$NodeExe,
        [string[]]$Argumentos,
        [string]$Password
    )
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $NodeExe
    $psi.Arguments = ($Argumentos | ForEach-Object {
        if ($_ -match '\s') { '"' + ($_ -replace '"', '\"') + '"' } else { $_ }
    }) -join ' '
    $psi.UseShellExecute = $false
    $psi.RedirectStandardInput = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = [System.Text.Encoding]::UTF8
    $psi.StandardErrorEncoding = [System.Text.Encoding]::UTF8

    $proc = New-Object System.Diagnostics.Process
    $proc.StartInfo = $psi
    [void]$proc.Start()
    try {
        $bytes = [Text.Encoding]::UTF8.GetBytes($Password)
        try {
            $proc.StandardInput.BaseStream.Write($bytes, 0, $bytes.Length)
        } finally {
            [Array]::Clear($bytes, 0, $bytes.Length)
        }
        $proc.StandardInput.Close()
        $stdout = $proc.StandardOutput.ReadToEnd()
        $stderr = $proc.StandardError.ReadToEnd()
        $proc.WaitForExit()
        return [PSCustomObject]@{
            ExitCode = $proc.ExitCode
            StdOut   = $stdout
            StdErr   = $stderr
        }
    } finally {
        $proc.Dispose()
    }
}

Write-Host '=== Restauración de credenciales cifradas de Helpi ===' -ForegroundColor Cyan
$sec = Read-Host -Prompt 'Ingresa la contraseña del respaldo' -AsSecureString

$pass = $null
try {
    $pass = ConvertTo-PlainTextFromSecureString -Secure $sec
    if ([string]::IsNullOrWhiteSpace($pass)) {
        throw 'Debes ingresar una contraseña.'
    }

    $autorizarSobrescritura = [bool]$Forzar

    if (-not $autorizarSobrescritura) {
        $check = Invoke-NodeConPasswordStdin `
            -NodeExe $cmdNode.Source `
            -Argumentos @($scriptNode, 'restore', '--root', $Raiz, '--file', $Entrada, '--check-only') `
            -Password $pass

        if ($check.ExitCode -ne 0) {
            if (-not [string]::IsNullOrWhiteSpace($check.StdErr)) {
                Write-Host $check.StdErr.TrimEnd() -ForegroundColor Red
            }
            exit $check.ExitCode
        }

        $info = $check.StdOut | ConvertFrom-Json
        if ($info.existentes -and $info.existentes.Count -gt 0) {
            Write-Host 'Los siguientes archivos ya existen en destino:' -ForegroundColor Yellow
            foreach ($rel in $info.existentes) {
                Write-Host "  - $rel" -ForegroundColor Yellow
            }
            $resp = Read-Host -Prompt '¿Deseas sobrescribirlos? (S/N)'
            if ($resp -notin @('S', 's', 'SI', 'si', 'Si')) {
                Write-Host 'Operación cancelada. No se sobrescribió ningún archivo.' -ForegroundColor Yellow
                exit 0
            }
            $autorizarSobrescritura = $true
        }
    }

    $argsRestore = @($scriptNode, 'restore', '--root', $Raiz, '--file', $Entrada)
    if ($autorizarSobrescritura) {
        $argsRestore += '--force'
    }

    $resultado = Invoke-NodeConPasswordStdin `
        -NodeExe $cmdNode.Source `
        -Argumentos $argsRestore `
        -Password $pass

    if (-not [string]::IsNullOrWhiteSpace($resultado.StdOut)) {
        Write-Host $resultado.StdOut.TrimEnd()
    }
    if (-not [string]::IsNullOrWhiteSpace($resultado.StdErr)) {
        Write-Host $resultado.StdErr.TrimEnd() -ForegroundColor Red
    }
    if ($resultado.ExitCode -ne 0) {
        exit $resultado.ExitCode
    }
} finally {
    $pass = $null
    [GC]::Collect()
}
