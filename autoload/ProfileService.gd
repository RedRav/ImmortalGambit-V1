# autoload/ProfileService.gd
# ProfileService — мета-прогресс (SPECIFICATION.md, 5.5, 13.8, 14.3):
# user://profile.json (подвиги + сводная статистика), вычисление открытых
# способностей из подвигов, evaluate_event(), FIFO-очередь уведомлений,
# reset_profile(). Тонкая обёртка: логика условий — в AchievementEngine,
# модель — в Profile (core/meta/* не знают о файлах и об этом autoload-е).
#
# - Запись атомарная: profile.json.tmp -> rename; ошибка записи не роняет
#   игру (сигнал save_failed + лог; способность остаётся открытой в памяти).
# - Повреждённый файл -> profile.corrupt.<timestamp>.json + профиль по
#   умолчанию (сигнал profile_corrupted).
# - Тесты: set_profile_path_for_tests() + set_content_for_tests() +
#   bootstrap() — реальный user://profile.json не затрагивается.
# - Бейдж «Новое» (11.8): профиль хранит new_abilities (открытые, но ещё не
#   просмотренные в Арсенале); evaluate_event дополняет список,
#   mark_ability_seen() снимает бейдж + пишет файл + сигнал ability_seen.
#   Список переживает перезапуск — бейдж активен, пока способность не
#   просмотрена (клик/наведение на карточку в Арсенале).
extends Node

const PROFILE_PATH := "user://profile.json"

## Профиль загружен (после bootstrap/reset).
signal profile_loaded(profile: Profile)
## Выданы новые подвиги/способности (испускается только когда есть новые).
signal unlocks_granted(new_achievements: Array, new_abilities: Array)
## Способность отмечена просмотренной в Арсенале (бейдж «Новое» снят, 11.8).
signal ability_seen(ability: StringName)
## Профиль повреждён/нечитаем (создан профиль по умолчанию).
signal profile_corrupted(message: String)
## Не удалось сохранить профиль (игра продолжает работу).
signal save_failed(message: String)

var _profile: Profile = null
var _content: Dictionary = {}
var _content_injected := false
var _profile_path := PROFILE_PATH
var _notifications: Array = []  # FIFO: {achievements, abilities, saved}
var _bootstrapped := false


func _ready() -> void:
	bootstrap()


## Загрузка/создание профиля + сигнал profile_loaded. Идемпотентно.
## В тестах вызывается явно после set_profile_path_for_tests/set_content_for_tests.
func bootstrap() -> void:
	if _bootstrapped:
		return
	_bootstrapped = true
	_content = _resolve_content()
	_load_or_create()
	profile_loaded.emit(_profile)


## Путь файла профиля (тесты: user://test_*.json). Вызывать до bootstrap().
func set_profile_path_for_tests(path: String) -> void:
	_profile_path = path


## Контент для движка/профиля (тесты). Без явной установки берётся у
## autoload-а ContentDB (в --script режиме autoload-ы доступны).
func set_content_for_tests(content: Dictionary) -> void:
	_content = content
	_content_injected = true


func get_profile() -> Profile:
	return _profile


func get_unlocked_for_hero(hero_id: StringName) -> Array[StringName]:
	return _profile.get_unlocked_for_hero(StringName(str(hero_id)), _content)


func get_unlocked_abilities() -> Array[StringName]:
	return _profile.get_unlocked_abilities(_content)


func is_ability_unlocked(id: StringName) -> bool:
	return get_unlocked_abilities().has(id)


func get_completed_achievements() -> Array[StringName]:
	return _profile.completed_achievements.duplicate()


func is_achievement_completed(id: StringName) -> bool:
	return _profile.is_achievement_completed(id)


## Бейдж «Новое» (11.8): способность открыта, но ещё не просмотрена в
## Арсенале. Список живёт в профиле (переживает перезапуск — бейдж активен,
## пока способность не просмотрена).
func is_ability_new(id: StringName) -> bool:
	return _profile.new_abilities.has(id)


func get_new_abilities() -> Array[StringName]:
	return _profile.new_abilities.duplicate()


## Отметить способность просмотренной (клик/наведение на карточку в
## Арсенале): снять бейдж, записать файл, сигнал ability_seen. Повторный
## вызов — no-op (бейджа и так нет).
func mark_ability_seen(id: StringName) -> void:
	if not _profile.mark_ability_seen(id):
		return
	_save_profile()
	ability_seen.emit(id)


