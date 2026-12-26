# tools/balance_boss.gd
# CLI-инструмент балансового прогона БОССА (SPECIFICATION.md 15.6/9.2; M8):
# N партий белые=<профиль> против чёрных=<boss-встреча> (обе фазы через
# EncounterRunner.prepare_stage/finish_stage; победа = encounter_won, т.е.
# победа над обеими фазами). Белые — фикстура tests/fixtures/midrun_white.json
# (3-й уровень + по 2 СТАРТОВЕ способности на героя; набор фиксирован,
# черновики игрока ПРОПУСКАЮТСЯ — pick-policy пустого выбора). Ходы БЕЛЕЙ —
# Search с параметрами профиля white; ходы ЧЁРНЫХ — Search с ai_profile
# встречи (boss). Временной лимит фазы (ai_time_limit_ms, иначе 1500 мс) —
# обеим сторонам (симметрично; реальный лимит боя).
#
# Аргументы (после --):
#   --seeds=N            — партий на конфигурацию (семена 1..N); по умолчанию 20;
#   --configs=v,e        — профили белых через запятую; по умолчанию veteran,elite;
#   --encounter=ID       — встреча; по умолчанию act1_iron_king;
#   --margin=N           — margin_cp белых (0 — эталонный профиль как есть).
#
# ВАЖНО (методика 15.6): у veteran/elite/boss margin_cp=0 И noise_max=0 —
# RNG поиска не используется (шум и margin-выбор выключены) => поиск ПОЛНОСТЬЮ
# детерминирован и сид НЕ влияет на ход. «20 партий» с разными сидами — это
# 20 копий одной детерминированной партии. Для осмысленного winrate белым
# задаётся допуск --margin=N (выбор равномерный из ходов в пределах N от
# лучшего — 7.2): партии расходятся по сидам, winrate статистически осмыслен.
# ЧЁРНЫЕ всегда эталонные (margin профиля = 0). Профили 7.2 НЕ меняются:
# margin влияет только на белые-side симуляции (в игре белые — человек).
#
# Выходной код: 0 — все партии завершились без ошибок (winrate — в отчёте);
# 1 — иначе (ошибка прогона/загрузка/фикстура). ЦЕЛЬ winrate белых 35–65% —
# отдельная вердикт-строка (не код возврата: подгонка данных итеративна).
#
# Детерминизм: семена фиксированы (1..N на каждую конфигурацию — сравнимость);
# сиды AI: белые hash(seed|ai_white), чёрные EncounterRunner.ai_seed_for.
# ВНИМАНИЕ: аварийные таймеры (Time.get_ticks_msec) — машинно-зависимы:
# на другой машине результаты могут отличаться (зафиксировано в balance_report).
extends SceneTree

const C := preload("res://core/rules/constants.gd")
const FIXTURE_PATH := "res://tests/fixtures/midrun_white.json"
const DEFAULT_ENCOUNTER := "act1_iron_king"
## Путь профиля песочницы — с PID: параллельные прогоны (veteran/elite —
## отдельные процессы) не конфликтуют за один файл (M5: симуляторы делили
## test_sim_* и «просачивались» друг в друга).
var _profile_path := "user://test_balance_profile_%d.json" % OS.get_process_id()
const WINRATE_MIN := 35
const WINRATE_MAX := 65
## Страховка плейов на стадию (лимит данных — 100 полуходов; 400 — с запасом
## на стадии-ошибки: guard срабатывает = ошибка harness'а, не данных).
const MAX_STAGE_PLIES := 400
## Герои фикстуры/состояния (порядок детерминирован).
const HERO_KEYS := ["king", "queen", "rook", "bishop", "knight", "pawn"]

var _games := 20
var _configs: Array[String] = []
## margin_cp белых для партией (0 — эталон; см. шапку — детерминизм без него).
var _white_margin := 0
var _encounter_id := DEFAULT_ENCOUNTER
## Node/RefCounted-экземпляры, созданные скриптом (освободить перед выходом).
var _created: Array = []


