# TyreScan TreadLab

**Version:** 0.0.1 (pre-alpha, documentation and tooling only)
**Status:** v0.0.1 is **APPROVED and COMPLETE** (approved by the project owner on 2026-11-26). Windows PowerShell 5.1 testing passed: 38 passed, 0 failed. No later version has been proposed or started.

TyreScan TreadLab is an early-stage project exploring whether an Android phone could help estimate tyre tread condition. At this stage the project contains **no Android code and no measurement engine**.

> **Important:** Nothing in this project claims that phone-only tread-depth measurements are professionally accurate. Any such question is open research and is not answered by v0.0.1.

## What v0.0.1 contains

1. **Project documentation** - this README plus ROADMAP.md, BACKLOG.md, CHANGELOG.md and TESTING.md.
2. **Device capability reporting foundation**
   - `schema/DeviceCapabilityReport.schema.json` - versioned JSON Schema (schema version 1.0.0).
   - `examples/device-capability-reports/` - five synthetic example reports (full-depth, camera-only, limited, unknown, malformed).
   - `tools/Validate-DeviceCapabilityReport.ps1` - PowerShell validator (Windows PowerShell 5.1, no downloads).
   - `tests/Run-Tests.ps1` - test runner.

All example devices are made up ("ExampleCo"). They are not real measurements.

## Document status

The feasibility research report and the Android 16+ compatibility addendum must be labelled:

**DRAFT – PENDING APPROVAL**

Their content is unverified research and assumptions, not confirmed fact. **Neither document is included in this v0.0.1 package** because they were not supplied to the assistant that built it. When they are added, they must carry the label above until you approve them. See BACKLOG.md.

## Requirements

- Windows 11 with Windows PowerShell 5.1 (the blue "Windows PowerShell", not PowerShell 7).
- Git (optional, for version control).
- Nothing else. Java, the Android SDK, ADB, Android Studio, Visual Studio and VS Code are **not** needed for v0.0.1.

## Quick start (Windows PowerShell)

Open "Windows PowerShell", go to the project folder, then:

```powershell
# One-time: remove the "downloaded from the internet" block on extracted files
Get-ChildItem -Recurse -File | Unblock-File

# Run all tests
powershell -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1

# Validate one report
powershell -ExecutionPolicy Bypass -File .\tools\Validate-DeviceCapabilityReport.ps1 -Path .\examples\device-capability-reports\01-full-depth.json

# Validate every example (05-malformed is EXPECTED to be reported invalid)
powershell -ExecutionPolicy Bypass -File .\tools\Validate-DeviceCapabilityReport.ps1
```

`-ExecutionPolicy Bypass` applies only to that one command. It does not change your computer's settings.

Validator exit codes: `0` all valid, `1` at least one invalid, `2` the validator could not run (bad path or schema).

## How the validator treats unknown or missing values

- A capability set to `"unknown"` is valid and produces a **warning**.
- A capability that is left out is valid; it is treated as `"unknown"` and produces a **warning**.
- Wrong types, bad values, unexpected fields, broken or empty JSON are **errors**, each with the location (for example `$.device.apiLevel`) and a plain-language reason.
- `overallSupportLevel` must agree with the capabilities (for example, `full-depth` needs a supported camera and a supported depth sensor).

The validator contains its own small JSON Schema checker because Windows PowerShell 5.1 has no `Test-Json`. It supports only the schema keywords this project uses (listed at the top of `tools/DeviceCapabilityValidation.ps1`).

## Project layout

```
README.md  ROADMAP.md  BACKLOG.md  CHANGELOG.md  TESTING.md  VERSION
.gitattributes  .gitignore
schema/    DeviceCapabilityReport.schema.json
examples/  device-capability-reports/01..05 *.json
tools/     Validate-DeviceCapabilityReport.ps1, DeviceCapabilityValidation.ps1
tests/     Run-Tests.ps1, expected-results.json
```

## Working rules

- At most two small changes per version; extra ideas go to BACKLOG.md.
- Every version is proposed first and only started after explicit approval.
- Documentation is updated after every version; existing files are never removed without approval.
- Nothing is committed or pushed to GitHub without explicit permission.
