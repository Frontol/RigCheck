# RigCheck
**Free, local, read-only Windows diagnostics by Orive.**

RigCheck collects a point-in-time inventory and produces a clean, offline HTML report plus a JSON file. It doesn't change settings, upload information, run a stress test, require account registration, or install a driver.

## Run
1. Extract the entire ZIP to a folder.
2. Open `Run-RigCheck.cmd` on Windows 10/11, or run `powershell.exe -NoProfile -File .\RigCheck.ps1` from PowerShell.
3. Reports open locally and are saved in Documents\RigCheck.

If your organization blocks scripts, keep that policy enabled and ask your administrator to review the source. No bypass is required or recommended. For automated use: `-NoOpen -OutputDirectory C:\path\to\reports`.

### What it reports
- Windows build, RAM usage, CPU model and reported load, GPU model and display driver
- RAM capacity, configured speed and manufacturer
- Local drive usage and Windows-reported physical-disk health/temperature
- Recent System event IDs (not messages) and up to 30 selected device-driver records

Hardware and provider permissions differ. CPU/GPU temperatures are not claimed: Windows does not reliably expose them without a supported hardware-specific provider. Some disks do not expose temperature. This is not a benchmarking, repair, or malware detection tool. No serial numbers, accounts, computer name, network identifiers, file paths, raw event text or process lists are intentionally collected. Device model/provider strings may still identify hardware; review the report before sharing it.

## Contribute
Small issues and focused pull requests are welcome. Preserve local-only operation, never add hardware writes or hidden collection, document limitations, and use mock data in test fixtures. Run the self-test with `powershell.exe -NoProfile -File .\RigCheck.ps1 -SelfTest`. Windows CI verifies the self-test and performs a read-only, no-open report on a hosted Windows runner.

MIT licensed. Independent from BoostByte; no commercial product source or customer information is included.
