# core/run/encounter_runner.gd
# Драйвер боя внутри забега (SPECIFICATION.md, 4.3, 5.2–5.3, 9.1, 13.5, 13.8,
# 14.3): подготовка стадии из phase-данных встречи, учёт статистики/событий
# после ходов, завершение стадии (XP -> подвиги -> открытия -> черновики),
# разрешение очереди черновиков, восстановление стадии из battle_snapshot.
# ЧИСТЫЙ КЛАСС: НЕ импортирует autoload-ы/сцены. Профиль — duck-typed
# (get_unlocked_for_hero/evaluate_event/drain_unlock_notifications): в бою
# ProfileService, в тестах — заглушка или null (тогда черновики пропускаются).
#
# Порядок событий на победе в стадии (13.8): XP (award_victory) -> подвиги
# (evaluate_event "encounter_won"; для босса — ПОСЛЕДНЯЯ фаза, позиции финала)
# -> открытия (drain_unlock_notifications) -> черновики (resolve_pending_drafts;
# разблокированные подвигами способности уже в кандидатах) -> complete_node.
#
# battle_snapshot (14.3; пишется prepare_stage на входе в узел и в начале
# КАЖДОЙ стадии, включая фазу 2 босса):
#   {encounter_id: String, stage_index: int, heroes: {String -> {xp, level,
#    abilities: [String]}}, ai_seed: int, encounter_stats: {...}, run_stats:
#    {...}, draft_counter: int}
# draft_counter добавлен (отклонение): детерминизм сидов черновиков при
# восстановлении (5.3).
class_name EncounterRunner
extends RefCounted

const C := preload("res://core/rules/constants.gd")

## Домен RNG-потока AI (ai_seed = hash(run_seed, "ai"); лимиты Search additionally
## смешивают encounter_id/stage/ply — 8.x, M4).
const AI_TAG := "ai"

## Профиль (duck-typed; null — без профилля: черновики пропускаются).
var _profile: Variant = null
var _draft_service := DraftService.new()


func _init(profile: Variant = null) -> void:
	_profile = profile


## Сид AI забега (детерминирован; один на забег).
static func ai_seed_for(run_seed: int) -> int:
	return hash("%d|%s" % [run_seed, AI_TAG])


# ============================================================================
# Подготовка стадии
# ============================================================================

## Подготовить стадию: GameState из phase FEN + способности героев (из
## run_state.heroes) + enemy_upgrades (чёрные; группировка по цели — один
## вызов set_piece_abilities на фигуру, т.к. выдача ЗАМЕНЯЕТ список) +
#  параметры стадии + battle_snapshot. carry_stats != null — переносимая
## статистика встречи (фаза 2 босса / восстановление): white_losses и
## promoted_to_queen НАКАПЛИВАЮТСЯ, сброс не делается.
func prepare_stage(run_state: RunState, encounter_id: String, stage_index: int, content: Dictionary, carry_stats: EncounterStats = null) -> GameState:
	var encounter := _find_encounter(content, encounter_id)
	if encounter.is_empty():
		push_error("EncounterRunner.prepare_stage: встреча '%s' не найдена в контенте" % encounter_id)
		return GameState.from_standard()
	var phases: Array = encounter.get("phases", [])
	if stage_index < 0 or stage_index >= phases.size():
		push_error("EncounterRunner.prepare_stage: стадия %d вне fases %s" % [stage_index, str(phases.size())])
		stage_index = clampi(stage_index, 0, maxi(phases.size() - 1, 0))
	var phase: Dictionary = phases[stage_index]
	var state := GameState.from_fen(str(phase.get("fen", "")))
	# Герои: способности + xp/level из run_state (5.4, 9.1).
	for hero_key in run_state.heroes.keys():
		var hero := StringName(str(hero_key))
		var hero_data: Dictionary = run_state.heroes[hero_key]
		state.set_hero_abilities(hero, hero_data.get("abilities", []))
		state.heroes[hero]["xp"] = int(hero_data.get("xp", 0))
		state.heroes[hero]["level"] = int(hero_data.get("level", 1))
	# Вражеские способности (только чёрные фигуры — цель встречи).
	_apply_enemy_upgrades(state, phase.get("enemy_upgrades", []))
	# Параметры стадии (4.3: ply/лимит/повторы — на каждую стадию заново).
	state.stage_index = stage_index
	state.move_limit_plies = 100
	state.repetition_counts = {}
	# Статистика встречи.
	if carry_stats != null:
		run_state.encounter_stats = carry_stats
		run_state.encounter_stats.stage_index = stage_index
	else:
		run_state.encounter_stats = EncounterStats.new()
		run_state.encounter_stats.reset_for_encounter(StringName(encounter_id))
	# Снимок начала стадии (14.3).
	run_state.battle_snapshot = {
		"encounter_id": encounter_id,
		"stage_index": stage_index,
		"heroes": _heroes_json(run_state.heroes),
		"ai_seed": ai_seed_for(run_state.seed_value),
		"encounter_stats": run_state.encounter_stats.to_dict(),
		"run_stats": run_state.run_stats.to_dict(),
		"draft_counter": run_state.draft_counter,
	}
	return state


