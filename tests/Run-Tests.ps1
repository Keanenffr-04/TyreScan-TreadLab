<#
.SYNOPSIS
  Runs all v0.0.1 tests (TyreScan TreadLab). Windows PowerShell 5.1 compatible.

.DESCRIPTION
  1. Checks the schema file loads and has the expected identity.
  2. Validates every shipped example and compares the result with
     tests\expected-results.json.
  3. Runs extra "bad input" cases built in a temporary folder (broken JSON,
     empty file, missing capabilities, etc.) to prove the validator fails
     safely with a clear message. The temporary folder is deleted afterwards.

  Exit code 0 = all tests passed, 1 = at least one failed.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
. (Join-Path $projectRoot 'tools\DeviceCapabilityValidation.ps1')

$script:passed = 0
$script:failed = 0

function Assert-Test {
    param([string]$Name, [bool]$Condition, [string]$Detail = '')
    if ($Condition) {
        $script:passed++
        Write-Host ("[PASS] " + $Name) -ForegroundColor Green
    } else {
        $script:failed++
        Write-Host ("[FAIL] " + $Name) -ForegroundColor Red
        if ($Detail -ne '') { Write-Host ("       " + $Detail) -ForegroundColor Red }
    }
}

function Test-AnyContains {
    param($Items, [string]$Needle)
    foreach ($i in @($Items)) { if (([string]$i).Contains($Needle)) { return $true } }
    return $false
}

function Write-TempFile {
    param([string]$Dir, [string]$Name, [string]$Text, [bool]$Bom = $false)
    $p = Join-Path $Dir $Name
    [System.IO.File]::WriteAllText($p, $Text, (New-Object System.Text.UTF8Encoding($Bom)))
    return $p
}

Write-Host "TyreScan TreadLab v0.0.1 tests"
Write-Host ("PowerShell version: " + $PSVersionTable.PSVersion.ToString())
Write-Host ''

# ---- 1. Schema ------------------------------------------------------------
$schemaPath = Join-Path $projectRoot 'schema\DeviceCapabilityReport.schema.json'
$schema = $null
try { $schema = Read-DeviceCapabilitySchema -SchemaPath $schemaPath } catch { }
Assert-Test 'Schema file loads as JSON' ($null -ne $schema)
if ($null -eq $schema) {
    Write-Host 'Cannot continue without the schema.' -ForegroundColor Red
    exit 1
}
Assert-Test 'Schema declares version 1.0.0 in its id' (([string]$schema.'$id').EndsWith(':1.0.0'))
Assert-Test 'Schema pins schemaVersion to 1.0.0' ([string]$schema.properties.schemaVersion.const -eq '1.0.0')
$versionFile = (Get-Content -LiteralPath (Join-Path $projectRoot 'VERSION') | Select-Object -First 1).Trim()
Assert-Test 'VERSION file is 0.0.1' ($versionFile -eq '0.0.1') "VERSION says '$versionFile'"
$caps = Get-KnownCapabilityNames -Schema $schema
Assert-Test 'Schema lists the 4 known capabilities' (@($caps).Count -eq 4) ("found: " + (@($caps) -join ','))

# ---- 2. Shipped examples vs manifest ---------------------------------------
$manifestPath = Join-Path $PSScriptRoot 'expected-results.json'
$manifest = ConvertFrom-Json -InputObject ([System.IO.File]::ReadAllText($manifestPath))
Assert-Test 'Manifest lists 4 to 5 examples' ((@($manifest.cases).Count -ge 4) -and (@($manifest.cases).Count -le 5))