func _initialize() -> void:
	_parse_args()
	var content := _load_content()
	if content.is_empty():
		print("ERROR: не удалось загрузить контент")
		quit(1)
		return
	var fixture := _load_fixture(content)
	if fixture.is_empty():
		print("ERROR: фикстура %s не загружена/невалидна" % FIXTURE_PATH)
		quit(1)
		return
	var profile_service: Variant = _setup_profile(content)
	if profile_service == null:
		print("ERROR: не удалось создать ProfileService")
		quit(1)
		return
	print("=== Балансовый прогон босса: встреча '%s', партий на конфигурацию %d (семена 1..%d), margin белых %d, фикстура %s ===" % [
		_encounter_id, _games, _games, _white_margin, FIXTURE_PATH])
	var any_errors := false
	for white_profile in _configs:
		print("--- Конфигурация: белые=%s (Search), чёрные=boss (Search) ---" % white_profile)
		var won := 0
		var lost := 0
		var errors := 0
		var total_ms := Time.get_ticks_msec()
		var total_moves := 0
		var end_reasons := {}
		var all_white_times: Array = []
		var all_black_times: Array = []
		var all_white_nodes: Array = []
		var all_black_nodes: Array = []
		for seed_value in range(1, _games + 1):
			var run_start := Time.get_ticks_msec()
			var game := _play_boss_game(seed_value, StringName(white_profile), content, fixture, profile_service)
			var elapsed := float(Time.get_ticks_msec() - run_start) / 1000.0
			var game_errors: Array = game["errors"]
			var verdict := "ПОБЕДА" if bool(game["won"]) else "поражение"
			print("seed %d: %s; фаз выиграно=%d, плейов=%d, конец=%s, %.1f c" % [
				seed_value, verdict, int(game["phases_won"]), int(game["moves"]),
				str(game["end_reason"]), elapsed])
			for message in game_errors:
				print("  ОШИБКА: %s" % str(message))
			if not game_errors.is_empty():
				errors += 1
				any_errors = true
			if bool(game["won"]):
				won += 1
			else:
				lost += 1
			total_moves += int(game["moves"])
			all_white_times.append_array(game["white_times_ms"] as Array)
			all_black_times.append_array(game["black_times_ms"] as Array)
			all_white_nodes.append_array(game["white_nodes"] as Array)
			all_black_nodes.append_array(game["black_nodes"] as Array)
			var reason := str(game["end_reason"])
			end_reasons[reason] = int(end_reasons.get(reason, 0)) + 1
		var total_elapsed := float(Time.get_ticks_msec() - total_ms) / 1000.0
		var winrate := int(round(100.0 * float(won) / float(maxi(_games, 1))))
		var reasons_text := ""
		for reason in end_reasons.keys():
			reasons_text += "%s×%d " % [reason, int(end_reasons[reason])]
		print("=== Итог [%s]: побед %d/%d (winrate %d%%, цель %d–%d%% — %s), поражений %d, с ошибками %d; плейов всего %d; %.1f c; исходы: %s===" % [
			white_profile, won, _games, winrate, WINRATE_MIN, WINRATE_MAX,
			"OK" if winrate >= WINRATE_MIN and winrate <= WINRATE_MAX else "ВНЕ ДИАПАЗОНА",
			lost, errors, total_moves, total_elapsed, reasons_text.trim_suffix(" ")])
		# Тайминги ходов AI (15.7: типично <500 мс, предел 1500): Search
		# вызывается СИНХРОННО (без WorkerThreadPool) — чистое время поиска.
		print("=== Тайминги AI [%s]: белые (%s): %s" % [white_profile, white_profile, _timing_report(all_white_times)])
		print("=== Тайминги AI [%s]: чёрные (boss): %s" % [white_profile, _timing_report(all_black_times)])
		# Узлы (M8): связывающий ограничитель — таймер или node_budget профиля.
		print("=== Узлы AI [%s]: белые (%s): %s" % [white_profile, white_profile, _nodes_report(all_white_nodes, StringName(white_profile))])
		print("=== Узлы AI [%s]: чёрные (boss): %s" % [white_profile, _nodes_report(all_black_nodes, &"boss")])
	_cleanup()
	quit(1 if any_errors else 0)


# ============================================================================
# Партия босса (обе фазы через EncounterRunner)
# ============================================================================

