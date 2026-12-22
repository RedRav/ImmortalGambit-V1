#!/usr/bin/env bash
# tools/check.sh
# Runs the headless test suite (SPECIFICATION.md, 15.1).
# Usage (from the project root): bash tools/check.sh
# Optional: set GODOT to a custom Godot executable path.
godot_cmd="${GODOT:-godot}"
"$godot_cmd" --headless --path . --script res://tests/run_tests.gd
exit $?
