# tools/validate_content.gd
# Headless-валидатор контента (SPECIFICATION.md, 14.1; задача M3A).
# Запуск: godot --headless --path . --script res://tools/validate_content.gd
# Exit code: 0 — ошибки отсутствуют; 1 — есть ошибки (предупреждения на
# exit code не влияют). Скрипт содержит только вывод; вся логика — в ContentDB.
extends SceneTree


func _initialize() -> void:
	print("validate_content: проверка data/ и localization/ru.csv")
	var script := load("res://autoload/ContentDB.gd")
	if script == null:
		print("ERROR: не удалось загрузить res://autoload/ContentDB.gd")
		quit(1)
		return
	# Экземпляр вне дерева: _ready не вызывается — load_all вручную.
	var content_db: Variant = script.new()
	var loaded: bool = content_db.load_all()
	var result: Dictionary = content_db.validate_all()
	var errors: Array = result["errors"]
	var warnings: Array = result["warnings"]
	for warning in warnings:
		print("WARN: ", warning)
	for error in errors:
		print("ERROR: ", error)
	if loaded and errors.is_empty():
		print("OK: контент валиден — героев: %d, способностей: %d, подвигов: %d, встреч: %d, ключей локализации: %d" % [
			content_db.heroes.size(), content_db.abilities.size(),
			content_db.achievements.size(), content_db.encounters.size(), content_db.localization.size()])
	else:
		print("FAILED: ошибок: %d, предупреждений: %d" % [errors.size(), warnings.size()])
	content_db.free()  # Node не RefCounted — без free() утечка ObjectDB.
	quit(0 if errors.is_empty() else 1)