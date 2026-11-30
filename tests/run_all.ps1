#!/usr/bin/env pwsh
# Regression runner for the frogger headless test suite.
#
#   pwsh -File tests/run_all.ps1
#
# Order:
#   1. compile gate (editor import + script compile) -- fails fast
#   2. every existing headless test in tests/ (missing ones are skipped)
#
# car_lifetime_test.gd is deliberately NOT included: it needs a real renderer
# and runs for ~30 s, so it does not belong in a headless regression pass.

$Godot   = 'D:/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe'
$Project = 'C:/Users/Jiaji/Documents/frogger'

$ErrorActionPreference = 'Continue'

$tests = @(
    @{ Name = 'car_spawn_test';      Path = 'tests/car_spawn_test.gd' },
    @{ Name = 'car_noauthored_test'; Path = 'tests/car_noauthored_test.gd' },
    @{ Name = 'car_overlap_test';    Path = 'tests/car_overlap_test.gd' },
    @{ Name = 'hud_test';            Path = 'tests/hud_test.gd' },
    @{ Name = 'save_test';           Path = 'tests/save_test.gd' },
    @{ Name = 'collision_test';      Path = 'tests/collision_test.gd' },
    @{ Name = 'rebirth_test';        Path = 'tests/rebirth_test.gd' },
    @{ Name = 'touch_test';          Path = 'tests/touch_test.gd' }
)

$ErrorPattern = 'SCRIPT ERROR|Parse Error'

if (-not (Test-Path -LiteralPath $Godot)) {
    Write-Host "[setup] FAIL godot not found: $Godot"
    Write-Host "SUMMARY pass=0 fail=1 skipped=0"
    exit 1
}
if (-not (Test-Path -LiteralPath $Project)) {
    Write-Host "[setup] FAIL project not found: $Project"
    Write-Host "SUMMARY pass=0 fail=1 skipped=0"
    exit 1
}

# ---------------------------------------------------------------------------
# 1. Compile gate
# ---------------------------------------------------------------------------
Write-Host '=== compile gate ==='
$gateOut  = & $Godot --headless --path $Project --editor --quit-after 1200 2>&1
$gateExit = $LASTEXITCODE
$gateHits = $gateOut | Select-String -Pattern $ErrorPattern
if ($gateExit -ne 0 -or $gateHits) {
    Write-Host "[gate] FAIL exit=$gateExit matches=$(@($gateHits).Count)"
    if ($gateHits) {
        $gateHits | ForEach-Object { Write-Host ('  ' + $_.Line) }
    }
    Write-Host "SUMMARY pass=0 fail=1 skipped=0"
    exit 1
}
Write-Host "[gate] PASS (0 matches)"

# ---------------------------------------------------------------------------
# 2. Headless tests
# ---------------------------------------------------------------------------
$pass    = 0
$fail    = 0
$skipped = 0

foreach ($t in $tests) {
    $full = Join-Path $Project $t.Path
    if (-not (Test-Path -LiteralPath $full)) {
        Write-Host ("[{0}] SKIP (missing {1})" -f $t.Name, $full)
        $skipped++
        continue
    }

    Write-Host ("[{0}] run {1}" -f $t.Name, $t.Path)
    $out  = & $Godot --headless --path $Project --script ('res://' + $t.Path) 2>&1
    $exit = $LASTEXITCODE

    # Emit the test's own output so failures are diagnosable from the log.
    $out | ForEach-Object { Write-Host ('  ' + $_) }

    $match  = $out | Select-String -Pattern 'RESULT=(\w+)' | Select-Object -Last 1
    $result = ''
    if ($match) { $result = $match.Matches[0].Groups[1].Value }

    $errs = $out | Select-String -Pattern $ErrorPattern
    if ($errs) {
        $errs | ForEach-Object { Write-Host ('  [error] ' + $_.Line) }
    }

    if ($result -eq 'PASS' -and -not $errs -and $exit -eq 0) {
        Write-Host ("[{0}] PASS (RESULT=PASS exit={1})" -f $t.Name, $exit)
        $pass++
    } else {
        Write-Host ("[{0}] FAIL (RESULT={1} exit={2} script_errors={3})" -f $t.Name, ($result -replace '^$', 'MISSING'), $exit, $(@($errs).Count))
        $fail++
    }
}

# ---------------------------------------------------------------------------
# 3. Summary
# ---------------------------------------------------------------------------
Write-Host ("SUMMARY pass={0} fail={1} skipped={2}" -f $pass, $fail, $skipped)
if ($fail -gt 0) { exit 1 }
exit 0
