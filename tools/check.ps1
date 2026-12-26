# tools/check.ps1
# Полный набор проверки (SPECIFICATION.md 15.1): headless-загрузка проекта,
# валидация контента, все тесты, симуляция 20 забегов (новый профиль, random).
# Usage (from the project root): powershell -ExecutionPolicy Bypass -File tools/check.ps1
# Optional: set $env:GODOT to a custom Godot executable path.
$godot = if ($env:GODOT) { $env:GODOT } else { 'godot' }
& $godot --headless --path . --import
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& $godot --headless --path . --script res://tools/validate_content.gd
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& $godot --headless --path . --script res://tests/run_tests.gd
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& $godot --headless --path . --script res://tools/simulate_run.gd -- --seeds=20 --policy=random
exit $LASTEXITCODE
