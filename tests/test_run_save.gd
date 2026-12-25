# tests/test_run_save.gd
# Тесты SaveService (SPECIFICATION.md, 14.3; M5): атомарный round-trip
# (run.json.tmp -> rename), повреждённый файл -> run.corrupt.<ts>.json + null,
# несовместимая версия -> null БЕЗ переименования, отсутствующий файл -> null,
# удаление, флаг finished, battle_snapshot/encounter_stats переживают
# round-trip, независимость run.json от profile.json. Группа: run
# (фильтр --filter=test_run). Файлы: user://test_run_* (уборка в _teardown).
# Реальные user://run.json и profile.json не затрагиваются.
extends "res://tests/assertions.gd"

var _content: Dictionary = {}
## Node-экземпляры, созданные тестами (освобождаются в _teardown).
var _created: Array = []


# ============================================================================
# Round-trip и атомарность
# ============================================================================

func test_round_trip() -> void:
	var service: Variant = _make_save("rt")
	var run := _progressed_run()
	assert_true(service.save_run(run), "save_run: успех")
	assert_true(service.has_run(), "has_run после сохранения")
	var loaded: RunState = service.load_run()
	assert_not_null(loaded, "load_run: не null")
	if loaded == null:
		return
	# Полный round-trip: to_dict совпадает (глубокое сравнение; JSON.parse
	# возвращает float для чисел — нормализуем, см. _normalize_numbers).
	assert_true(_normalize_numbers(loaded.to_dict()) == _normalize_numbers(run.to_dict()),
		"to_dict идентичен после round-trip")
	assert_eq(loaded.seed_value, 123, "seed сохранён")
	assert_eq(loaded.current_node_id, run.current_node_id, "текущий узел сохранён")
	var king: Dictionary = loaded.heroes.get("king", {})
	assert_eq(int(king.get("xp", -1)), 6, "xp героя сохранён")
	assert_eq(loaded.draft_counter, 3, "draft_counter сохранён")
	assert_eq(loaded.run_stats.total_captures, 2, "run_stats сохранён")
	assert_eq(loaded.run_stats.queen_captured_count, 1, "queen_captured сохранён")
	assert_eq(loaded.encounter_stats.white_losses, 1, "encounter_stats восстановлен из снимка")
	assert_true(loaded.encounter_stats.promoted_to_queen, "флаг превращения в ферзя")


func test_save_overwrite_and_no_tmp_left() -> void:
	var service: Variant = _make_save("ow")
	var run := RunState.new_run(5)
	assert_true(service.save_run(run), "первое сохранение")
	run.draft_counter = 9
	assert_true(service.save_run(run), "второе сохранение (перезапись)")
	var loaded: RunState = service.load_run()
	assert_not_null(loaded, "загружено после перезаписи")
	if loaded != null:
		assert_eq(loaded.draft_counter, 9, "загружено ПОСЛЕДНЕЕ состояние")
	assert_false(FileAccess.file_exists(_save_path("ow") + ".tmp"), ".tmp не остаётся после save")


func test_save_failure_keeps_old_file() -> void:
	var service: Variant = _make_save("fail")
	var run := RunState.new_run(6)
	assert_true(service.save_run(run), "начальное сохранение")
	# Путь в несуществующем каталоге: запись должна вернуть false, НЕ повредив
	# старый файл (атомарность: tmp -> rename; ошибка до/во время rename).
	var broken: Variant = load("res://autoload/SaveService.gd").new()
	_created.append(broken)
	broken.set_run_path_for_tests("user://no_such_dir_xyz/run.json")
	assert_false(broken.save_run(run), "сохранение в несуществующий каталог: false")
	var loaded: RunState = service.load_run()
	assert_not_null(loaded, "старый файл цел")
	if loaded != null:
		assert_eq(loaded.seed_value, 6, "seed старого файла")


# ============================================================================
# Повреждения и версии
# ============================================================================

func test_corrupt_json_renamed() -> void:
	var service: Variant = _make_save("corrupt")
	_write_text(_save_path("corrupt"), "это вообще не json {{{")
	assert_null(service.load_run(), "повреждённый файл: null")
	assert_false(FileAccess.file_exists(_save_path("corrupt")), "run.json переименован")
	assert_true(_count_files_with_prefix("test_run_save_corrupt.corrupt.") >= 1,
		"создана копия run.corrupt.<timestamp>.json")
	assert_null(service.load_run(), "повторная загрузка: null (файла нет)")


func test_corrupt_root_not_object_renamed() -> void:
	var service: Variant = _make_save("corrupt2")
	_write_text(_save_path("corrupt2"), "[1, 2, 3]")
	assert_null(service.load_run(), "корень не объект: null")
	assert_false(FileAccess.file_exists(_save_path("corrupt2")), "run.json переименован")
	assert_true(_count_files_with_prefix("test_run_save_corrupt2.corrupt.") >= 1,
		"создана corrupt-копия")


