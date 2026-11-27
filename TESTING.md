# Testing

## How to run (Windows PowerShell 5.1)

From the project folder:

```powershell
Get-ChildItem -Recurse -File | Unblock-File
powershell -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1
```

Expected ending: `Result: N passed, 0 failed.` and exit code 0 (`echo $LASTEXITCODE`).
The first lines print your PowerShell version; it should start with `5.1`.

## What the test runner checks

1. Schema loads, declares version 1.0.0, lists the four known capabilities; `VERSION` is 0.0.1.
2. Each shipped example gives the expected outcome in `tests/expected-results.json` (four valid, `05-malformed` invalid with specific messages, `04-unknown` valid with warnings).
3. Bad-input cases created in a temp folder and deleted afterwards: missing file, empty file, truncated JSON, JSON `null`, top-level array, UTF-8 BOM file, omitted capabilities, empty capabilities, `null` capability, wrong-case property name, inconsistent `full-depth`, impossible date, fractional `apiLevel`.
4. Command-line exit codes 0, 1 and 2.

## Test status for v0.0.1

Approval: v0.0.1 was officially approved and marked COMPLETE by the project owner on 2026-11-26, with the results below accepted. No changes to the schema, examples, validator or tests were required during the documentation correction round, so the passed run still applies.

Results of the Windows PowerShell 5.1 run were reported by the project owner after running the delivered ZIP on their own PC. The author has no PowerShell in the build environment and did not run these.

### Environment of the passed run

- Windows 11
- Windows PowerShell 5.1.26100.9818

### Results

| Area | Result | Run by |
|------|--------|--------|
| `Run-Tests.ps1` on Windows PowerShell 5.1 | **38 passed, 0 failed**; exit code 0 | Project owner |
| Validator on the examples folder | 4 valid reports; 1 intentionally invalid report (`05-malformed.json`) | Project owner |
| Unknown-capability warnings (`04-unknown.json`) | 4, as expected | Project owner |
| CLI exit codes 0, 1 and 2 | Passed (checked by the test runner) | Project owner |
| JSON files parse (schema, 5 examples, manifest) | Passed | Author (Python JSON parser) |
| Example outcomes match expectations | Passed | Author, using an independent Python re-implementation of the same rules (not shipped; it did not test the PowerShell code) |
| PowerShell files ASCII-only, brackets balanced, no PowerShell 7-only syntax | Passed | Author (static checks) |
| ZIP contents match the source folder | Passed | Author (extracted and compared with `diff -r`) |

### Not tested

- **PowerShell 7.** v0.0.1 targets Windows PowerShell 5.1 only (see BACKLOG.md, B-007).
- **Other Windows or PowerShell builds.** Only the environment listed above has been run.
- **Android devices.** v0.0.1 has no Android code; all example reports are synthetic.
- The exact individual commands the project owner typed were not recorded here.

### Tests still to perform for v0.0.1

None outstanding. After any future change, re-run `Run-Tests.ps1` and record the result here.
