### A native command's stderr line is an error in Windows PowerShell 5.1

| Field | Value |
|---|---|
| File | `scripts/measure_cold_start.ps1` |
| Class / method | `Invoke-NativeText`, `Invoke-Adb` |
| Explanation | With `$ErrorActionPreference = 'Stop'`, Windows PowerShell 5.1 turns every line that a native program writes to stderr into a terminating `NativeCommandError` as soon as stderr is redirected with `2>&1`. Many programs write harmless notes to stderr (adb: "daemon not running; starting now"). |
| Why it is used here | The cold-start script must not end on such a note: it would stop in the middle of a measurement and record nothing about the failed run (review finding PMQ-02). |
| How it works in Porta | `Invoke-NativeText` sets the preference to `Continue` for the one call, collects stdout and stderr as text, and restores the old value in a `finally` block. The self-test runs the whole script against a fake adb that writes to stderr on every call. |
| Possible exam question | Why is the preference relaxed only around the native call instead of for the whole script? |
