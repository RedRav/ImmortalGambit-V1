# core/run/run_simulator.gd
# Симулятор забега без UI (SPECIFICATION.md, 15.6–15.7; задача M5): полный
# цикл RunState -> карта -> встречи -> бои (белые — policy, чёрные — Search)
# -> сохранения -> итоги. ЧИСТЫЙ КЛАСС: зависимости внедряются (content,
# profile duck-typed, save duck-typed, overrides AI) — НЕ импортирует
# autoload-ы/сцены; общий цикл для tools/simulate_run.gd и тестов.
#
# Политики (15.6):
# - random: белые ходы/узлы/черновики — sim_rng = hash(run_seed, "sim");
# - greedy: белые — 1-ply с полной оценкой Evaluator (см. _choose_white_move);
#   узлы — сначала elite, затем меньший index; черновики — первая карта;
# - strong (M8, наблюдение 15.6 — кандидат из отчёта M5): белые — Search с
#   профилем veteran (детерминирован: margin/noise 0); узлы/черновики — как
#   greedy. Сильная сторона для оценки «забег проходим» (random/greedy —
#   дымовые тесты: 0 побед не приговор балансу — balance_report M5).
# Сохранения (10.5): вход в узел + начало каждой стадии + после встречи +
# итог. Детерминизм: одинаковый (seed, policy) -> одинаковый результат.
class_name RunSimulator
extends RefCounted

const C := preload("res://core/rules/constants.gd")

## Домен RNG-потока симулятора.
const SIM_TAG := "sim"
## «Мат» для 1-ply greedy белых (статусные ходы вне оценки Evaluator).
const MATE_SCORE := 100000

var _content: Dictionary = {}
var _profile: Variant = null
var _save_service: Variant = null
## Переопределения параметров AI (быстрый режим тестов): node_budget,
## quiescence, max_depth, time_limit_ms (0 — таймер выкл).
var _ai_params_override: Dictionary = {}


func _init(content: Dictionary, profile: Variant = null, save_service: Variant = null, ai_params_override: Dictionary = {}) -> void:
	_content = content
	_profile = profile
	_save_service = save_service
	_ai_params_override = ai_params_override.duplicate(true)


## Прогнать один забег. policy: "random"|"greedy"; opts: {ai_params: Dictionary,
## max_moves: int}. Результат: {won, stages, moves, nodes_visited,
## achievements: [String], errors: [String], finish_result}.
func simulate_run(run_seed: int, policy: String, opts: Dictionary = {}) -> Dictionary:
	var result := {
		"won": false,
		"stages": 0,
		"moves": 0,
		"nodes_visited": 0,
		"achievements": [] as Array,
		"errors": [] as Array,
		"finish_result": "",
		"last_end_reason": "",
	}
	var max_moves := int(opts.get("max_moves", 5000))
	var run_state := RunState.new_run(run_seed)
	var sim_rng := RandomNumberGenerator.new()
	sim_rng.seed = hash("%d|%s" % [run_seed, SIM_TAG])
	var runner := EncounterRunner.new(_profile)
	var draft_policy := _make_draft_policy(policy, sim_rng)
	_update_stats({"runs_started": 1})
	var guard := 0
	while not run_state.is_finished() and guard < 64:
		guard += 1
		if int(result["moves"]) > max_moves:
			_err(result, "лимит ходов %d — забег не завершился" % max_moves)
			break
		if run_state.current_node_id == "":
			var node_id := _choose_node(run_state, policy, sim_rng)
			if node_id == "":
				_err(result, "нет доступных узлов (забег застрял)")
				break
			run_state.enter_node(node_id)
			result["nodes_visited"] = int(result["nodes_visited"]) + 1
			_save(run_state)
		var encounter_id := str(run_state.encounter_assignments.get(run_state.current_node_id, ""))
		if encounter_id == "":
			_err(result, "узел %s без встречи" % run_state.current_node_id)
			break
		var stage_index := 0
		var stage := runner.prepare_stage(run_state, encounter_id, stage_index, _content)
		_save(run_state)
		var node_done := false
		while not node_done and not run_state.is_finished():
			while stage.status == C.STATUS_ONGOING:
				var move := _choose_white_move(stage, policy, sim_rng,
					run_state.seed_value, encounter_id)
				if move == null:
					_err(result, "у белых нет ходов при status=%d" % stage.status)
					node_done = true
					break
				var applied := Rules.apply_move(stage, move, {"process_progression": true})
				stage = applied["state"]
				result["moves"] = int(result["moves"]) + 1
				runner.after_move(run_state, stage, applied["events"])
				var resolved := runner.resolve_pending_drafts(run_state, stage, _content, draft_policy)
				if stage.status != C.STATUS_ONGOING:
					break
				if not resolved.is_empty():
					# Черновик мог выдать способность ПОСЛЕ apply_move: карта атак
					# изменилась, но status устаревает — перепроверка исхода (без
					# пересчёта повторений; иначе чёрные без ходов при status=0).
					Rules.refresh_outcome(stage)
					if stage.status != C.STATUS_ONGOING:
						break
				var black := _choose_black_move(run_state, stage, encounter_id)
				if black == null:
					_err(result, "чёрные без ходов при status=%d" % stage.status)
					node_done = true
					break
				var applied_black := Rules.apply_move(stage, black, {"process_progression": true})
				stage = applied_black["state"]
				result["moves"] = int(result["moves"]) + 1
				runner.after_move(run_state, stage, applied_black["events"])
			if node_done or run_state.is_finished():
				continue
			result["stages"] = int(result["stages"]) + 1
			var finish := runner.finish_stage(run_state, stage, _content, draft_policy)
			result["last_end_reason"] = str(stage.end_reason)
			_collect_unlocks(result, finish.get("unlocks", []))
			match str(finish["outcome"]):
				"stage_advance":
					stage = runner.prepare_stage(
						run_state, encounter_id, int(finish["next_stage_index"]), _content, run_state.encounter_stats)
					_save(run_state)
				"encounter_won":
					node_done = true
					run_state.clear_battle_snapshot()
					_save(run_state)
				"run_lost":
					node_done = true
					_collect_unlocks(result, _drain_profile())
					_save(run_state)
				_:
					_err(result, "неизвестный исход стадии '%s'" % str(finish["outcome"]))
					node_done = true
	if run_state.is_finished():
		result["won"] = run_state.finish_result == RunState.RESULT_WON
		result["finish_result"] = run_state.finish_result
		_update_stats({"runs_finished": 1})
		if bool(result["won"]):
			_update_stats({"runs_won": 1, "bosses_defeated": 1})
	else:
		result["finish_result"] = run_state.finish_result
		_err(result, "забег не завершён (finished=false)")
	# Диагностика (для balance_report): статистика последнего забега.
	result["captures"] = run_state.run_stats.total_captures
	result["queen_captured"] = run_state.run_stats.queen_captured_count
	result["promotions"] = run_state.run_stats.promotions_total
	result["last_encounter_white_losses"] = run_state.encounter_stats.white_losses
	_save(run_state)
	return result


