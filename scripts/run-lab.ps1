#Requires -Version 5.1
<#
.SYNOPSIS
  Waits for the SQL Server container, then creates the DeadlockLab database,
  schema and Extended Events session and runs the smoke tests.
.PARAMETER Server
  Use an existing SQL Server instead of the Docker container (skips the health wait).
  Example: -Server "localhost\SQL2019" -WindowsAuth
.PARAMETER WindowsAuth
  Connect with Windows authentication instead of sa + .env password.
#>
param(
    [string]$Server,
    [switch]$WindowsAuth
)
$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root
. (Join-Path $PSScriptRoot "lab-common.ps1")

$Container = "sqlserver-deadlock-lab"
$MaxWaitSec = 180
$PollSec = 5

if (-not $Server) {
    if (-not (Test-Path (Join-Path $Root ".env"))) {
        Write-Host ".env missing - run .\scripts\setup.ps1 first"
        exit 1
    }

    $running = docker ps -q -f "name=^/${Container}$"
    if (-not $running) {
        Write-Host "Container not running. Starting with docker compose up -d ..."
        docker compose up -d
        if ($LASTEXITCODE -ne 0) { throw "docker compose up failed" }
    }

    Write-Host "Waiting for health (max ${MaxWaitSec}s)..."
    $elapsed = 0
    do {
        $status = docker inspect --format="{{.State.Health.Status}}" $Container 2>$null
        if ($status -eq "healthy") {
            Write-Host "Health: healthy"
            break
        }
        if ($elapsed -ge $MaxWaitSec) {
            Write-Host "Timed out. Last status: $status"
            docker compose ps
            exit 1
        }
        Write-Host "  status=$status  elapsed=${elapsed}s"
        Start-Sleep -Seconds $PollSec
        $elapsed += $PollSec
    } while ($true)
}

$conn = Get-LabConnection -Root $Root -Server $Server -WindowsAuth:$WindowsAuth
Write-Host "Server: $($conn.Server)"

Write-Host ""
Write-Host "=== Bootstrap ==="
Invoke-LabSql -Connection $conn -StopOnError -File ".\database\01-create-database.sql"
Invoke-LabSql -Connection $conn -StopOnError -File ".\database\02-create-schema.sql"
Invoke-LabSql -Connection $conn -StopOnError -File ".\database\03-create-xe-session.sql"

Write-Host ""
Write-Host "=== Smoke tests ==="
Invoke-LabSql -Connection $conn -StopOnError -File ".\scripts\run-smoke-tests.sql"

$suffix = ""
if ($Server) { $suffix += " -Server `"$Server`"" }
if ($WindowsAuth) { $suffix += " -WindowsAuth" }

Write-Host ""
Write-Host "=== Lab ready ==="
Write-Host "  .\scripts\run-two-sessions.ps1 -Lab 01$suffix   # blocking, no deadlock"
Write-Host "  .\scripts\run-two-sessions.ps1 -Lab 02$suffix   # deadlock (error 1205)"
Write-Host "  .\scripts\run-sql.ps1 -File .\labs\03-grafigi-oku\read-deadlock-graph.sql$suffix"
Write-Host "  .\scripts\run-two-sessions.ps1 -Lab 04$suffix   # fix: consistent order"
Write-Host "  .\scripts\run-two-sessions.ps1 -Lab 05$suffix   # safe retry"
