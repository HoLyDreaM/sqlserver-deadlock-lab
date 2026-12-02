#Requires -Version 5.1
<#
.SYNOPSIS
  Runs session-a.sql and session-b.sql of a lab in two concurrent sqlcmd
  connections (B starts a moment after A) and reports how many sessions
  were chosen as deadlock victim (error 1205).
.PARAMETER Lab
  01 = blocking, 02 = deadlock, 04 = consistent-order fix, 05 = safe retry.
.EXAMPLE
  .\scripts\run-two-sessions.ps1 -Lab 02
.EXAMPLE
  .\scripts\run-two-sessions.ps1 -Lab 02 -Server "localhost\SQL2019" -WindowsAuth
#>
param(
    [Parameter(Mandatory = $true)][ValidateSet("01", "02", "04", "05")][string]$Lab,
    [string]$Server,
    [switch]$WindowsAuth,
    [int]$OffsetSeconds = 1
)
$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root
. (Join-Path $PSScriptRoot "lab-common.ps1")

# Raw 1205 errors expected in the sqlcmd output of each lab.
# Lab 05 also deadlocks, but the retry procedure catches the error.
$expectedVictims = @{ "01" = 0; "02" = 1; "04" = 0; "05" = 0 }

$labDir = Get-ChildItem -Path (Join-Path $Root "labs") -Directory -Filter "$Lab-*" | Select-Object -First 1
if (-not $labDir) { throw "Lab folder not found: labs\$Lab-*" }

$conn = Get-LabConnection -Root $Root -Server $Server -WindowsAuth:$WindowsAuth

Write-Host "Lab $($labDir.Name) on $($conn.Server)"
Write-Host "Resetting lab data..."
Invoke-LabSql -Connection $conn -StopOnError -File ".\scripts\reset-lab-state.sql"

$sessionBlock = {
    param($SqlcmdArgs, $Password, $File)
    if ($Password) { $env:SQLCMDPASSWORD = $Password }
    $allArgs = @() + $SqlcmdArgs + @("-i", $File)
    & sqlcmd @allArgs 2>&1 | Out-String
}

$fileA = Join-Path $labDir.FullName "session-a.sql"
$fileB = Join-Path $labDir.FullName "session-b.sql"

Write-Host "Starting session A, then session B after ${OffsetSeconds}s. This takes 10-30 seconds..."
$jobA = Start-Job -ScriptBlock $sessionBlock -ArgumentList $conn.SqlcmdArgs, $conn.Password, $fileA
Start-Sleep -Seconds $OffsetSeconds
$jobB = Start-Job -ScriptBlock $sessionBlock -ArgumentList $conn.SqlcmdArgs, $conn.Password, $fileB

$null = Wait-Job -Job $jobA, $jobB -Timeout 120
$outA = (Receive-Job -Job $jobA | Out-String).Trim()
$outB = (Receive-Job -Job $jobB | Out-String).Trim()
Remove-Job -Job $jobA, $jobB -Force

Write-Host ""
Write-Host "----- Session A -----"
Write-Host $outA
Write-Host ""
Write-Host "----- Session B -----"
Write-Host $outB
Write-Host ""

$victims = ([regex]::Matches("$outA`n$outB", "Msg 1205")).Count
$expected = $expectedVictims[$Lab]
Write-Host "Deadlock victims (error 1205) in output: $victims (expected: $expected)"

if ($victims -ne $expected) {
    Write-Host "UNEXPECTED RESULT"
    exit 1
}

switch ($Lab) {
    "01" { Write-Host "OK - B waited for A and finished without an error: blocking, not a deadlock." }
    "02" { Write-Host "OK - one session was rolled back. Read the graph: .\scripts\run-sql.ps1 -File .\labs\03-grafigi-oku\read-deadlock-graph.sql" }
    "04" { Write-Host "OK - same work, same order: B only waited, no deadlock." }
    "05" { Write-Host "OK - session A was the victim, retried and succeeded (see the RetryLog rows above)." }
}