# ============================================================================
# Полити
# ============================================================================

## Callable выбора черновика для EncounterRunner (5.3).
func _make_draft_policy(policy: String, rng: RandomNumberGenerator) -> Callable:
	if policy == "greedy" or policy == "strong":
		return func(_hero: StringName, cards: Array) -> StringName:
			if cards.is_empty():
				return StringName("")
			return StringName(str(cards[0]))
	return func(_hero: StringName, cards: Array) -> StringName:
		if cards.is_empty():
			return StringName("")
		return StringName(str(cards[rng.randi_range(0, cards.size() - 1)]))


## Выбор узла (10.4): random — sim_rng; greedy — elite прежде всего, далее
## меньший index (available отсортированы по floor/index).
func _choose_node(run_state: RunState, policy: String, rng: RandomNumberGenerator) -> String:
	var available := run_state.get_available_nodes()
	if available.is_empty():
		return ""
	if policy == "greedy" or policy == "strong":
		var best: String = available[0]
		var best_score := -1
		for id in available:
			var node := run_state.get_node(id)
			var score := 1 if str(node.get("tier", "")) == "elite" else 0
			if score > best_score:
				best_score = score
				best = id
		return best
	return available[rng.randi_range(0, available.size() - 1)]


## Ход белых: greedy — 1-ply с ПОЛНОЙ оценкой Evaluator (материал+PST+mobility+
## king_safety+ability_value; от зеркаленного eval чёрных): ходы с матом
## белым — максимум, ходы, теряющие партию (повтор/лимит) — минимум; ничьи —
## первый легальный в порядке генерации (детерминированно). Capture-greed из
## первого наброска заменён: «первый легальный» без взятий гонял коня b1 по
## кругу (забеги застревали на первом узле). random — sim_rng по легальным.
func _choose_white_move(stage: GameState, policy: String, rng: RandomNumberGenerator,
		run_seed: int = 0, encounter_id: String = "") -> Move:
	var legal := Rules.get_legal_moves(stage)
	if legal.is_empty():
		return null
	if policy == "strong":
		return _strong_move(stage, run_seed, encounter_id)
	if policy == "greedy":
		var best: Move = legal[0]
		var best_score := -1000000  # ниже -MATE_SCORE: первый кандидат всегда побеждает.
		for move in legal:
			var applied := Rules.apply_move(stage, move, {"process_progression": false})
			var next_state: GameState = applied["state"]
			var score := 0
			if int(next_state.status) == C.STATUS_WHITE_WON:
				score = int(MATE_SCORE)
			elif int(next_state.status) == C.STATUS_BLACK_WON:
				score = -int(MATE_SCORE)
			else:
				score = -Evaluator.evaluate(next_state)
			if score > best_score:
				best_score = score
				best = move
		return best
	return legal[rng.randi_range(0, legal.size() - 1)]


