#!/usr/bin/env bash
# tools/check.sh
# РџРѕР»РЅС‹Р№ РЅР°Р±РѕСЂ РїСЂРѕРІРµСЂРєРё (SPECIFICATION.md 15.1): headless-Р·Р°РіСЂСѓР·РєР° РїСЂРѕРµРєС‚Р°,
# РІР°Р»РёРґР°С†РёСЏ РєРѕРЅС‚РµРЅС‚Р°, РІСЃРµ С‚РµСЃС‚С‹, СЃРёРјСѓР»СЏС†РёСЏ 20 Р·Р°Р±РµРіРѕРІ (РЅРѕРІС‹Р№ РїСЂРѕС„РёР»СЊ, random).
# Usage (from the project root): bash tools/check.sh
# Optional: set GODOT to a custom Godot executable path.
godot_cmd="${GODOT:-godot}"
"$godot_cmd" --headless --path . --import || exit $?
"$godot_cmd" --headless --path . --script res://tools/validate_content.gd || exit $?
"$godot_cmd" --headless --path . --script res://tests/run_tests.gd || exit $?
"$godot_cmd" --headless --path . --script res://tools/simulate_run.gd -- --seeds=20 --policy=random
exit $?
