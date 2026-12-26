# tools/simulate_run.gd
# CLI-симулятор забегов (SPECIFICATION.md, 15.6; задача M5): headless-прогон
# полных забегов через RunSimulator (реальные данные + реальные AI-профили).
#
# Аргументы (после --):
#   --seeds=a..b          — семена a..b (включительно);
#   --seeds=N             — N забегов, семена 1..N;
#   --policy=random|greedy|strong — политика белых (по умолчанию random);
#                           strong (M8): белые — Search veteran (сильная
#                           сторона для наблюдений «забег проходим», 15.6);
#   --profile=new|full    — профиль: новый (18 способностей) или все подвиги
#                           открыты (полный пул черновиков); по умолчанию new;
#   --sandbox             — песочница (по умолчанию): user://test_sim_* файлы;
#                           реальные user://run.json и profile.json НЕ
#                           затрагиваются, временные файлы удаляются после;
#   --no-sandbox          — реальные пути (run.json/profile.json перезаписываются);
#   --tag=X               — песочница с суффиксом (test_sim_X_profile.json):
#                           параллельные прогоны не конфликтуют за файлы.
#
# Код возврата: 0 — все прогоны завершились и ошибок нет; 1 — иначе
# (ошибка прогона / забег не завершён / ошибка загрузки).
extends SceneTree

const SIM_PROFILE_PATH := "user://test_sim_profile.json"
const SIM_RUN_PATH := "user://test_sim_run.json"
const REAL_PROFILE_PATH := "user://profile.json"
const REAL_RUN_PATH := "user://run.json"

var _seeds: Array[int] = []
var _policy := "random"
var _profile_mode := "new"
var _sandbox := true
## Суффикс песочницы (--tag=X): test_sim_X_* — параллельные прогоны изолированы.
var _tag := ""
## Node-экземпляры, созданные скриптом (освободить перед выходом).
var _created: Array = []


func _initialize() -> void:
	_parse_args()
	if _seeds.is_empty():
		print("ERROR: не заданы семена (--seeds=a..b или --seeds=N)")
		quit(1)
		return
	var content := _load_content()
	if content.is_empty():
		print("ERROR: не удалось загрузить контент")
		quit(1)
		return
	var profile_service: Variant = _setup_profile(content)
	if profile_service == null:
		print("ERROR: не удалось создать ProfileService")
		quit(1)
		return
	var save_service: Variant = _setup_save()
	var sim := RunSimulator.new(content, profile_service, save_service)
	print("=== Симуляция: %d прогонов, policy=%s, profile=%s, sandbox=%s ===" % [
		_seeds.size(), _policy, _profile_mode, str(_sandbox)])
	var total_ms := Time.get_ticks_msec()
	var won := 0
	var lost := 0
	var runs_with_errors := 0
	for seed_value in _seeds:
		var run_start := Time.get_ticks_msec()
		var result: Dictionary = sim.simulate_run(seed_value, _policy)
		var elapsed := float(Time.get_ticks_msec() - run_start) / 1000.0
		var errors: Array = result["errors"]
		var status := "ПОБЕДА" if bool(result["won"]) else "поражение"
		print("seed %d: %s; стадий=%d, ходов=%d, узлов=%d, подвигов=%d, %.1f c" % [
			seed_value, status, int(result["stages"]), int(result["moves"]),
			int(result["nodes_visited"]), (result["achievements"] as Array).size(), elapsed])
		print("  финал: %s; взятий=%d, ферзей взято=%d, превращений=%d, потерь (посл. встреча)=%d" % [
			str(result["last_end_reason"]), int(result["captures"]), int(result["queen_captured"]),
			int(result["promotions"]), int(result["last_encounter_white_losses"])])
		for achievement in result["achievements"]:
			print("  подвиг: %s" % str(achievement))
		for message in errors:
			print("  ОШИБКА: %s" % str(message))
		if not errors.is_empty():
			runs_with_errors += 1
		if bool(result["won"]):
			won += 1
		else:
			lost += 1
	var total_elapsed := float(Time.get_ticks_msec() - total_ms) / 1000.0
	print("=== Итог: %d прогонов, побед %d, поражений %d, с ошибками %d; %.1f c (средн. %.1f c/прогон) ===" % [
		_seeds.size(), won, lost, runs_with_errors, total_elapsed,
		total_elapsed / maxi(_seeds.size(), 1)])
	_cleanup()
	quit(0 if runs_with_errors == 0 else 1)


