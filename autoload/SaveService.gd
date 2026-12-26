# autoload/SaveService.gd
# SaveService — сохранение/загрузка забега (SPECIFICATION.md, 14.3):
# user://run.json (один слот в MVP), атомарная запись (run.json.tmp -> rename;
# при ошибке старый файл не повреждается), battle_snapshot внутри run.json.
#
# - Повреждённый файл (не-JSON / не-объект) -> run.corrupt.<timestamp>.json +
#   load_run() == null (причина — в лог; забега нет).
# - Версия != RunState.VERSION -> понятное сообщение + null; БЕЗ переименования
#   (файл может быть прочитан будущей версией — не угадываем).
# - run.json НЕ зависит от profile.json (разные файлы; 14.3).
# - Тесты: set_run_path_for_tests() — реальный user://run.json не затрагивается.
extends Node

const RUN_PATH := "user://run.json"

var _run_path: String = RUN_PATH


## Путь для тестов (до bootstrap/первого обращения).
func set_run_path_for_tests(path: String) -> void:
	_run_path = path


## Есть ли сохранённый забег.
func has_run() -> bool:
	return FileAccess.file_exists(_run_path)


## Сохранить забег (атомарно: tmp -> rename). true — успех.
func save_run(run_state: RunState) -> bool:
	if run_state == null:
		push_error("[SaveService] save_run: run_state == null")
		return false
	var tmp_path := _run_path + ".tmp"
	var file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		push_error("[SaveService] не удалось создать %s (код %d)" % [tmp_path, FileAccess.get_open_error()])
		return false
	file.store_string(JSON.stringify(run_state.to_dict(), "\t"))
	var flush_error := file.get_error()
	file.close()
	if flush_error != OK:
		push_error("[SaveService] ошибка записи %s (код %d)" % [tmp_path, flush_error])
		_remove_quietly(tmp_path)
		return false
	var dir := DirAccess.open(_run_path.get_base_dir())
	if dir == null:
		push_error("[SaveService] не удалось открыть каталог %s" % _run_path.get_base_dir())
		_remove_quietly(tmp_path)
		return false
	var rename_error := dir.rename(tmp_path.get_file(), _run_path.get_file())
	if rename_error != OK:
		push_error("[SaveService] не удалось переименовать %s -> %s (код %d)" % [tmp_path, _run_path, rename_error])
		_remove_quietly(tmp_path)
		return false
	return true


## Загрузить забег; null — нет файла / повреждён / несовместимая версия.
func load_run() -> RunState:
	if not FileAccess.file_exists(_run_path):
		return null
	var file := FileAccess.open(_run_path, FileAccess.READ)
	if file == null:
		_handle_corrupt("не удалось открыть %s (код %d)" % [_run_path, FileAccess.get_open_error()])
		return null
	var text := file.get_as_text()
	file.close()
	# M8 (экспорт): сравнение по кодовой точке — литерал "\ufeff" в упакованной
	# сборке Godot 4.8 компилируется в пустую строку (ContentDB._parse_json).
	if text.length() > 0 and text.unicode_at(0) == 0xFEFF:
		text = text.substr(1)
	var json := JSON.new()
	var parse_error := json.parse(text)
	if parse_error != OK:
		_handle_corrupt("ошибка JSON на строке %d: %s" % [json.get_error_line(), json.get_error_message()])
		return null
	if not (json.data is Dictionary):
		_handle_corrupt("корень run.json должен быть объектом")
		return null
	var data: Dictionary = json.data
	var version := int(data.get("version", 0))
	if version != RunState.VERSION:
		# Версия не угадывается: файл НЕ переименовываем (его может прочитать
		# будущая версия; текущая — просто не берёт).
		push_warning("[SaveService] run.json: версия %d несовместима с текущей %d — забег не загружен" % [version, RunState.VERSION])
		return null
	return RunState.from_dict(data)


## Удалить сохранение (после итогов / нового забега).
func delete_run() -> void:
	if FileAccess.file_exists(_run_path):
		_remove_quietly(_run_path)


## Забег завершён (победа/поражение): сохранение с флагом finished. Вызывать
## после mark_finished; удаление — delete_run() (по желанию UI после итогов).
func finish_run(run_state: RunState) -> bool:
	return save_run(run_state)


# ============================================================================
# Внутреннее
# ============================================================================

func _handle_corrupt(reason: String) -> void:
	push_warning("[SaveService] run.json повреждён: %s — забег сброшен" % reason)
	_move_corrupt_file()


## Переименование повреждённого файла в run.corrupt.<timestamp>.json
## (при коллизии — суффикс _2, _3, ...).
func _move_corrupt_file() -> void:
	var directory := _run_path.get_base_dir()
	var file_name := _run_path.get_file()
	var base := file_name.get_basename()
	var extension := file_name.get_extension()
	var timestamp := int(Time.get_unix_time_from_system())
	var dir := DirAccess.open(directory)
	if dir == null:
		return
	var target_name := "%s.corrupt.%d.%s" % [base, timestamp, extension]
	var suffix := 2
	while dir.file_exists(target_name):
		target_name = "%s.corrupt.%d_%d.%s" % [base, timestamp, suffix, extension]
		suffix += 1
	var error := dir.rename(file_name, target_name)
	if error != OK:
		push_warning("[SaveService] не удалось переименовать повреждённый файл %s (код %d)" % [_run_path, error])


func _remove_quietly(path: String) -> void:
	var dir := DirAccess.open(path.get_base_dir())
	if dir != null:
		dir.remove(path.get_file())