## Одна партия: белые (Search, профиль white_profile) против чёрных (Search,
## ai_profile встречи). Герои белых — фикстура; черновики пропускаются.
## Результат: {won, errors, phases_won, moves, end_reason}.
func _play_boss_game(run_seed: int, white_profile: StringName, content: Dictionary,
		fixture: Dictionary, profile_service: Variant) -> Dictionary:
	var result := {
		"won": false,
		"errors": [] as Array,
		"phases_won": 0,
		"moves": 0,
		"end_reason": "",
		"white_times_ms": [] as Array,
		"black_times_ms": [] as Array,
		"white_nodes": [] as Array,
		"black_nodes": [] as Array,
	}
	var run_state := RunState.new_run(run_seed)
	run_state.enter_node("f0_0")
	# Герои белых: фикстура (уровень + 2 стартовые способности). prepare_stage
	# копирует их в GameState; черновики пропускаются — набор фиксирован (15.6).
	var fixture_heroes: Dictionary = fixture["heroes"]
	for hero_key in HERO_KEYS:
		var abilities: Array = (fixture_heroes[hero_key] as Array).duplicate()
		run_state.heroes[hero_key] = {
			"xp": int(fixture["xp"]),
			"level": int(fixture["level"]),
			"abilities": abilities,
		}
	profile_service.reset_profile()
	var runner := EncounterRunner.new(profile_service)
	var stage := runner.prepare_stage(run_state, _encounter_id, 0, content)
	var stage_index := 0
	var finished := false
	while not finished:
		var plies := 0
		while stage.status == C.STATUS_ONGOING and plies < MAX_STAGE_PLIES:
			plies += 1
			var limit_ms := _phase_time_limit(content, stage_index)
			var t_white := Time.get_ticks_usec()
			var white_search := _side_move(stage, white_profile,
				hash("%d|ai_white" % run_state.seed_value), limit_ms, _white_margin)
			(result["white_times_ms"] as Array).append((Time.get_ticks_usec() - t_white) / 1000.0)
			(result["white_nodes"] as Array).append(int(white_search.get("nodes", 0)))
			var white_move: Move = white_search.get("move")
			if white_move == null:
				_err(result, "у белых нет ходов при status=%d" % stage.status)
				finished = true
				break
			var applied := Rules.apply_move(stage, white_move, {"process_progression": true})
			stage = applied["state"]
			result["moves"] = int(result["moves"]) + 1
			runner.after_move(run_state, stage, applied["events"])
			runner.resolve_pending_drafts(run_state, stage, content, Callable(self, "_skip_draft"))
			if stage.status != C.STATUS_ONGOING:
				break
			var t_black := Time.get_ticks_usec()
			var black_search := _side_move(stage, StringName(str(_black_profile(content))),
				EncounterRunner.ai_seed_for(run_state.seed_value), limit_ms, -1)
			(result["black_times_ms"] as Array).append((Time.get_ticks_usec() - t_black) / 1000.0)
			(result["black_nodes"] as Array).append(int(black_search.get("nodes", 0)))
			var black_move: Move = black_search.get("move")
			if black_move == null:
				_err(result, "у чёрных нет ходов при status=%d" % stage.status)
				finished = true
				break
			applied = Rules.apply_move(stage, black_move, {"process_progression": true})
			stage = applied["state"]
			result["moves"] = int(result["moves"]) + 1
			runner.after_move(run_state, stage, applied["events"])
		if finished:
			continue
		if stage.status == C.STATUS_ONGOING:
			_err(result, "стадия %d не завершилась за %d плейов (guard)" % [stage_index, MAX_STAGE_PLIES])
			finished = true
			continue
		var finish := runner.finish_stage(run_state, stage, content, Callable(self, "_skip_draft"))
		result["end_reason"] = str(stage.end_reason)
		match str(finish["outcome"]):
			"stage_advance":
				result["phases_won"] = int(result["phases_won"]) + 1
				stage_index = int(finish["next_stage_index"])
				stage = runner.prepare_stage(
					run_state, _encounter_id, stage_index, content, run_state.encounter_stats)
			"encounter_won":
				result["won"] = true
				finished = true
			"run_lost":
				finished = true
			_:
				_err(result, "неизвестный исход стадии '%s'" % str(finish["outcome"]))
				finished = true
	return result