func test_version_mismatch_null_without_rename() -> void:
	var service: Variant = _make_save("ver")
	var run := RunState.new_run(8)
	assert_true(service.save_run(run), "сохранение")
	# Подменяем версию в файле (симуляция сохранения будущей версией).
	var json := JSON.new()
	assert_eq(json.parse(_read_text(_save_path("ver"))), OK, "файл — валидный JSON")
	var data: Dictionary = json.data
	data["version"] = 999
	_write_text(_save_path("ver"), JSON.stringify(data))
	assert_null(service.load_run(), "версия 999: null")
	assert_true(FileAccess.file_exists(_save_path("ver")), "файл НЕ переименован (прочитает будущая версия)")
	assert_eq(_count_files_with_prefix("test_run_save_ver.corrupt."), 0, "corrupt-копии нет")
	# Возврат к версии 1 — забег загружается.
	data["version"] = RunState.VERSION
	_write_text(_save_path("ver"), JSON.stringify(data))
	var loaded: RunState = service.load_run()
	assert_not_null(loaded, "версия 1: загружено")
	if loaded != null:
		assert_eq(loaded.seed_value, 8, "seed")


func test_missing_file_returns_null() -> void:
	var service: Variant = _make_save("missing")
	assert_false(service.has_run(), "has_run: false")
	assert_null(service.load_run(), "нет файла: null")
	service.delete_run()  # файла нет — не ошибка


# ============================================================================
# Удаление, флаг итога, снимок, независимость
# ============================================================================

func test_delete_run() -> void:
	var service: Variant = _make_save("del")
	var run := RunState.new_run(9)
	assert_true(service.save_run(run), "сохранение")
	service.delete_run()
	assert_false(service.has_run(), "has_run после удаления: false")
	assert_null(service.load_run(), "load после удаления: null")


func test_finish_run_flag() -> void:
	var service: Variant = _make_save("fin")
	var run := RunState.new_run(10)
	run.mark_finished(RunState.RESULT_WON)
	assert_true(service.finish_run(run), "finish_run: успех")
	var loaded: RunState = service.load_run()
	assert_not_null(loaded, "загружено")
	if loaded == null:
		return
	assert_true(loaded.is_finished(), "забег завершён")
	assert_eq(loaded.finish_result, RunState.RESULT_WON, "результат: won")


func test_battle_snapshot_survives_round_trip() -> void:
	var service: Variant = _make_save("snap")
	var run := _progressed_run()
	assert_true(service.save_run(run), "сохранение")
	var loaded: RunState = service.load_run()
	assert_not_null(loaded, "загружено")
	if loaded == null:
		return
	assert_true(_normalize_numbers(loaded.battle_snapshot) == _normalize_numbers(run.battle_snapshot),
		"battle_snapshot идентичен")
	assert_true(_normalize_numbers(loaded.encounter_stats.to_dict()) == _normalize_numbers(run.encounter_stats.to_dict()),
		"encounter_stats восстановлен из снимка")
	assert_eq(loaded.encounter_stats.stage_index, 1, "stage_index из снимка")


func test_run_json_independent_of_profile() -> void:
	var content := _real_content()
	var save_service: Variant = _make_save("indep")
	var profile_path := "user://test_run_profile_indep.json"
	var run := RunState.new_run(11)
	assert_true(save_service.save_run(run), "сохранение забега")
	assert_false(FileAccess.file_exists(profile_path), "save_run НЕ создаёт profile.json")
	var run_text_before := _read_text(_save_path("indep"))
	var profile: Variant = _make_profile(content, "indep")
	profile.update_stats({"runs_started": 1})
	profile.reset_profile()
	assert_eq(_read_text(_save_path("indep")), run_text_before,
		"run.json не меняется после сохранений профиля")
	assert_true(FileAccess.file_exists(profile_path), "profile.json создан ProfileService")
	# Повреждённый profile.json не мешает загрузке run.json.
	_write_text(profile_path, "{{{broken")
	assert_not_null(save_service.load_run(), "load_run независим от повреждённого profile.json")


# ============================================================================
# Журнал открытий забега (M6C: RunResult «новые за забег» + бейдж «Новое!»)
# ============================================================================

func test_unlock_log_round_trip() -> void:
	var service: Variant = _make_save("ulog")
	var run := RunState.new_run(9)
	run.record_unlocks({"achievements": ["ach_first_capture"], "abilities": ["pawn_bayonet", "pawn_bayonet"]})
	run.record_unlocks({"achievements": [], "abilities": ["pawn_reform"]})
	assert_eq(run.run_achievements.size(), 1, "record_unlocks: подвиг записан")
	assert_eq(run.run_abilities.size(), 2, "record_unlocks: способности без дублей")
	assert_true(run.is_ability_new_in_run(&"pawn_bayonet"), "is_ability_new_in_run: открыта в забеге")
	assert_false(run.is_ability_new_in_run(&"queen_phoenix"), "is_ability_new_in_run: чужая способность")
	assert_true(service.save_run(run), "save_run: успех")
	var loaded: RunState = service.load_run()
	assert_not_null(loaded, "load_run: не null")
	if loaded == null:
		return
	assert_eq(loaded.run_achievements, run.run_achievements, "run_achievements пережил round-trip")
	assert_eq(loaded.run_abilities, run.run_abilities, "run_abilities пережил round-trip")
	var copied := run.clone()
	assert_eq(copied.run_abilities.size(), 2, "clone копирует журнал")
	# Старое сохранение без ключей (VERSION не менялся): пустые списки.
	var legacy := run.to_dict()
	legacy.erase("run_achievements")
	legacy.erase("run_abilities")
	var from_legacy := RunState.from_dict(legacy)
	assert_true(from_legacy.run_achievements.is_empty(), "старый формат: run_achievements пуст")
	assert_true(from_legacy.run_abilities.is_empty(), "старый формат: run_abilities пуст")