## Проверка подвигов по событию (13.8): движок -> новые подвиги в профиль ->
## новые способности (награды минус уже открытые) -> СРАЗУ атомарная запись ->
## уведомление в FIFO-очередь -> сигнал unlocks_granted -> возврат результата.
## Повторный вызов с тем же событием возвращает пустой результат
## (идемпотентность).
func evaluate_event(event_type: StringName, context: Dictionary) -> Dictionary:
	var new_achievements := AchievementEngine.evaluate(_profile, event_type, context, _content)
	var new_abilities: Array[StringName] = []
	if not new_achievements.is_empty():
		var before := _profile.get_unlocked_abilities(_content)
		for id in new_achievements:
			_profile.complete_achievement(id)
		for id in _profile.get_unlocked_abilities(_content):
			if not before.has(id):
				new_abilities.append(id)
		# Бейдж «Новое» (11.8): выданные способности — не просмотренные.
		for id in new_abilities:
			_profile.mark_ability_new(id)
		var saved := _save_profile()
		_notifications.append({
			"achievements": new_achievements,
			"abilities": new_abilities,
			"saved": saved,
		})
		unlocks_granted.emit(new_achievements, new_abilities)
	return {"new_achievements": new_achievements, "new_abilities": new_abilities}


## Забрать и опустошить очередь уведомлений (FIFO; 13.8).
func drain_unlock_notifications() -> Array:
	var result := _notifications.duplicate()
	_notifications.clear()
	return result


## Сводная статистика (13.8): инкремент известных ключей + немедленная
## атомарная запись. Неизвестные ключи игнорируются с предупреждением.
func update_stats(delta: Dictionary) -> void:
	for key in delta.keys():
		var key_string := str(key)
		if Profile.STAT_KEYS.has(key_string):
			_profile.stats[key_string] = int(_profile.stats[key_string]) + int(delta[key])
		else:
			push_warning("ProfileService: неизвестный ключ статистики '%s' проигнорирован" % key_string)
	_save_profile()


## Сброс профиля к стартовому состоянию (18 способностей, 0 подвигов; 14.3).
## run.json НЕ затрагивается. Очередь уведомлений очищается.
func reset_profile() -> void:
	_profile = Profile.create_default()
	_notifications.clear()
	_save_profile()
	profile_loaded.emit(_profile)


## Отладка (14.4, F9): открыть ВСЕ подвиги (и производные способности) в
## профиле — для тестирования Арсенала/черновиков. Вызывается сценами только
## при OS.is_debug_build(). Идемпотентно; пишет файл и излучает
## unlocks_granted (те же побочные эффекты, что и evaluate_event).
func debug_unlock_all() -> Dictionary:
	if _profile == null:
		bootstrap()
	var before := _profile.get_unlocked_abilities(_content)
	var new_achievements: Array[StringName] = []
	for entry_variant in _content.get("achievements", []):
		var record: Dictionary = entry_variant
		var id := StringName(str(record.get("id", "")))
		if id != &"" and not _profile.is_achievement_completed(id):
			_profile.complete_achievement(id)
			new_achievements.append(id)
	var new_abilities: Array[StringName] = []
	if new_achievements.is_empty():
		return {"new_achievements": new_achievements, "new_abilities": new_abilities}
	for id in _profile.get_unlocked_abilities(_content):
		if not before.has(id):
			new_abilities.append(id)
	# Бейдж «Новое» (11.8): выданные способности — не просмотренные.
	for id in new_abilities:
		_profile.mark_ability_new(id)
	var saved := _save_profile()
	_notifications.append({
		"achievements": new_achievements,
		"abilities": new_abilities,
		"saved": saved,
	})
	unlocks_granted.emit(new_achievements, new_abilities)
	return {"new_achievements": new_achievements, "new_abilities": new_abilities}


# ============================================================================
# Внутреннее
# ============================================================================

func _resolve_content() -> Dictionary:
	if _content_injected:
		return _content
	var main_loop := Engine.get_main_loop()
	if main_loop is SceneTree:
		var content_db := (main_loop as SceneTree).root.get_node_or_null("ContentDB")
		if content_db != null and content_db.has_method("get_content"):
			return content_db.get_content()
	push_warning("ProfileService: контент недоступен (ContentDB не загружен); подвиги выполняться не будут")
	return {}


