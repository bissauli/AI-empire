param([string]$Godot = 'C:\Program Files (x86)\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe')
$proj = Split-Path $PSScriptRoot -Parent
$log = Join-Path $env:TEMP 'ai_empire_tests.log'
function Invoke-Godot($arguments) {
    $p = Start-Process $Godot -ArgumentList $arguments -PassThru -NoNewWindow -RedirectStandardOutput $log -RedirectStandardError "$log.err"
    $null = $p.Handle
    if (-not $p.WaitForExit(300000)) { $p.Kill(); Write-Error 'Godot timed out'; exit 1 }
    return $p.ExitCode
}
# The import pass registers class_name scripts on a fresh checkout.
$null = Invoke-Godot @('--headless', '--path', "`"$proj`"", '--import')
$code = Invoke-Godot @('--headless', '--path', "`"$proj`"", '--script', 'res://tests/run.gd')
Get-Content $log, "$log.err"
# A script error does not change Godot's exit code, so scan for it.
if (Select-String -Path $log, "$log.err" -Pattern 'SCRIPT ERROR|Parse Error' -Quiet) { exit 1 }
exit $code
