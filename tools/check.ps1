# tools/check.ps1
# Runs the headless test suite (SPECIFICATION.md, 15.1).
# Usage (from the project root): powershell -ExecutionPolicy Bypass -File tools/check.ps1
# Optional: set $env:GODOT to a custom Godot executable path.
$godot = if ($env:GODOT) { $env:GODOT } else { 'godot' }
& $godot --headless --path . --script res://tests/run_tests.gd
exit $LASTEXITCODE
