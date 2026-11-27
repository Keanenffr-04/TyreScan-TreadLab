<#
.SYNOPSIS
  Validates DeviceCapabilityReport JSON files (TyreScan TreadLab v0.0.1).

.DESCRIPTION
  Checks one report file, or every .json file in a folder, against
  schema\DeviceCapabilityReport.schema.json. Works in Windows PowerShell 5.1
  with no extra modules or downloads. Prints each problem in plain language.

  Exit codes: 0 = every file valid, 1 = at least one file invalid,
              2 = the validator itself could not run (bad path, bad schema).

.PARAMETER Path
  A report file or a folder of reports. Default: examples\device-capability-reports

.PARAMETER SchemaPath
  Optional. Default: schema\DeviceCapabilityReport.schema.json

.EXAMPLE
  .\tools\Validate-DeviceCapabilityReport.ps1 -Path .\examples\device-capability-reports\01-full-depth.json
#>
[CmdletBinding()]
param(
    [string]$Path,
    [string]$SchemaPath
)

$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($Path)) {
    $Path = Join-Path $projectRoot 'examples\device-capability-reports'
}
if ([string]::IsNullOrWhiteSpace($SchemaPath)) {
    $SchemaPath = Join-Path $projectRoot 'schema\DeviceCapabilityReport.schema.json'
}

. (Join-Path $PSScriptRoot 'DeviceCapabilityValidation.ps1')

try {
    $schema = Read-DeviceCapabilitySchema -SchemaPath $SchemaPath
} catch {
    Write-Host "Cannot load the schema: $($_.Exception.Message)" -ForegroundColor Red
    exit 2
}

if (-not (Test-Path -LiteralPath $Path)) {
    Write-Host "Path not found: $Path" -ForegroundColor Red
    exit 2
}

if (Test-Path -LiteralPath $Path -PathType Container) {
    $files = @(Get-ChildItem -LiteralPath $Path -Filter '*.json' -File | Sort-Object Name | ForEach-Object { $_.FullName })
    if ($files.Count -eq 0) {
        Write-Host "No .json files found in: $Path" -ForegroundColor Red
        exit 2
    }
} else {
    $files = @((Convert-Path -LiteralPath $Path))
}

$validCount = 0
$invalidCount = 0
foreach ($f in $files) {
    $r = Test-DeviceCapabilityReportFile -ReportPath $f -Schema $schema
    $name = Split-Path -Leaf $f
    if ($r.IsValid) {
        $validCount++
        Write-Host ("[VALID]   " + $name) -ForegroundColor Green
    } else {
        $invalidCount++
        Write-Host ("[INVALID] " + $name) -ForegroundColor Red
        foreach ($e in $r.Errors) { Write-Host ("            - " + $e) -ForegroundColor Red }
    }
    foreach ($w in $r.Warnings) { Write-Host ("            ! warning: " + $w) -ForegroundColor Yellow }
}

Write-Host ''
Write-Host ("Checked {0} file(s): {1} valid, {2} invalid." -f $files.Count, $validCount, $invalidCount)
if ($invalidCount -gt 0) { exit 1 }
exit 0
