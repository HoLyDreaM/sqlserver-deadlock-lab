#Requires -Version 5.1
<#
.SYNOPSIS
  Copies .env.example -> .env (if missing) and starts the SQL Server Deadlock Lab container.
#>
$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root
. (Join-Path $PSScriptRoot "lab-common.ps1")

$EnvFile = Join-Path $Root ".env"
$EnvExample = Join-Path $Root ".env.example"

if (-not (Test-Path $EnvExample)) {
    throw ".env.example not found at $EnvExample"
}

if (-not (Test-Path $EnvFile)) {
    Copy-Item -Path $EnvExample -Destination $EnvFile
    Write-Host "Created .env from .env.example"
} else {
    Write-Host ".env already exists - left unchanged"
}

$hostPort = Get-DotEnvValue -Path $EnvFile -Name "MSSQL_HOST_PORT" -Default "14337"
Write-Host "Host port (127.0.0.1): $hostPort"

Write-Host "Validating compose..."
docker compose config --quiet
if ($LASTEXITCODE -ne 0) { throw "docker compose config failed" }

Write-Host "Starting sqlserver-deadlock-lab on 127.0.0.1:${hostPort} -> 1433 ..."
docker compose up -d
if ($LASTEXITCODE -ne 0) { throw "docker compose up failed" }

Write-Host ""
Write-Host "Setup complete. Next:"
Write-Host "  .\scripts\run-lab.ps1"