## Ход стороны через Search (параметры профиля; encounter_id + лимит фазы).
## margin_cp >= 0 — переопределение margin профиля (-1 — как в профиле).
## Возвращает результат Search (move/nodes/...); пустой словарь — нет легальных
## ходов (конец стадии). M8: узлы нужны для замера связывающего ограничителя
## (таймер vs node_budget) — balance_report M8.
func _side_move(stage: GameState, profile_name: StringName, seed_value: int,
		limit_ms: int, margin_cp: int) -> Dictionary:
	var params := AIProfiles.params_for(profile_name)
	if margin_cp >= 0:
		params["margin_cp"] = margin_cp
	var search := Search.find_best_move(stage, params, seed_value,
		{"encounter_id": _encounter_id, "time_limit_ms": limit_ms})
	if search.get("move") == null:
		var legal := Rules.get_legal_moves(stage)
		if legal.is_empty():
			return {}
		push_warning("balance_boss: Search без хода — fallback на первый легальный")
		search["move"] = legal[0]
	return search


## Временной лимит фазы (ai_time_limit_ms фазы, иначе дефолт 1500 — 8.3 п.5).
func _phase_time_limit(content: Dictionary, stage_index: int) -> int:
	var encounter := _find_encounter(content, _encounter_id)
	var phases: Array = encounter.get("phases", [])
	if stage_index < phases.size():
		var phase: Dictionary = phases[stage_index]
		var limit := int(phase.get("ai_time_limit_ms", 0))
		if limit > 0:
			return limit
	return AIProfiles.DEFAULT_TIME_LIMIT_MS


func _black_profile(content: Dictionary) -> String:
	var encounter := _find_encounter(content, _encounter_id)
	return str(encounter.get("ai_profile", "regular"))


## Pick-policy черновиков: пустой выбор = ПРОПУСК всех черновиков
## (resolve_pick: ability "" -> skipped; 5.3). «Без черновиков игрока» (15.6).
func _skip_draft(_hero: StringName, _cards: Array) -> StringName:
	return StringName("")


# ============================================================================
# Аргументы
# ============================================================================

func _parse_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seeds="):
			var text := arg.substr("--seeds=".length())
			if text.is_valid_int() and text.to_int() > 0:
				_games = text.to_int()
			else:
				print("ERROR: некорректный --seeds='%s'" % text)
		elif arg.begins_with("--configs="):
			var text := arg.substr("--configs=".length())
			for part in text.split(","):
				var name := part.strip_edges()
				if not name.is_empty():
					_configs.append(name)
			# Дефолт убран: явный список.
			if _configs.size() == 0:
				_configs = ["veteran", "elite"]
		elif arg.begins_with("--encounter="):
			_encounter_id = arg.substr("--encounter=".length())
		elif arg.begins_with("--margin="):
			var text := arg.substr("--margin=".length())
			if text.is_valid_int() and text.to_int() >= 0:
				_white_margin = text.to_int()
			else:
				print("ERROR: некорректный --margin='%s'" % text)
		else:
			push_warning("Неизвестный аргумент проигнорирован: %s" % arg)
	# Без --configs — обе эталонные конфигурации 15.6.
	if _configs.is_empty():
		_configs = ["veteran", "elite"]


# ============================================================================
# Фикстура
# ============================================================================

## Загрузить и проверить фикстуру mid-run белых против контента: 6 героев ×
## ровно 2 способности; каждая существует в abilities.json, принадлежит герою
## и СТАРТОВАЯ (unlocked_by_default). Уровень/xp — целые > 0.
func _load_fixture(content: Dictionary) -> Dictionary:
	var text := FileAccess.get_file_as_string(FIXTURE_PATH)
	if text.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return {}
	var fixture: Dictionary = parsed
	var level := int(fixture.get("level", 0))
	var xp := int(fixture.get("xp", 0))
	if level <= 0 or xp < 0:
		print("ERROR: фикстура: level/xp некорректны (level=%d, xp=%d)" % [level, xp])
		return {}
	var heroes: Variant = fixture.get("heroes", null)
	if not (heroes is Dictionary):
		print("ERROR: фикстура: heroes — не объект")
		return {}
	var by_id := _abilities_by_id(content)
	for hero_key in HERO_KEYS:
		var list: Variant = (heroes as Dictionary).get(hero_key, null)
		if not (list is Array) or (list as Array).size() != 2:
			print("ERROR: фикстура: герой '%s' — не 2 способности" % hero_key)
			return {}
		for ability_id in (list as Array):
			var id := StringName(str(ability_id))
			if not by_id.has(id):
				print("ERROR: фикстура: способность '%s' отсутствует в abilities.json" % str(id))
				return {}
			var record: Dictionary = by_id[id]
			if StringName(str(record.get("hero", ""))) != StringName(hero_key):
				print("ERROR: фикстура: '%s' не герой '%s'" % [str(id), hero_key])
				return {}
			if not bool(record.get("unlocked_by_default", false)):
				print("ERROR: фикстура: '%s' не стартовая (unlocked_by_default=false)" % str(id))
				return {}
	return fixture


