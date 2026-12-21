### 2026-12-22 · NFR-03: cold-start measurement script (N-5, #153)

| Field | Value |
|---|---|
| Sprint | W2 (27 Dec 2026 – 2 Jan 2027), started early |
| Human contributor | Lior (C) |
| AI agent used | `porta-feature-engineer` (Claude Code, Orca desktop) · review: `porta-project-director` |
| GitHub Issue | #153 (NFR verification plan, #148) |
| Work completed | `scripts/measure_cold_start.ps1`: force-stop, `am start -W`, N values (default 10) to a CSV per case, min, median, max and the verdict (all 10 <= 3000 ms) for the online case; refuses a debuggable build or an emulator unless `-AllowDebug` (then every row says not valid evidence); warns when a launch is not COLD; `-SelfTest` for the parser and the summary; usage in plan §4.3 |
| Decisions | none |
| Problems encountered | In PowerShell `$package` and the parameter `$Package` are the same variable (names are case-insensitive), which overwrote the package name; found with a fake adb and fixed. No physical phone is connected to the desktop, so the script was run against a fake adb only; the real run is Lior's on a phone |
| Tests performed | `-SelfTest` (parser, median, summary, an incomplete run never passes); a full run against a fake adb (CSV columns, verdict, debug refusal, `-AllowDebug` marking); the Flutter checks are unchanged (no Dart change) |
| Commits / PR | branch `feature/153-cold-start-script` (PR "Closes #153") |
