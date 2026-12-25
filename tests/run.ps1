param([string]$Godot = 'C:\Program Files (x86)\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe', [string[]]$Suites = @('sim', 'parts', 'game', 'rack', 'controls', 'crew', 'hall', 'move', 'panel'))
# `powershell -File` hands over "a,b" as one string.
$Suites = $Suites -split ','
$proj = Split-Path $PSScriptRoot -Parent
function Start-Godot($name, $arguments) {
    $log = Join-Path $env:TEMP "ai_empire_$name.log"
    $p = Start-Process $Godot -ArgumentList $arguments -PassThru -NoNewWindow -RedirectStandardOutput $log -RedirectStandardError "$log.err"
    $null = $p.Handle
    return @{ Name = $name; Process = $p; Log = $log }
}
function Wait-Godot($run) {
    if (-not $run.Process.WaitForExit(240000)) { $run.Process.Kill(); Write-Output "$($run.Name): timed out"; return 1 }
    return $run.Process.ExitCode
}
# The import pass registers class_name scripts and new models on a fresh checkout.
$null = Wait-Godot (Start-Godot 'import' @('--headless', '--path', "`"$proj`"", '--import'))
# The suites share nothing, so they run side by side.
$runs = foreach ($suite in $Suites) { Start-Godot $suite @('--headless', '--path', "`"$proj`"", '--script', 'res://tests/run.gd', '--', $suite) }
$failed = 0
foreach ($run in $runs) {
    $code = Wait-Godot $run
    Get-Content $run.Log, "$($run.Log).err" | Where-Object { $_ -notmatch 'leaked at exit|were leaked|^\s+at: |Godot Engine v|^\s*$' }
    # A script error does not change Godot's exit code, so scan for it. A missing summary means a crash.
    $broken = Select-String -Path $run.Log, "$($run.Log).err" -Pattern 'SCRIPT ERROR|Parse Error' -Quiet
    $finished = Select-String -Path $run.Log -Pattern '^TOTAL FAILURES' -Quiet
    if ($code -ne 0 -or $broken -or -not $finished) { $failed++ }
}
Write-Output "SUITES FAILED: $failed of $($Suites.Count)"
exit [int]($failed -gt 0)
