#Requires -Version 5.1
<#
.SYNOPSIS
  Shared helpers for the lab scripts (dot-sourced). Reads .env and wraps sqlcmd.
  The SA password is passed through the SQLCMDPASSWORD environment variable,
  never on the command line.
#>

function Get-DotEnvValue {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Name,
        [string]$Default = $null
    )
    if (-not (Test-Path $Path)) { return $Default }
    $pattern = "^\s*$([regex]::Escape($Name))=(.*)$"
    foreach ($line in Get-Content $Path) {
        if ($line -match $pattern) {
            return $Matches[1].Trim().Trim('"').Trim("'")
        }
    }
    return $Default
}

function Get-LabConnection {
    param(
        [Parameter(Mandatory = $true)][string]$Root,
        [string]$Server,
        [switch]$WindowsAuth
    )
    if (-not (Get-Command sqlcmd -ErrorAction SilentlyContinue)) {
        throw "sqlcmd not found in PATH"
    }

    $envFile = Join-Path $Root ".env"
    if (-not $Server) {
        $port = Get-DotEnvValue -Path $envFile -Name "MSSQL_HOST_PORT" -Default "14337"
        $Server = "localhost,$port"
    }

    $sqlcmdArgs = @("-S", $Server, "-C", "-I", "-f", "65001")
    $password = $null
    if ($WindowsAuth) {
        $sqlcmdArgs += "-E"
    } else {
        $password = Get-DotEnvValue -Path $envFile -Name "MSSQL_SA_PASSWORD"
        if (-not $password) {
            throw "MSSQL_SA_PASSWORD not found in .env - run .\scripts\setup.ps1 first (or use -WindowsAuth)"
        }
        $sqlcmdArgs += @("-U", "sa")
    }

    return @{ Server = $Server; SqlcmdArgs = $sqlcmdArgs; Password = $password }
}

function Invoke-LabSql {
    param(
        [Parameter(Mandatory = $true)][hashtable]$Connection,
        [Parameter(Mandatory = $true)][string]$File,
        [string]$Database,
        [switch]$StopOnError
    )
    $sqlcmdArgs = @() + $Connection.SqlcmdArgs
    if ($Database) { $sqlcmdArgs += @("-d", $Database) }
    if ($StopOnError) { $sqlcmdArgs += "-b" }
    $sqlcmdArgs += @("-i", $File)

    $previous = $env:SQLCMDPASSWORD
    try {
        if ($Connection.Password) { $env:SQLCMDPASSWORD = $Connection.Password }
        & sqlcmd @sqlcmdArgs
        if ($StopOnError -and $LASTEXITCODE -ne 0) {
            throw "sqlcmd failed (exit $LASTEXITCODE): $File"
        }
    } finally {
        $env:SQLCMDPASSWORD = $previous
    }
}