## Ход белых strong-политики (M8): Search с профилем veteran (итеративные
## уровни 1..3, quiescence 6, бюджет 40k, margin/noise 0 — детерминирован;
## глубина 3 — баланс-подстройка M8, balance_report), лимит: override
## (0 — выкл), иначе дефолт 1500 мс. rng_seed = hash(run_seed|ai_white) — тот
## же домен, что у tools/balance_boss.gd. Null — нет легальных ходов.
func _strong_move(stage: GameState, run_seed: int, encounter_id: String) -> Move:
	var params := AIProfiles.params_for(&"veteran")
	params.merge(_ai_params_override, true)
	var time_limit := AIProfiles.DEFAULT_TIME_LIMIT_MS
	if _ai_params_override.has("time_limit_ms"):
		time_limit = int(_ai_params_override["time_limit_ms"])
	var search := Search.find_best_move(stage, params,
		hash("%d|%s" % [run_seed, "ai_white"]),
		{"encounter_id": encounter_id, "time_limit_ms": time_limit})
	var move: Move = search.get("move")
	if move == null:
		var legal := Rules.get_legal_moves(stage)
		if legal.is_empty():
			return null
		push_warning("RunSimulator: strong-поиск без хода — fallback на первый легальный")
		return legal[0]
	return move


## Ход чёрных (Search; 8.x): params_for(ai_profile) + overrides; ai_seed =
## hash(run_seed, "ai"); limits {time_limit_ms (phase ai_time_limit_ms иначе
## дефолт; override 0 — выкл), encounter_id}. Null — нет легальных ходов.
func _choose_black_move(run_state: RunState, stage: GameState, encounter_id: String) -> Move:
	var encounter := _find_encounter(encounter_id)
	if encounter.is_empty():
		push_error("RunSimulator: встреча '%s' не найдена" % encounter_id)
		return null
	var phases: Array = encounter.get("phases", [])
	var stage_index := clampi(stage.stage_index, 0, maxi(phases.size() - 1, 0))
	var phase: Dictionary = phases[stage_index]
	var params := AIProfiles.params_for(StringName(str(encounter.get("ai_profile", "regular"))))
	params.merge(_ai_params_override, true)
	var limits := {"encounter_id": encounter_id}
	var time_limit := -1
	if _ai_params_override.has("time_limit_ms"):
		time_limit = int(_ai_params_override["time_limit_ms"])  # 0 — таймер выкл.
	else:
		time_limit = int(phase.get("ai_time_limit_ms", 0))
		if time_limit <= 0:
			time_limit = AIProfiles.DEFAULT_TIME_LIMIT_MS
	limits["time_limit_ms"] = time_limit
	var search := Search.find_best_move(stage, params, EncounterRunner.ai_seed_for(run_state.seed_value), limits)
	var move: Move = search.get("move")
	if move == null:
		var legal := Rules.get_legal_moves(stage)
		if legal.is_empty():
			return null
		push_warning("RunSimulator: Search без хода — fallback на первый легальный")
		return legal[0]
	return move


# ============================================================================
# Вспомогательное
# ============================================================================

func _save(run_state: RunState) -> void:
	if _save_service != null and _save_service.has_method("save_run"):
		var ok: bool = _save_service.save_run(run_state)
		if not ok:
			push_warning("RunSimulator: save_run вернул false")


func _update_stats(delta: Dictionary) -> void:
	if _profile != null and _profile.has_method("update_stats"):
		_profile.update_stats(delta)


func _drain_profile() -> Array:
	if _profile != null and _profile.has_method("drain_unlock_notifications"):
		return _profile.drain_unlock_notifications()
	return []


func _collect_unlocks(result: Dictionary, unlocks: Array) -> void:
	var achievements: Array = result["achievements"]
	for unlock in unlocks:
		if not (unlock is Dictionary):
			continue
		for achievement_id in (unlock as Dictionary).get("achievements", []):
			var id := str(achievement_id)
			if not achievements.has(id):
				achievements.append(id)


func _find_encounter(encounter_id: String) -> Dictionary:
	var encounters: Variant = _content.get("encounters", [])
	if encounters is Array:
		for entry in encounters:
			if entry is Dictionary and str((entry as Dictionary).get("id", "")) == encounter_id:
				return entry
	return {}


func _err(result: Dictionary, message: String) -> void:
	(result["errors"] as Array).append(message)
	push_error("RunSimulator: " + message)