# ============================================================================
# Вспомогательное
# ============================================================================

## Забег с прогрессом: узлы вошли/завершили, xp героя, снимок боя, статистика.
func _progressed_run() -> RunState:
	var run := RunState.new_run(123)
	var available := run.get_available_nodes()
	assert_false(available.is_empty(), "старт: есть доступные узлы")
	if available.is_empty():
		return run
	run.enter_node(available[0])
	run.complete_node(run.current_node_id)
	available = run.get_available_nodes()
	if not available.is_empty():
		run.enter_node(available[0])
	run.heroes["king"]["xp"] = 6
	run.heroes["king"]["abilities"] = ["king_last_stand"]
	run.draft_counter = 3
	run.run_stats.total_captures = 2
	run.run_stats.queen_captured_count = 1
	var stats := EncounterStats.new()
	stats.reset_for_encounter(&"militia_1")
	stats.on_white_loss()
	stats.on_promotion_to_queen()
	stats.stage_index = 1
	run.encounter_stats = stats
	run.battle_snapshot = {
		"encounter_id": "militia_1",
		"stage_index": 1,
		"heroes": {"king": {"xp": 6, "level": 2, "abilities": ["king_last_stand"]}},
		"ai_seed": 777,
		"encounter_stats": stats.to_dict(),
		"run_stats": run.run_stats.to_dict(),
		"draft_counter": 3,
	}
	return run


func _make_save(suffix: String) -> Variant:
	var script := load("res://autoload/SaveService.gd")
	var service: Variant = script.new()
	_created.append(service)
	service.set_run_path_for_tests(_save_path(suffix))
	return service


func _save_path(suffix: String) -> String:
	return "user://test_run_save_%s.json" % suffix


func _real_content() -> Dictionary:
	if _content.is_empty():
		var db: Variant = load("res://autoload/ContentDB.gd").new()
		_created.append(db)
		assert_true(db.load_all(), "load_all(): %s" % str(db.load_errors))
		_content = db.get_content()
	return _content


func _make_profile(content: Dictionary, suffix: String) -> Variant:
	var script := load("res://autoload/ProfileService.gd")
	var service: Variant = script.new()
	_created.append(service)
	service.set_profile_path_for_tests("user://test_run_profile_%s.json" % suffix)
	service.set_content_for_tests(content)
	service.bootstrap()
	return service


func _write_text(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	assert_not_null(file, "открыть %s на запись" % path)
	if file == null:
		return
	file.store_string(text)
	file.close()


func _read_text(path: String) -> String:
	if not FileAccess.file_exists(path):
		return "<missing>"
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return "<unreadable>"
	var text := file.get_as_text()
	file.close()
	return text


func _count_files_with_prefix(prefix: String) -> int:
	var dir := DirAccess.open("user://")
	if dir == null:
		return -1
	var count := 0
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not dir.current_is_dir() and entry.begins_with(prefix):
			count += 1
		entry = dir.get_next()
	dir.list_dir_end()
	return count


## JSON.parse возвращает float для ВСЕХ чисел; from_dict приводит int явно,
## а battle_snapshot хранится как есть (потребители — restore_stage/from_dict —
## приводят типы сами). Для строгого сравнения round-trip целые float -> int.
func _normalize_numbers(value: Variant) -> Variant:
	if value is Dictionary:
		var result: Dictionary = {}
		for key in (value as Dictionary).keys():
			result[key] = _normalize_numbers((value as Dictionary)[key])
		return result
	if value is Array:
		var result: Array = []
		for item in (value as Array):
			result.append(_normalize_numbers(item))
		return result
	if value is float and value == value and value == floor(value):  # value == value: отсев NaN
		return int(value)
	return value


func _teardown() -> void:
	for instance in _created:
		if is_instance_valid(instance):
			instance.free()
	_created.clear()
	_sweep_test_files()


## Удалить временные файлы user://test_run_* (включая .tmp и corrupt-копии).
func _sweep_test_files() -> void:
	var dir := DirAccess.open("user://")
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not dir.current_is_dir() and entry.begins_with("test_run_"):
			dir.remove(entry)
		entry = dir.get_next()
	dir.list_dir_end()