# Respaldo local cifrado AES-256-GCM de credenciales privadas de Helpi.
# Compatible con Windows PowerShell 5.1 y PowerShell 7+.

[CmdletBinding()]
param(
    [string]$Raiz = '',
    [string]$Salida = ''
)

$ErrorActionPreference = 'Stop'

if ([string]::IsNullOrWhiteSpace($Raiz)) {
    $Raiz = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\..\..')).Path
}
if ([string]::IsNullOrWhiteSpace($Salida)) {
    $Salida = Join-Path $Raiz 'credenciales_helpi_actualizadas.enc'
}

$scriptNode = Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'helpi_crypto_respaldo.js'
if (-not (Test-Path -LiteralPath $scriptNode)) {
    throw "No se encontró el módulo de cifrado en: $scriptNode"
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

Write-Host '=== Respaldo cifrado AES-256-GCM de credenciales de Helpi ===' -ForegroundColor Cyan
$sec1 = Read-Host -Prompt 'Ingresa una contraseña segura (mínimo 8 caracteres)' -AsSecureString
$sec2 = Read-Host -Prompt 'Confirma la contraseña' -AsSecureString

$pass1 = $null
$pass2 = $null
try {
    $pass1 = ConvertTo-PlainTextFromSecureString -Secure $sec1
    $pass2 = ConvertTo-PlainTextFromSecureString -Secure $sec2

    if ([string]::IsNullOrWhiteSpace($pass1) -or $pass1.Length -lt 8) {
        throw 'La contraseña debe tener al menos 8 caracteres.'
    }
    if (-not [string]::Equals($pass1, $pass2, [StringComparison]::Ordinal)) {
        throw 'Las contraseñas no coinciden.'
    }

    $resultado = Invoke-NodeConPasswordStdin `
        -NodeExe $cmdNode.Source `
        -Argumentos @($scriptNode, 'backup', '--root', $Raiz, '--file', $Salida) `
        -Password $pass1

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
    $pass1 = $null
    $pass2 = $null
    [GC]::Collect()
}
