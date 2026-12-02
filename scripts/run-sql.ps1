#Requires -Version 5.1
<#
.SYNOPSIS
  Runs a single .sql file against the lab server with the connection settings from .env.
.EXAMPLE
  .\scripts\run-sql.ps1 -File .\labs\03-grafigi-oku\read-deadlock-graph.sql
.EXAMPLE
  .\scripts\run-sql.ps1 -File .\scripts\cleanup.sql -Server "localhost\SQL2019" -WindowsAuth
#>
param(
    [Parameter(Mandatory = $true)][string]$File,
    [string]$Server,
    [switch]$WindowsAuth
)
$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot "lab-common.ps1")

$resolved = (Resolve-Path $File).Path
$conn = Get-LabConnection -Root $Root -Server $Server -WindowsAuth:$WindowsAuth
Invoke-LabSql -Connection $conn -File $resolved