# ============================================================================
# Аргументы
# ============================================================================

func _parse_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seeds="):
			_seeds = _parse_seeds(arg.substr("--seeds=".length()))
			if _seeds.is_empty():
				print("ERROR: некорректный --seeds='%s'" % arg.substr("--seeds=".length()))
		elif arg.begins_with("--policy="):
			_policy = arg.substr("--policy=".length())
			if _policy != "random" and _policy != "greedy" and _policy != "strong":
				print("ERROR: --policy должен быть random|greedy|strong (получено '%s')" % _policy)
		elif arg.begins_with("--profile="):
			_profile_mode = arg.substr("--profile=".length())
			if _profile_mode != "new" and _profile_mode != "full":
				print("ERROR: --profile должен быть new|full (получено '%s')" % _profile_mode)
		elif arg == "--sandbox":
			_sandbox = true
		elif arg == "--no-sandbox":
			_sandbox = false
		elif arg.begins_with("--tag="):
			_tag = arg.substr("--tag=".length())
		else:
			push_warning("Неизвестный аргумент проигнорирован: %s" % arg)


func _parse_seeds(text: String) -> Array[int]:
	var result: Array[int] = []
	if text.find("..") != -1:
		var parts := text.split("..")
		if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
			return result
		var a := parts[0].to_int()
		var b := parts[1].to_int()
		for seed_value in range(mini(a, b), maxi(a, b) + 1):
			result.append(seed_value)
	elif text.is_valid_int() and text.to_int() > 0:
		for seed_value in range(1, text.to_int() + 1):
			result.append(seed_value)
	return result


# ============================================================================
# Сервисы
# ============================================================================

## Путь песочницы с --tag-суффиксом: test_sim_<tag><infix>.json (без тега —
## исторический test_sim<infix>.json). Уборка (_cleanup) удаляет test_sim_* —
## оба варианта покрыты.
func _sandbox_path(base: String, infix: String) -> String:
	if _tag.is_empty():
		return base
	return "user://test_sim_%s%s.json" % [_tag, infix]


func _load_content() -> Dictionary:
	var script := load("res://autoload/ContentDB.gd")
	if script == null:
		return {}
	var content_db: Variant = script.new()
	_created.append(content_db)
	# Экземпляр вне дерева: _ready не вызывается — load_all вручную.
	if not bool(content_db.load_all()):
		print("ERROR: загрузка контента прервалась:")
		for message in content_db.load_errors:
			print("  %s" % message)
		return {}
	return content_db.get_content()


func _setup_profile(content: Dictionary) -> Variant:
	var script := load("res://autoload/ProfileService.gd")
	var profile_service: Variant = script.new()
	_created.append(profile_service)
	profile_service.set_profile_path_for_tests(_sandbox_path(SIM_PROFILE_PATH, "_profile") if _sandbox else REAL_PROFILE_PATH)
	profile_service.set_content_for_tests(content)
	profile_service.bootstrap()
	if _profile_mode == "full":
		# Все подвиги открыты -> полный пул способностей в черновиках.
		var profile: Profile = profile_service.get_profile()
		for entry in content.get("achievements", []):
			if entry is Dictionary:
				profile.complete_achievement(StringName(str((entry as Dictionary).get("id", ""))))
	return profile_service


func _setup_save() -> Variant:
	var script := load("res://autoload/SaveService.gd")
	var save_service: Variant = script.new()
	_created.append(save_service)
	save_service.set_run_path_for_tests(_sandbox_path(SIM_RUN_PATH, "_run") if _sandbox else REAL_RUN_PATH)
	return save_service


# ============================================================================
# Уборка
# ============================================================================

## Песочница: удалить user://test_sim_* (включая .tmp и corrupt-копии).
func _cleanup() -> void:
	if not _sandbox:
		_finish_created()
		return
	var dir := DirAccess.open("user://")
	if dir == null:
		_finish_created()
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not dir.current_is_dir() and entry.begins_with("test_sim_"):
			dir.remove(entry)
		entry = dir.get_next()
	dir.list_dir_end()
	_finish_created()


func _finish_created() -> void:
	for instance in _created:
		if is_instance_valid(instance):
			instance.free()
	_created.clear()