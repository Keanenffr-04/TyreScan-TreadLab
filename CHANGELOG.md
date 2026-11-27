# Changelog

All notable changes are recorded here. Versions follow the project's own 0.0.x numbering.

## [0.0.1] - 2026-11-26

Status: **APPROVED and COMPLETE** (approved by the project owner, 2026-11-26). Tested on Windows PowerShell 5.1 by the project owner. Not committed or pushed.

### Added
- Project documentation: README.md, ROADMAP.md, BACKLOG.md, CHANGELOG.md, TESTING.md.
- DeviceCapabilityReport JSON Schema, version 1.0.0 (`schema/DeviceCapabilityReport.schema.json`).
- Five synthetic example reports: full-depth, camera-only, limited, unknown, malformed.
- PowerShell validator for Windows PowerShell 5.1 with no external dependencies (`tools/`).
- Test runner and expected-results manifest (`tests/`).
- Housekeeping files: `VERSION`, `.gitattributes`, `.gitignore`.

### Tested
- Run by the project owner on Windows 11, Windows PowerShell 5.1.26100.9818.
- Test runner: 38 passed, 0 failed; exit code 0.
- Validator on the examples folder: 4 valid reports, 1 intentionally invalid report (`05-malformed.json`).
- Unknown-capability warnings: 4 (from `04-unknown.json`), as expected.
- CLI exit codes 0, 1 and 2 passed inside the test runner.

### Fixed (documentation only, after review, still within v0.0.1)
- Character encoding: the en dash in "DRAFT – PENDING APPROVAL" showed as "DRAFT â€“ PENDING APPROVAL" because the Markdown files were saved as UTF-8 without a byte-order mark, which Windows PowerShell 5.1 reads as ANSI. The five Markdown files are now saved as UTF-8 with a BOM.
- ROADMAP.md, TESTING.md and this file updated to record the passed test results.
- Documentation consistency check across all five files. The schema, examples, validator and tests were not changed.

### Approval
- Officially approved by the project owner on 2026-11-26.
- Final documentation corrections accepted.
- No changes to the schema, examples, validator or tests were required during the correction round.
- Approval status recorded in README.md, ROADMAP.md, CHANGELOG.md and TESTING.md.

### Not included (by design)
- Android application code, Gradle skeleton, tread-depth measurement engine.
- The feasibility research report and Android 16+ addendum (not supplied; tracked as B-001).