## Восстановить текущую стадию из battle_snapshot (14.3: «Продолжить» — с
## начала ТЕКУЩЕЙ фазы, не всей встречи): откат героев/run_stats/draft_counter
## к снимку + prepare_stage с переносом статистики встречи.
func restore_stage(run_state: RunState, content: Dictionary) -> GameState:
	var snap: Dictionary = run_state.battle_snapshot
	if snap.is_empty():
		push_error("EncounterRunner.restore_stage: battle_snapshot пуст — fallback на стадию 0")
		var node := run_state.get_current_node()
		return prepare_stage(run_state, str(node.get("encounter_id", "")), 0, content)
	run_state.heroes = _heroes_json(snap.get("heroes", {}))
	run_state.draft_counter = int(snap.get("draft_counter", 0))
	var rs: Variant = snap.get("run_stats", {})
	if rs is Dictionary:
		run_state.run_stats.from_dict(rs)
	var carried := EncounterStats.new()
	var es: Variant = snap.get("encounter_stats", {})
	if es is Dictionary:
		carried.from_dict(es)
	return prepare_stage(run_state, str(snap.get("encounter_id", "")), int(snap.get("stage_index", 0)), content, carried)


# ============================================================================
# Ход и события
# ============================================================================

## Обработать события apply_move после хода (13.8): взятия (статистика +
## подвиг "white_capture"), превращения. stage — состояние ПОСЛЕ хода.
func after_move(run_state: RunState, stage: GameState, events: Array) -> void:
	for event in events:
		if not (event is Dictionary):
			continue
		match StringName(str((event as Dictionary).get("type", ""))):
			GameEvents.PIECE_CAPTURED:
				_on_piece_captured(run_state, stage, event as Dictionary)
			GameEvents.PROMOTED:
				_on_promoted(run_state, stage, event as Dictionary)


## Взятие: белый берёт чёрного — RunStats + evaluate_event("white_capture");
## чёрный берёт белого — EncounterStats.on_white_loss + queen_captured_count
## (13.8: ЛЮБОЙ взятый белый ферзь, включая «Феникс»).
func _on_piece_captured(run_state: RunState, stage: GameState, event: Dictionary) -> void:
	var captured_type := StringName(str(event.get("captured_type", "")))
	var captured_color := int(event.get("captured_color", -1))
	var capturing_uid := int(event.get("capturing_uid", -1))
	var square := int(event.get("square", -1))
	if captured_color == C.BLACK:
		var capturing: PieceState = stage.pieces.get(capturing_uid)
		var hero: StringName = capturing.type if capturing != null else StringName("")
		run_state.run_stats.on_white_capture(hero, captured_type)
		if _profile != null:
			_profile.evaluate_event(&"white_capture", {
				"capturing_hero": str(hero),
				"captured_type": str(captured_type),
				"target_square": square,
			})
	else:
		run_state.encounter_stats.on_white_loss()
		if captured_type == C.TYPE_QUEEN:
			run_state.run_stats.queen_captured_count += 1