foreach ($case in @($manifest.cases)) {
    $file = Join-Path $projectRoot ($case.file -replace '/', '\')
    $r = Test-DeviceCapabilityReportFile -ReportPath $file -Schema $schema
    $label = Split-Path -Leaf $file
    Assert-Test ("Example $label validity is " + $case.expectedValid) ($r.IsValid -eq [bool]$case.expectedValid) ("errors: " + ($r.Errors -join ' | '))
    foreach ($needle in @($case.expectedErrorContains)) {
        Assert-Test ("Example $label reports error mentioning: $needle") (Test-AnyContains $r.Errors $needle) ("errors: " + ($r.Errors -join ' | '))
    }
    foreach ($needle in @($case.expectedWarningContains)) {
        Assert-Test ("Example $label warns about: $needle") (Test-AnyContains $r.Warnings $needle) ("warnings: " + ($r.Warnings -join ' | '))
    }
}

# ---- 3. Extra bad-input cases ----------------------------------------------
$tmp = Join-Path ([System.IO.Path]::GetTempPath()) ('treadlab-tests-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp | Out-Null
try {
    $goodPath = Join-Path $projectRoot 'examples\device-capability-reports\01-full-depth.json'
    $goodText = [System.IO.File]::ReadAllText($goodPath)

    $r = Test-DeviceCapabilityReportFile -ReportPath (Join-Path $tmp 'does-not-exist.json') -Schema $schema
    Assert-Test 'Missing file is reported, not thrown' ((-not $r.IsValid) -and (Test-AnyContains $r.Errors 'File not found'))

    $p = Write-TempFile $tmp 'empty.json' ''
    $r = Test-DeviceCapabilityReportFile -ReportPath $p -Schema $schema
    Assert-Test 'Empty file is rejected clearly' ((-not $r.IsValid) -and (Test-AnyContains $r.Errors 'empty'))

    $p = Write-TempFile $tmp 'truncated.json' $goodText.Substring(0, 120)
    $r = Test-DeviceCapabilityReportFile -ReportPath $p -Schema $schema
    Assert-Test 'Truncated JSON is rejected clearly' ((-not $r.IsValid) -and (Test-AnyContains $r.Errors 'not valid JSON'))

    $p = Write-TempFile $tmp 'null.json' 'null'
    $r = Test-DeviceCapabilityReportFile -ReportPath $p -Schema $schema
    Assert-Test 'Top-level null is rejected' (-not $r.IsValid)

    $p = Write-TempFile $tmp 'array.json' '[1,2,3]'
    $r = Test-DeviceCapabilityReportFile -ReportPath $p -Schema $schema
    Assert-Test 'Top-level array is rejected with a type message' ((-not $r.IsValid) -and (Test-AnyContains $r.Errors 'expected type object'))

    $p = Write-TempFile $tmp 'bom.json' $goodText $true
    $r = Test-DeviceCapabilityReportFile -ReportPath $p -Schema $schema
    Assert-Test 'Valid report saved with a UTF-8 BOM is accepted' $r.IsValid ("errors: " + ($r.Errors -join ' | '))

    $o = ConvertFrom-Json -InputObject $goodText
    $o.capabilities.PSObject.Properties.Remove('depthSensor')
    $o.capabilities.PSObject.Properties.Remove('torch')
    $o.overallSupportLevel = 'limited'
    $p = Write-TempFile $tmp 'missing-caps.json' (ConvertTo-Json -InputObject $o -Depth 10)
    $r = Test-DeviceCapabilityReportFile -ReportPath $p -Schema $schema
    Assert-Test 'Omitted capabilities are valid but produce warnings' ($r.IsValid -and (Test-AnyContains $r.Warnings 'depthSensor') -and (Test-AnyContains $r.Warnings 'torch')) ("errors: " + ($r.Errors -join ' | '))

    $o = ConvertFrom-Json -InputObject $goodText
    $o.capabilities = ConvertFrom-Json -InputObject '{}'
    $o.overallSupportLevel = 'unknown'
    $p = Write-TempFile $tmp 'empty-caps.json' (ConvertTo-Json -InputObject $o -Depth 10)
    $r = Test-DeviceCapabilityReportFile -ReportPath $p -Schema $schema
    Assert-Test 'Empty capabilities object is valid with 4 warnings' ($r.IsValid -and @($r.Warnings).Count -eq 4) ("errors: " + ($r.Errors -join ' | ') + " warnings: " + @($r.Warnings).Count)

    $p = Write-TempFile $tmp 'wrong-case-key.json' ($goodText.Replace('"reportId"', '"REPORTID"'))
    $r = Test-DeviceCapabilityReportFile -ReportPath $p -Schema $schema
    Assert-Test 'Property names are case-sensitive (REPORTID is not reportId)' ((-not $r.IsValid) -and (Test-AnyContains $r.Errors "required property 'reportId' is missing") -and (Test-AnyContains $r.Errors "unexpected property 'REPORTID'"))

    $o = ConvertFrom-Json -InputObject $goodText
    $o.capabilities.depthSensor = $null
    $p = Write-TempFile $tmp 'null-cap.json' (ConvertTo-Json -InputObject $o -Depth 10)
    $r = Test-DeviceCapabilityReportFile -ReportPath $p -Schema $schema
    Assert-Test 'A null capability entry is rejected with a type message' ((-not $r.IsValid) -and (Test-AnyContains $r.Errors 'depthSensor') -and (Test-AnyContains $r.Errors 'found null'))

    $o = ConvertFrom-Json -InputObject $goodText
    $o.capabilities.depthSensor.status = 'unsupported'
    $p = Write-TempFile $tmp 'inconsistent-full-depth.json' (ConvertTo-Json -InputObject $o -Depth 10)
    $r = Test-DeviceCapabilityReportFile -ReportPath $p -Schema $schema
    Assert-Test "'full-depth' with unsupported depth sensor is rejected" ((-not $r.IsValid) -and (Test-AnyContains $r.Errors 'full-depth'))

    $o = ConvertFrom-Json -InputObject $goodText
    $o.generatedAtUtc = '2026-13-45T25:61:61Z'
    $p = Write-TempFile $tmp 'bad-date.json' (ConvertTo-Json -InputObject $o -Depth 10)
    $r = Test-DeviceCapabilityReportFile -ReportPath $p -Schema $schema
    Assert-Test 'Impossible calendar date is rejected' ((-not $r.IsValid) -and (Test-AnyContains $r.Errors 'generatedAtUtc'))

    $o = ConvertFrom-Json -InputObject $goodText
    $o.device.apiLevel = 36.5
    $p = Write-TempFile $tmp 'fractional-api.json' (ConvertTo-Json -InputObject $o -Depth 10)
    $r = Test-DeviceCapabilityReportFile -ReportPath $p -Schema $schema
    Assert-Test 'Fractional apiLevel is rejected' ((-not $r.IsValid) -and (Test-AnyContains $r.Errors 'apiLevel'))

    # Command-line wrapper: exit codes
    $cli = Join-Path $projectRoot 'tools\Validate-DeviceCapabilityReport.ps1'
    $psExe = (Get-Command powershell.exe -ErrorAction SilentlyContinue)
    if ($null -ne $psExe) {
        $null = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $cli -Path $goodPath
        Assert-Test 'CLI exits 0 for a valid report' ($LASTEXITCODE -eq 0) "exit code was $LASTEXITCODE"
        $bad = Join-Path $projectRoot 'examples\device-capability-reports\05-malformed.json'
        $null = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $cli -Path $bad
        Assert-Test 'CLI exits 1 for an invalid report' ($LASTEXITCODE -eq 1) "exit code was $LASTEXITCODE"
        $null = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $cli -Path (Join-Path $tmp 'nope.json')
        Assert-Test 'CLI exits 2 for a path that does not exist' ($LASTEXITCODE -eq 2) "exit code was $LASTEXITCODE"
    } else {
        Write-Host '[SKIP] powershell.exe not found; CLI exit-code tests skipped.' -ForegroundColor Yellow
    }
}
finally {
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host ''
Write-Host ("Result: {0} passed, {1} failed." -f $script:passed, $script:failed)
if ($script:failed -gt 0) { exit 1 }
exit 0
