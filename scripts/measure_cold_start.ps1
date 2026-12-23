<#
.SYNOPSIS
  NFR-03 cold-start measurement: force-stop, `am start -W`, N values to a CSV.

.DESCRIPTION
  Method of docs/testing/NFR_VERIFICATION_PLAN.md section 4.3 (task N-5, #153).
  For each run it force-stops the app, starts MainActivity with `am start -W`
  and reads TotalTime (milliseconds from the start request to the first frame
  of the activity, which for Porta includes main(), AppDependencies.create and
  the session restore, because the app awaits the restore before runApp).

  Use a RELEASE build on a REAL mid-range phone. Debug builds and emulators
  give no valid evidence, so the script refuses a debuggable build unless
  -AllowDebug is given (the output is then marked as not valid evidence).

  Run it once per case and keep one CSV per case:
    online-signed-in   the judged case: online, a stored session
    offline-signed-in  worst case: airplane mode, a stored session (the server
                       check is capped at 3 s; above 3 s is a finding)
    first-launch       signed out, reported, not judged
  The script does not change the phone's network or sign-in state: prepare
  the case first, then run it.

.PARAMETER Case
  A label for the case, written in every CSV row.
.PARAMETER Runs
  Number of launches (the PRD asks for 10).
.PARAMETER Package
  The Android applicationId. Default il.ac.kinneret.porta.
.PARAMETER Activity
  The activity class. Default .MainActivity.
.PARAMETER Serial
  The device serial (adb -s). Needed when more than one device is attached.
.PARAMETER OutFile
  The CSV to write. Default cold_start_<case>_<yyyyMMdd-HHmmss>.csv in the
  current folder.
.PARAMETER ThresholdMs
  The limit for the verdict (NFR-03: 3000).
.PARAMETER SettleSeconds
  Pause after force-stop and between runs, so the system settles.
.PARAMETER AdbPath
  The adb executable. Default: adb from PATH, then the Android SDK platform-tools.
.PARAMETER AllowDebug
  Measure a debuggable build anyway. The CSV and the summary say "NOT VALID EVIDENCE".
.PARAMETER SelfTest
  Run the parser and the summary on canned output, and the whole script
  against a fake adb that writes to stderr (like "daemon not running"), then
  exit. It needs no phone and no real adb.

.NOTES
  Exit codes: 0 = a complete run, and for an online case a PASS verdict;
  1 = an online case with a FAIL or NOT VALID EVIDENCE verdict (the same code
  as har_to_nfr02.py for FAIL), or the self-test failed, or a precondition
  threw; 2 = an incomplete run (fewer values than launches).

.EXAMPLE
  .\scripts\measure_cold_start.ps1 -Case online-signed-in

.EXAMPLE
  .\scripts\measure_cold_start.ps1 -SelfTest
#>
[CmdletBinding()]
param(
    [string]$Case = 'online-signed-in',
    [int]$Runs = 10,
    [string]$Package = 'il.ac.kinneret.porta',
    [string]$Activity = '.MainActivity',
    [string]$Serial = '',
    [string]$OutFile = '',
    [int]$ThresholdMs = 3000,
    [int]$SettleSeconds = 3,
    [string]$AdbPath = '',
    [switch]$AllowDebug,
    [switch]$SelfTest
)

$ErrorActionPreference = 'Stop'

# ---- Parsing (kept in functions so -SelfTest can check them) ---------------

# Reads the output of `adb shell am start -W`. Returns a hashtable with Status,
# LaunchState, TotalTime, WaitTime and ThisTime (null when absent).
function ConvertFrom-AmStartOutput([string]$Text) {
    $result = @{ Status = $null; LaunchState = $null; TotalTime = $null; WaitTime = $null; ThisTime = $null }
    foreach ($line in ($Text -split "`r?`n")) {
        if ($line -match '^\s*Status:\s*(\S+)') { $result.Status = $Matches[1] }
        elseif ($line -match '^\s*LaunchState:\s*(\S+)') { $result.LaunchState = $Matches[1] }
        elseif ($line -match '^\s*TotalTime:\s*(\d+)') { $result.TotalTime = [int]$Matches[1] }
        elseif ($line -match '^\s*WaitTime:\s*(\d+)') { $result.WaitTime = [int]$Matches[1] }
        elseif ($line -match '^\s*ThisTime:\s*(\d+)') { $result.ThisTime = [int]$Matches[1] }
    }
    return $result
}

# Median of integers (the mean of the two middle values for an even count).
function Get-Median([int[]]$Values) {
    if ($Values.Count -eq 0) { return $null }
    $sorted = $Values | Sort-Object
    $n = $sorted.Count
    if ($n % 2 -eq 1) { return [double]$sorted[($n - 1) / 2] }
    return ([double]$sorted[$n / 2 - 1] + [double]$sorted[$n / 2]) / 2
}

# The summary of one case: count, min, median, max, how many are above the
# limit, and the verdict.
function Get-Summary([int[]]$Values, [int]$Threshold, [int]$Expected) {
    $over = @($Values | Where-Object { $_ -gt $Threshold }).Count
    $complete = ($Values.Count -eq $Expected)
    $pass = $complete -and ($over -eq 0)
    return [pscustomobject]@{
        Count    = $Values.Count
        Expected = $Expected
        Min      = if ($Values.Count) { ($Values | Measure-Object -Minimum).Minimum } else { $null }
        Median   = Get-Median $Values
        Max      = if ($Values.Count) { ($Values | Measure-Object -Maximum).Maximum } else { $null }
        OverLimit = $over
        Pass     = $pass
    }
}

if ($SelfTest) {
    $sample = "Starting: Intent { cmp=il.ac.kinneret.porta/.MainActivity }`r`nStatus: ok`r`nLaunchState: COLD`r`nActivity: il.ac.kinneret.porta/.MainActivity`r`nTotalTime: 842`r`nWaitTime: 850`r`nComplete`r`n"
    $parsed = ConvertFrom-AmStartOutput $sample
    $failed = @()
    if ($parsed.Status -ne 'ok') { $failed += 'Status' }
    if ($parsed.LaunchState -ne 'COLD') { $failed += 'LaunchState' }
    if ($parsed.TotalTime -ne 842) { $failed += 'TotalTime' }
    if ($parsed.WaitTime -ne 850) { $failed += 'WaitTime' }
    if ($null -ne $parsed.ThisTime) { $failed += 'ThisTime must be null when absent' }
    $error1 = ConvertFrom-AmStartOutput "Error: Activity class {x/.Y} does not exist."
    if ($null -ne $error1.TotalTime) { $failed += 'error output has no TotalTime' }
    if ((Get-Median @(3, 1, 2)) -ne 2) { $failed += 'median odd' }
    if ((Get-Median @(4, 1, 3, 2)) -ne 2.5) { $failed += 'median even' }
    $ok = Get-Summary @(900, 1200, 3000) 3000 3
    if (-not $ok.Pass -or $ok.Max -ne 3000) { $failed += 'summary pass (3000 is allowed)' }
    $bad = Get-Summary @(900, 3001, 1000) 3000 3
    if ($bad.Pass -or $bad.OverLimit -ne 1) { $failed += 'summary fail' }
    $short = Get-Summary @(900, 1000) 3000 3
    if ($short.Pass) { $failed += 'an incomplete run never passes' }

    # PMQ-02, PMQ-08: the whole script against a fake adb that writes to stderr
    # on every call, in a child process of the same PowerShell edition.
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ('porta_cold_start_selftest_' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $tmp | Out-Null
    try {
        $fake = Join-Path $tmp 'fake-adb.cmd'
        $fakeLines = @(
            '@echo off',
            'echo * daemon not running; starting now at tcp:5037 1>&2',
            'if "%1"=="devices" goto devices',
            'if "%1"=="shell" goto shell',
            'exit /b 0',
            ':devices',
            'echo List of devices attached',
            'echo FAKE123 device',
            'exit /b 0',
            ':shell',
            'if "%2"=="getprop" goto getprop',
            'if "%2"=="dumpsys" goto dumpsys',
            'if "%2"=="am" if "%3"=="start" goto start',
            'exit /b 0',
            ':getprop',
            'if "%3"=="ro.product.model" echo FakePhone',
            'if "%3"=="ro.kernel.qemu" echo 0',
            'if "%3"=="ro.product.device" echo realdevice',
            'exit /b 0',
            ':dumpsys',
            'echo Package [%4]',
            'echo   versionCode=7 minSdk=24',
            'echo   versionName=0.0.7',
            'echo   flags=[ ALLOW_BACKUP ]',
            'exit /b 0',
            ':start',
            'echo Status: ok',
            'echo LaunchState: COLD',
            'echo TotalTime: %FAKE_TOTAL%',
            'echo WaitTime: %FAKE_TOTAL%',
            'exit /b 0'
        )
        [IO.File]::WriteAllText($fake, (($fakeLines -join "`r`n") + "`r`n"), [Text.Encoding]::ASCII)
        $shellPath = (Get-Process -Id $PID).Path
        function Invoke-FakeRun([string]$RunCase, [string]$Total) {
            $env:FAKE_TOTAL = $Total
            $csv = Join-Path $tmp ("$RunCase-$Total.csv")
            & $shellPath -NoProfile -ExecutionPolicy Bypass -File $PSCommandPath -Case $RunCase -Runs 2 -SettleSeconds 0 -AdbPath $fake -OutFile $csv | Out-Null
            return [pscustomobject]@{ Exit = $LASTEXITCODE; Rows = $(if (Test-Path $csv) { @(Import-Csv $csv).Count } else { 0 }) }
        }
        try {
            $pass = Invoke-FakeRun 'online-signed-in' '800'
            if ($pass.Exit -ne 0 -or $pass.Rows -ne 2) { $failed += "fake adb with stderr: a PASS run exits 0 with 2 rows (exit $($pass.Exit), rows $($pass.Rows))" }
            $slow = Invoke-FakeRun 'online-signed-in' '4000'
            if ($slow.Exit -ne 1 -or $slow.Rows -ne 2) { $failed += "fake adb with stderr: a FAIL run exits 1 and still records its rows (exit $($slow.Exit), rows $($slow.Rows))" }
            $offline = Invoke-FakeRun 'offline-signed-in' '4000'
            if ($offline.Exit -ne 0) { $failed += "an offline case is reported, not judged: exit 0 (exit $($offline.Exit))" }
        }
        finally { Remove-Item Env:FAKE_TOTAL -ErrorAction SilentlyContinue }
    }
    finally { Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue }

    if ($failed.Count -gt 0) {
        Write-Host ('SELF-TEST FAILED: ' + ($failed -join ', '))
        exit 1
    }
    Write-Host 'SELF-TEST OK'
    exit 0
}

# ---- Preconditions ---------------------------------------------------------

if ($Runs -lt 1) { throw 'Runs must be at least 1.' }
if ($Case -notmatch '^[A-Za-z0-9_-]+$') { throw 'Case may contain only letters, digits, - and _.' }

function Find-Adb([string]$Given) {
    if ($Given) {
        if (-not (Test-Path $Given)) { throw "adb not found at $Given" }
        return $Given
    }
    $cmd = Get-Command adb -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    foreach ($root in @($env:ANDROID_HOME, $env:ANDROID_SDK_ROOT, (Join-Path $env:LOCALAPPDATA 'Android\Sdk'))) {
        if ($root) {
            $candidate = Join-Path $root 'platform-tools\adb.exe'
            if (Test-Path $candidate) { return $candidate }
        }
    }
    throw 'adb was not found. Install the Android platform-tools or pass -AdbPath.'
}

$adb = Find-Adb $AdbPath
$adbArgs = @()
if ($Serial) { $adbArgs += @('-s', $Serial) }

# Runs a native command and returns its stdout and stderr lines as text.
# Windows PowerShell 5.1 turns every stderr line of a native command into a
# terminating NativeCommandError while $ErrorActionPreference is 'Stop', and
# adb writes to stderr in normal use ("daemon not running; starting now", some
# `am start` errors). The preference is relaxed for this one call, so such a
# line is data in the output, not the end of the script (PMQ-02).
function Invoke-NativeText([string]$Path, [string[]]$Arguments) {
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try { $output = & $Path @Arguments 2>&1 }
    finally { $ErrorActionPreference = $previous }
    return @($output | ForEach-Object { "$_" })
}

function Invoke-Adb([string[]]$Arguments) {
    return (Invoke-NativeText $adb ($adbArgs + $Arguments)) -join "`n"
}

$devices = Invoke-NativeText $adb @('devices') |
    Where-Object { $_ -match '^\S+\s+device\b' }
if (-not $Serial -and @($devices).Count -ne 1) {
    throw "Exactly one device must be attached (found $(@($devices).Count)). Use -Serial to choose."
}
if (@($devices).Count -eq 0) { throw 'No device is attached and authorised (adb devices).' }

$model = (Invoke-Adb @('shell', 'getprop', 'ro.product.model')).Trim()
$isEmulator = ((Invoke-Adb @('shell', 'getprop', 'ro.kernel.qemu')).Trim() -eq '1') -or
    ((Invoke-Adb @('shell', 'getprop', 'ro.product.device')).Trim() -match 'emu|generic|sdk|ranchu')
$dump = Invoke-Adb @('shell', 'dumpsys', 'package', $Package)
if ($dump -notmatch [regex]::Escape("Package [$Package]")) {
    throw "$Package is not installed on the device."
}
$versionName = if ($dump -match 'versionName=(\S+)') { $Matches[1] } else { 'unknown' }
$versionCode = if ($dump -match 'versionCode=(\d+)') { $Matches[1] } else { 'unknown' }
$debuggable = $dump -match 'flags=\[[^\]]*\bDEBUGGABLE\b'

$valid = $true
$notes = @()
if ($debuggable) {
    if (-not $AllowDebug) {
        throw 'The installed build is debuggable. Install a release build (flutter build apk --release) or pass -AllowDebug (not valid evidence).'
    }
    $valid = $false
    $notes += 'debug build'
}
if ($isEmulator) {
    if (-not $AllowDebug) {
        throw 'The device looks like an emulator. NFR-03 needs a real mid-range phone (plan section 4.3a). Pass -AllowDebug to measure anyway (not valid evidence).'
    }
    $valid = $false
    $notes += 'emulator'
}

$commit = ''
try { $commit = (& git rev-parse --short HEAD 2>$null) } catch { }

if (-not $OutFile) {
    $OutFile = "cold_start_${Case}_$(Get-Date -Format 'yyyyMMdd-HHmmss').csv"
}

# ---- Measure ---------------------------------------------------------------

Write-Host "Case $Case | $Package $versionName ($versionCode) | $model | $Runs launches"
if ($Case -like 'offline*') {
    Write-Host 'Reminder: airplane mode must be on before the run, with a stored session on the phone.'
}
if (-not $valid) { Write-Host ('NOT VALID EVIDENCE: ' + ($notes -join ', ')) }

$rows = @()
$values = @()
for ($run = 1; $run -le $Runs; $run++) {
    Invoke-Adb @('shell', 'am', 'force-stop', $Package) | Out-Null
    Start-Sleep -Seconds $SettleSeconds
    $text = Invoke-Adb @('shell', 'am', 'start', '-W', '-n', "$Package/$Activity")
    $parsed = ConvertFrom-AmStartOutput $text
    $failed = ($parsed.Status -ne 'ok') -or ($null -eq $parsed.TotalTime)
    $launch = if ($parsed.LaunchState) { $parsed.LaunchState } else { 'unknown' }
    if (-not $failed) { $values += [int]$parsed.TotalTime }
    $warn = ''
    if ($failed) { $warn = 'launch failed' }
    elseif ($launch -ne 'COLD') { $warn = "launch state $launch, not COLD" }
    $rows += [pscustomobject]@{
        case          = $Case
        run           = $run
        total_time_ms = $parsed.TotalTime
        wait_time_ms  = $parsed.WaitTime
        launch_state  = $launch
        status        = $parsed.Status
        warning       = $warn
        timestamp     = (Get-Date).ToString('s')
        device        = $model
        package       = $Package
        version_name  = $versionName
        version_code  = $versionCode
        git_commit    = $commit
        valid_evidence = $valid
    }
    $shown = if ($failed) { 'FAILED' } else { "$($parsed.TotalTime) ms" }
    Write-Host ("  run {0,2}: {1} {2}" -f $run, $shown, $warn)
    if ($failed) { Write-Host $text }
}

Invoke-Adb @('shell', 'am', 'force-stop', $Package) | Out-Null
$rows | Export-Csv -Path $OutFile -NoTypeInformation -Encoding UTF8
Write-Host "CSV: $OutFile"

# ---- Summary ---------------------------------------------------------------

$summary = Get-Summary ([int[]]$values) $ThresholdMs $Runs
Write-Host ''
Write-Host ("Values ({0} of {1}): {2}" -f $summary.Count, $summary.Expected, ($values -join ', '))
Write-Host ("min {0} ms | median {1} ms | max {2} ms | above {3} ms: {4}" -f $summary.Min, $summary.Median, $summary.Max, $ThresholdMs, $summary.OverLimit)
$notCold = @($rows | Where-Object { $_.warning -like 'launch state*' }).Count
if ($notCold -gt 0) { Write-Host "WARNING: $notCold launch(es) were not COLD starts." }
if ($Case -like 'online*') {
    if (-not $valid) { Write-Host 'VERDICT: NOT VALID EVIDENCE (debug build or emulator).' }
    elseif ($summary.Pass -and $notCold -eq 0) { Write-Host "VERDICT: PASS, all $Runs launches <= $ThresholdMs ms." }
    else { Write-Host 'VERDICT: FAIL or incomplete (see the values above).' }
}
else {
    Write-Host 'This case is reported, not judged by the script: above the limit is a finding (plan section 4.3).'
}
if ($summary.Count -ne $Runs) { exit 2 }
# A complete online run that fails, or is not valid evidence, is a failure for a
# wrapper too (PMQ-08); the other cases are reported, not judged.
if ($Case -like 'online*' -and (-not $valid -or -not $summary.Pass -or $notCold -gt 0)) { exit 1 }
