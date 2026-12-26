#!/usr/bin/env bash
# tools/check.sh
# Полный набор проверки (SPECIFICATION.md 15.1): headless-загрузка проекта,
# валидация контента, все тесты, симуляция 20 забегов (новый профиль, random).
# Usage (from the project root): bash tools/check.sh
# Optional: set GODOT to a custom Godot executable path.
godot_cmd="${GODOT:-godot}"
"$godot_cmd" --headless --path . --import || exit $?
"$godot_cmd" --headless --path . --script res://tools/validate_content.gd || exit $?
"$godot_cmd" --headless --path . --script res://tests/run_tests.gd || exit $?
"$godot_cmd" --headless --path . --script res://tools/simulate_run.gd -- --seeds=20 --policy=random
exit $?