## Превращение: белое — RunStats.on_promotion + (в ферзя) EncounterStats;
## чёрное — статистика забега не меняется (решение M5).
func _on_promoted(run_state: RunState, stage: GameState, event: Dictionary) -> void:
	var new_type := StringName(str(event.get("new_type", "")))
	var piece: PieceState = stage.pieces.get(int(event.get("piece_uid", -1)))
	if piece == null or piece.color != C.WHITE:
		return
	run_state.run_stats.on_promotion()
	if new_type == C.TYPE_QUEEN:
		run_state.encounter_stats.on_promotion_to_queen()


# ============================================================================
# Завершение стадии
# ============================================================================

## Завершить стадию (вызывать при status != STATUS_ONGOING). Исходы:
# - STATUS_WHITE_WON: XP (clear_xp фазы; xp_bonus только финальной стадии) ->
#   синхронизация героев -> подвиг "encounter_won" (босс: ПОСЛЕДНЯЯ фаза,
#   вложенный boss-контекст с позицией ФИНАЛА) -> drain уведомлений ->
#   черновики -> complete_node (босс -> finished won) либо stage_advance;
# - STATUS_BLACK_WON (мат или ЛЮБАЯ ничья — 4.3): mark_finished("lost").
## Возвращает {outcome, next_stage_index, unlocks, resolved_drafts, xp_events}.
func finish_stage(run_state: RunState, stage: GameState, content: Dictionary, pick_policy: Callable = Callable()) -> Dictionary:
	var result := {
		"outcome": "",
		"next_stage_index": -1,
		"unlocks": [] as Array,
		"resolved_drafts": [] as Array,
		"xp_events": [] as Array,
	}
	if stage.status == C.STATUS_ONGOING:
		push_error("EncounterRunner.finish_stage: стадия ещё идёт (ply=%d)" % stage.ply)
		result["outcome"] = "ongoing"
		return result
	var encounter_id := str(run_state.encounter_stats.encounter_id)
	var encounter := _find_encounter(content, encounter_id)
	if encounter.is_empty():
		push_error("EncounterRunner.finish_stage: встреча '%s' не найдена" % encounter_id)
		result["outcome"] = "ongoing"
		return result
	var phases: Array = encounter.get("phases", [])
	var stage_index := stage.stage_index
	var is_final := stage_index >= phases.size() - 1
	var xp_events: Array = []
	if stage.status == C.STATUS_WHITE_WON:
		var phase: Dictionary = phases[stage_index]
		XpSystem.award_victory(stage, {
			"clear_xp": int(phase.get("clear_xp", XpSystem.DEFAULT_CLEAR_XP)),
			"xp_bonus": int(encounter.get("xp_bonus", 0)),
			"is_final_stage": is_final,
		}, xp_events)
		_sync_heroes_from_state(run_state, stage)
		# Подвиги (13.8): только финальная стадия; босс — позиция финала.
		if _profile != null:
			var ctx := {
				"encounter_id": encounter_id,
				"tier": str(encounter.get("tier", "regular")),
				"white_losses": run_state.encounter_stats.white_losses,
				"promoted_to_queen": run_state.encounter_stats.promoted_to_queen,
			}
			if str(encounter.get("tier", "")) == "boss" and is_final:
				ctx["boss"] = {
					"white_piece_counts": white_piece_counts(stage),
					"queen_captured_count": run_state.run_stats.queen_captured_count,
				}
			_profile.evaluate_event(&"encounter_won", ctx)
			result["unlocks"] = _profile.drain_unlock_notifications()
		# Черновики ДО complete_node (сид использует current_node_id; 9.1:
		# очередь разрешается до старта следующей фазы).
		result["resolved_drafts"] = resolve_pending_drafts(run_state, stage, content, pick_policy)
		if is_final:
			run_state.complete_node(run_state.current_node_id)
			result["outcome"] = "encounter_won"
		else:
			result["outcome"] = "stage_advance"
			result["next_stage_index"] = stage_index + 1
	else:
		# Мат белому или любая ничья (пат/повторение/лимит — 4.3): поражение.
		run_state.mark_finished(RunState.RESULT_LOST)
		result["outcome"] = "run_lost"
	result["xp_events"] = xp_events
	return result