func _load_or_create() -> void:
	if not FileAccess.file_exists(_profile_path):
		_profile = Profile.create_default()
		return
	var file := FileAccess.open(_profile_path, FileAccess.READ)
	if file == null:
		_handle_corrupt("не удалось открыть %s (код %d)" % [_profile_path, FileAccess.get_open_error()])
		return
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
		return
	if not (json.data is Dictionary):
		_handle_corrupt("корень profile.json должен быть объектом")
		return
	var data: Dictionary = json.data
	var version := int(data.get("version", Profile.CURRENT_VERSION))
	if version > Profile.CURRENT_VERSION:
		push_warning("ProfileService: версия профиля %d больше текущей %d — читаю известные поля" % [version, Profile.CURRENT_VERSION])
	elif version < 1:
		_handle_corrupt("неизвестная версия профиля %d (в MVP только версия 1)" % version)
		return
	var profile := Profile.new()
	profile.from_dict(data)
	_filter_unknown_achievements(profile)
	_profile = profile


## Неизвестные ID подвигов — игнор с предупреждением (прямая совместимость;
## 13.8/14.3): профиль не знает каталог, фильтрует сервис по контенту.
func _filter_unknown_achievements(profile: Profile) -> void:
	var catalog: Variant = _content.get("achievements", [])
	if not (catalog is Array):
		return
	var known: Dictionary = {}
	for entry in catalog:
		if entry is Dictionary:
			known[StringName(str((entry as Dictionary).get("id", "")))] = true
	var filtered: Array[StringName] = []
	for id in profile.completed_achievements:
		if known.has(id):
			filtered.append(id)
		else:
			push_warning("ProfileService: неизвестный ID подвига '%s' игнорируется" % str(id))
	profile.completed_achievements = filtered


func _handle_corrupt(reason: String) -> void:
	var message := "profile.json повреждён: %s — создан профиль по умолчанию" % reason
	push_warning("[ProfileService] " + message)
	_move_corrupt_file()
	_profile = Profile.create_default()
	profile_corrupted.emit(message)


## Переименование повреждённого файла в profile.corrupt.<timestamp>.json
## (при коллизии — суффикс _2, _3, ...).
func _move_corrupt_file() -> void:
	var directory := _profile_path.get_base_dir()
	var file_name := _profile_path.get_file()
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
		push_warning("[ProfileService] не удалось переименовать повреждённый файл %s (код %d)" % [_profile_path, error])


## Атомарная запись: tmp -> rename. Ошибка не роняет игру: лог + save_failed;
## старый файл не повреждается; профиль в памяти остаётся актуальным.
func _save_profile() -> bool:
	if _profile == null:
		return false
	var tmp_path := _profile_path + ".tmp"
	var file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		var message := "не удалось создать %s (код %d)" % [tmp_path, FileAccess.get_open_error()]
		push_error("[ProfileService] " + message)
		save_failed.emit(message)
		return false
	file.store_string(JSON.stringify(_profile.to_dict(), "\t"))
	var flush_error := file.get_error()
	file.close()
	if flush_error != OK:
		var message := "ошибка записи %s (код %d)" % [tmp_path, flush_error]
		push_error("[ProfileService] " + message)
		save_failed.emit(message)
		_remove_quietly(tmp_path)
		return false
	var directory := _profile_path.get_base_dir()
	var dir := DirAccess.open(directory)
	if dir == null:
		var message := "не удалось открыть каталог %s" % directory
		push_error("[ProfileService] " + message)
		save_failed.emit(message)
		_remove_quietly(tmp_path)
		return false
	var rename_error := dir.rename(tmp_path.get_file(), _profile_path.get_file())
	if rename_error != OK:
		var message := "не удалось переименовать %s -> %s (код %d)" % [tmp_path, _profile_path, rename_error]
		push_error("[ProfileService] " + message)
		save_failed.emit(message)
		_remove_quietly(tmp_path)
		return false
	return true


func _remove_quietly(path: String) -> void:
	var dir := DirAccess.open(path.get_base_dir())
	if dir != null:
		dir.remove(path.get_file())