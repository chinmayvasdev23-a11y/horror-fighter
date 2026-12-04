# Runs the test suite headless on Windows (D-23).
#   powershell -ExecutionPolicy Bypass -File tools\run_tests.ps1
#   powershell -ExecutionPolicy Bypass -File tools\run_tests.ps1 --filter=meter
# Set $env:GODOT to the editor executable if it is not on PATH.
param([Parameter(ValueFromRemainingArguments = $true)] [string[]] $Rest)

$godot = if ($env:GODOT) { $env:GODOT } else { "godot" }
$root = Resolve-Path (Join-Path $PSScriptRoot "..")
$log = New-TemporaryFile

Write-Host "== Importing project (first run can take a while)"
& $godot --headless --path $root --import *> $null

Write-Host "== Running tests"
$runArgs = @("--headless", "--path", $root, "res://tests/test_runner.tscn", "--") + $Rest
& $godot @runArgs 2>&1 | Tee-Object -FilePath $log
$status = $LASTEXITCODE

if (Select-String -Path $log -Pattern "SCRIPT ERROR|Parse Error|Failed to load script|Compile Error" -Quiet) {
    Write-Host ""
    Write-Host "Script errors were printed during the run (see above). Failing."
    $status = 1
}

Write-Host ""
Write-Host "== Validating content"
& $godot --headless --path $root -s res://tools/headless/validate_content.gd 2>&1 | Tee-Object -FilePath $log -Append
if ($LASTEXITCODE -ne 0) { $status = 1 }

Remove-Item $log -ErrorAction SilentlyContinue
exit $status