## Разрешить очередь черновиков (5.3): порядок записей pending_drafts (уже
## HERO_ORDER из XpSystem); кандидаты = открытые в профиле MINUS взятые;
## карточки = DraftService.select_cards(candidates, draft_seed); выбор —
## pick_policy(hero, cards) -> ability_id (пусто — пропуск) или первая карта;
## draft_counter += 1 на КАЖДЫЙ черновик (включая пропуск).
func resolve_pending_drafts(run_state: RunState, stage: GameState, content: Dictionary, pick_policy: Callable = Callable()) -> Array:
	if _draft_service.pool_for(&"king").is_empty():
		_draft_service.set_content(content)
	var resolved: Array = []
	var guard := 0
	while not stage.pending_drafts.is_empty() and guard < 64:
		guard += 1
		var entry: Dictionary = stage.pending_drafts[0]
		var hero := StringName(str(entry.get("hero", "")))
		var unlocked: Array = []
		if _profile != null:
			unlocked = _profile.get_unlocked_for_hero(hero)
		var taken := DraftService.taken_for_hero(stage, hero)
		var candidates: Array = _draft_service.get_candidates(hero, unlocked, taken)
		var seed_value := DraftService.draft_seed(
			run_state.seed_value, run_state.current_node_id, stage.stage_index, run_state.draft_counter, unlocked)
		var cards: Array = DraftService.select_cards(candidates, seed_value)
		var pick := StringName("")
		if not cards.is_empty():
			if pick_policy.is_valid():
				pick = StringName(str(pick_policy.call(hero, cards)))
			else:
				pick = StringName(str(cards[0]))
		var before := stage.pending_drafts.size()
		var pick_result: Dictionary = _draft_service.resolve_pick(stage, hero, pick, content)
		if stage.pending_drafts.size() == before:
			stage.pending_drafts.remove_at(0)  # защитно: resolve_pick не удалил.
		run_state.draft_counter += 1
		_sync_heroes_from_state(run_state, stage)
		resolved.append(pick_result)
	return resolved


# ============================================================================
# Вспомогательное
# ============================================================================

## Живые белые фигуры по типам + total (для боссовых условий подвигов, 13.8).
static func white_piece_counts(stage: GameState) -> Dictionary:
	var counts := {
		"king": 0, "queen": 0, "rook": 0, "bishop": 0, "knight": 0, "pawn": 0,
		"total": 0,
	}
	for uid in stage.pieces:
		var piece: PieceState = stage.pieces[uid]
		if piece.alive and piece.color == C.WHITE:
			var key := str(piece.type)
			counts[key] = int(counts.get(key, 0)) + 1
			counts["total"] = int(counts["total"]) + 1
	return counts


## Синхронизация героев из боевого состояния в run_state (после XP/черновиков).
func _sync_heroes_from_state(run_state: RunState, stage: GameState) -> void:
	for hero in stage.heroes.keys():
		var hero_data: Dictionary = stage.heroes[hero]
		var key := str(hero)
		if not run_state.heroes.has(key):
			run_state.heroes[key] = {"xp": 0, "level": 1, "abilities": []}
		var target: Dictionary = run_state.heroes[key]
		target["xp"] = int(hero_data.get("xp", 0))
		target["level"] = int(hero_data.get("level", 1))
		target["abilities"] = _string_array(hero_data.get("abilities", []))