static func _abilities_by_id(content: Dictionary) -> Dictionary:
	var result := {}
	var abilities: Variant = content.get("abilities", [])
	if abilities is Array:
		for entry in abilities:
			if entry is Dictionary:
				result[StringName(str((entry as Dictionary).get("id", "")))] = entry
	return result


# ============================================================================
# Сервисы
# ============================================================================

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
	profile_service.set_profile_path_for_tests(_profile_path)
	profile_service.set_content_for_tests(content)
	profile_service.bootstrap()
	return profile_service


func _find_encounter(content: Dictionary, encounter_id: String) -> Dictionary:
	var encounters: Variant = content.get("encounters", [])
	if encounters is Array:
		for entry in encounters:
			if entry is Dictionary and str((entry as Dictionary).get("id", "")) == encounter_id:
				return entry
	return {}


func _err(result: Dictionary, message: String) -> void:
	(result["errors"] as Array).append(message)
	push_error("balance_boss: " + message)


## Статистика времени хода AI (мс): медиана/p95/макс/средн./доля <500 мс.
static func _timing_report(times: Array) -> String:
	if times.is_empty():
		return "нет замеров"
	var sorted_times: Array = times.duplicate()
	sorted_times.sort()
	var count := sorted_times.size()
	var total := 0.0
	var under_500 := 0
	for value in sorted_times:
		total += float(value)
		if float(value) < 500.0:
			under_500 += 1
	var median := float(sorted_times[int(count * 0.5)])
	var p95 := float(sorted_times[mini(int(count * 0.95), count - 1)])
	return "ходов=%d; медиана=%.0f мс; p95=%.0f мс; макс=%.0f мс; средн.=%.0f мс; <500мс=%.0f%%" % [
		count, median, p95, float(sorted_times[count - 1]), total / float(count),
		100.0 * float(under_500) / float(count)]


## Статистика узлов хода AI (M8): медиана/p95/макс + доля ходов, где бюджет
## профиля являлся связывающим ограничителем (узлы >= 90% node_budget — иначе
## остановил таймер/завершение уровня). Проверяет гипотезу M8: в позициях боя
## таймер срабатывает раньше бюджета (~1000 узлов/1500 мс), в тихих/эндшпильных
## позициях бюджет (3000) связывает раньше таймера (~50 мкс/узел).
static func _nodes_report(nodes: Array, profile_name: StringName) -> String:
	if nodes.is_empty():
		return "нет замеров"
	var sorted_nodes: Array = nodes.duplicate()
	sorted_nodes.sort()
	var count := sorted_nodes.size()
	var budget := int((AIProfiles.params_for(profile_name) as Dictionary).get("node_budget", 0))
	var at_budget := 0
	for value in sorted_nodes:
		if budget > 0 and int(value) >= int(budget * 0.9):
			at_budget += 1
	var median := int(sorted_nodes[int(count * 0.5)])
	var p95 := int(sorted_nodes[mini(int(count * 0.95), count - 1)])
	return "медиана=%d; p95=%d; макс=%d; бюджет=%d; >=90%%бюджета=%.0f%%" % [
		median, p95, int(sorted_nodes[count - 1]), budget,
		100.0 * float(at_budget) / float(count)]


# ============================================================================
# Уборка
# ============================================================================

## Песочница: удалить user://test_balance_* (включая .tmp/corrupt-копии).
func _cleanup() -> void:
	var dir := DirAccess.open("user://")
	if dir != null:
		dir.list_dir_begin()
		var entry := dir.get_next()
		while entry != "":
			if not dir.current_is_dir() and entry.begins_with("test_balance_"):
				dir.remove(entry)
			entry = dir.get_next()
		dir.list_dir_end()
	for instance in _created:
		if is_instance_valid(instance):
			instance.free()
	_created.clear()