## Вражеские способности: группировка по цели (НЕСКОЛЬКО апгрейдов на фигуру —
## один set_piece_abilities, т.к. выдача ЗАМЕНЯЕТ список). Цели: клетка ("e8"),
## групповые "all_pawns"/"all_rooks"/"all_bishops"/"all_knights"/"all_queens"/
## "all_kings" — только ЧЁРНЫЕ фигуры. МНОЖЕСТВО ветвей match синхронно с
## ContentDB.GROUP_TARGET_TYPES (расхождение = «некорректная цель» — M7 фикс 3).
func _apply_enemy_upgrades(state: GameState, upgrades: Array) -> void:
	var grouped: Dictionary = {}
	for entry in upgrades:
		if not (entry is Dictionary):
			continue
		var target := str((entry as Dictionary).get("target", ""))
		var ability := StringName(str((entry as Dictionary).get("ability", "")))
		if target == "" or ability == StringName(""):
			continue
		if not grouped.has(target):
			grouped[target] = []
		(grouped[target] as Array).append(ability)
	for target_key in grouped.keys():
		var abilities: Array = grouped[target_key]
		match str(target_key):
			"all_pawns":
				_upgrade_type(state, C.TYPE_PAWN, abilities)
			"all_rooks":
				_upgrade_type(state, C.TYPE_ROOK, abilities)
			"all_bishops":
				_upgrade_type(state, C.TYPE_BISHOP, abilities)
			"all_knights":
				_upgrade_type(state, C.TYPE_KNIGHT, abilities)
			"all_queens":
				_upgrade_type(state, C.TYPE_QUEEN, abilities)
			"all_kings":
				_upgrade_type(state, C.TYPE_KING, abilities)
			_:
				var square := _parse_square(str(target_key))
				if square == -1:
					push_error("EncounterRunner: некорректная цель '%s'" % str(target_key))
					continue
				var piece := state.piece_at(square)
				if piece == null or piece.color != C.BLACK:
					push_error("EncounterRunner: цель '%s' — нет чёрной фигуры" % str(target_key))
					continue
				state.set_piece_abilities(square, abilities)


static func _upgrade_type(state: GameState, piece_type: StringName, abilities: Array) -> void:
	for uid in state.pieces:
		var piece: PieceState = state.pieces[uid]
		if piece.alive and piece.color == C.BLACK and piece.type == piece_type:
			# set_piece_abilities: target 0..63 с занятой клеткой = КЛЕТКА, иначе
			# UID — uid (<64) без клетки молча апгредил бы фигуру на board[uid].
			state.set_piece_abilities(piece.square, abilities)


## Имя клетки "e8" -> индекс (a1=0); -1 при ошибке.
static func _parse_square(name: String) -> int:
	if name.length() != 2:
		return -1
	var file := name.unicode_at(0) - "a".unicode_at(0)
	var rank_text := name.substr(1, 1)
	if not rank_text.is_valid_int():
		return -1
	var rank := rank_text.to_int() - 1
	if file < 0 or file > 7 or rank < 0 or rank > 7:
		return -1
	return C.square(file, rank)


static func _find_encounter(content: Dictionary, encounter_id: String) -> Dictionary:
	var encounters: Variant = content.get("encounters", [])
	if encounters is Array:
		for entry in encounters:
			if entry is Dictionary and str((entry as Dictionary).get("id", "")) == encounter_id:
				return entry
	return {}


static func _heroes_json(heroes: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for key in heroes.keys():
		var data: Dictionary = heroes[key]
		result[str(key)] = {
			"xp": int(data.get("xp", 0)),
			"level": int(data.get("level", 1)),
			"abilities": _string_array(data.get("abilities", [])),
		}
	return result


static func _string_array(source: Variant) -> Array[String]:
	var result: Array[String] = []
	if source is Array:
		for item in (source as Array):
			result.append(str(item))
	return result