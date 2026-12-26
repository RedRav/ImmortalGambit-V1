# tests/test_run_battle.gd
# Тесты слоя забега: RunState (переходы/round-trip), EncounterRunner (подготовка
# стадии, XP/подвиги/черновики в порядке 13.8, фазы босса, achievements по
# финальной позиции, «Феникс» и ach_queen_fallen, поражение, превращения) и
# быстрый симулятор (15.6–15.7). Группа: run (фильтр --filter=test_run).
# Файлы: user://test_run_* (уборка в _teardown). Реальные user://run.json и
# profile.json не затрагиваются (проверено test_real_user_files_untouched).
extends "res://tests/assertions.gd"

const C := preload("res://core/rules/constants.gd")

## Мат в 1 ход: Ra8# (чёрный король g8 закрыт своими пешками).
const MATE_FEN := "6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 1"
## Сценарий взятия ферзя: W:Rb1 (тихий), B:Qa5xa2 (ферзь белых взят; чёрный
## ферзь с a2 НЕ достаёт b8-g8 — ни блокировка, ни взятие ладьи), W:Rb8#.
const QUEEN_FEN := "6k1/5ppp/8/q7/8/8/Q7/R5K1 w - - 0 1"
## Белая пешка a7 (первое поле FEN = 8-я горизать!), превращение a7-a8=Q.
const WHITE_PROMO_FEN := "8/P7/8/8/8/8/8/K6k w - - 0 1"
## Чёрная ПЕШКА b2 ('p', не 'b' — иначе b2-b1 не превращение), b2-b1=Q.
const BLACK_PROMO_FEN := "6k1/8/8/8/8/8/1p6/7K w - - 0 1"
## Быстрый AI для тестов симулятора (15.7: бюджет < 60 c на fast-suite).
const FAST_AI := {"node_budget": 300, "quiescence": 0, "max_depth": 1, "time_limit_ms": 0}

var _content: Dictionary = {}
## Node-экземпляры, созданные тестами (освобождаются в _teardown).
var _created: Array = []
## Карточки черновиков, перехваченные политикой выбора (hero -> cards).
var _captured_cards: Dictionary = {}
## Флаг полного прогона (раннер устанавливает, если поле объявлено).
var full_run := false


# ============================================================================
# RunState
# ============================================================================

func test_run_state_new_run() -> void:
	var run := RunState.new_run(42)
	assert_eq(run.nodes.size(), 16, "узлов 16")
	assert_eq(run.current_node_id, "", "current пуст")
	assert_eq(str(run.get_available_nodes()), str(["f0_0"]), "доступен только старт")
	assert_eq(run.heroes.size(), 6, "героев 6")
	for hero in ["king", "queen", "rook", "bishop", "knight", "pawn"]:
		var data: Dictionary = run.heroes[hero]
		assert_eq(int(data["xp"]), 0, "xp %s" % hero)
		assert_eq(int(data["level"]), 1, "level %s" % hero)
		assert_eq((data["abilities"] as Array).size(), 0, "abilities %s" % hero)
	assert_false(run.is_finished(), "не завершён")
	assert_eq(str(run.get_node("f0_0").get("encounter_id", "")), "act1_militia", "старт — militia")
	assert_eq(str(run.get_node("f5_0").get("tier", "")), "boss", "этаж 5 — босс")
	# Детерминизм.
	var run2 := RunState.new_run(42)
	assert_eq(str(run2.to_dict()), str(run.to_dict()), "детерминизм new_run")


func test_run_state_transitions() -> void:
	var run := RunState.new_run(7)
	# Невалидные вызовы.
	assert_false(run.complete_node("f0_0"), "complete без входа")
	assert_false(run.enter_node("f3_1"), "enter недоступного узла")
	# Старт.
	assert_true(run.enter_node("f0_0"), "enter старта")
	assert_eq(run.current_node_id, "f0_0", "current")
	assert_eq(run.get_available_nodes().size(), 0, "в бою доступных нет")
	assert_false(run.enter_node("f1_0"), "enter во время боя")
	# Завершение старта: этаж 1 доступен.
	assert_true(run.complete_node("f0_0"), "complete старта")
	assert_eq(str(run.visited_path), str(["f0_0"]), "visited_path")
	var available := run.get_available_nodes()
	assert_eq(available.size(), 3, "этаж 1: 3 узла")
	for id in available:
		assert_eq(int(run.get_node(id).get("floor", -1)), 1, "узел этажа 1")
	assert_false(run.complete_node("f1_0"), "complete не текущего (current пуст)")
	# Вход: siblings блокируются (frontier, «назад нельзя»).
	run.enter_node(available[0])
	assert_eq(run.get_available_nodes().size(), 0, "siblings заблокированы")
	# Путь до босса без боёв.
	_walk_to_boss_enter(run)
	var boss_id := run.current_node_id
	assert_eq(str(run.get_node(boss_id).get("tier", "")), "boss", "дошли до босса")
	assert_false(run.is_finished(), "босс не завершён")
	assert_true(run.complete_node(boss_id), "complete босса")
	assert_true(run.is_finished(), "завершён")
	assert_eq(run.finish_result, "won", "победа")
	assert_false(run.enter_node("f0_0"), "enter после завершения")


func test_run_state_round_trip() -> void:
	var run := RunState.new_run(99)
	run.enter_node("f0_0")
	run.complete_node("f0_0")
	run.draft_counter = 3
	run.run_stats.on_white_capture(&"pawn", &"knight")
	run.battle_snapshot = {
		"encounter_id": "x",
		"stage_index": 1,
		"heroes": RunState.new_run(99).heroes.duplicate(true),
		"ai_seed": 5,
		"encounter_stats": {
			"encounter_id": "x", "white_losses": 2, "promoted_to_queen": true, "stage_index": 1,
		},
		"run_stats": run.run_stats.to_dict(),
		"draft_counter": 3,
	}
	# JSON-совместимость: stringify -> parse -> from_dict.
	var parsed: Variant = JSON.parse_string(JSON.stringify(run.to_dict()))
	assert_true(parsed is Dictionary, "to_dict JSON-совместим")
	if not (parsed is Dictionary):
		return
	var restored := RunState.from_dict(parsed as Dictionary)
	assert_eq(restored.seed_value, 99, "seed")
	assert_eq(restored.current_node_id, "", "current")
	assert_eq(str(restored.visited_path), str(run.visited_path), "visited_path")
	assert_eq(restored.draft_counter, 3, "draft_counter")
	assert_eq(restored.run_stats.total_captures, 1, "run_stats")
	assert_eq(restored.run_stats.captures_by_hero.get(&"pawn", 0), 1, "captures_by_hero")
	# encounter_stats восстанавливается из battle_snapshot (14.3).
	assert_eq(restored.encounter_stats.white_losses, 2, "encounter_stats.white_losses")
	assert_true(restored.encounter_stats.promoted_to_queen, "encounter_stats.promoted")
	assert_eq(int(restored.battle_snapshot.get("stage_index", -1)), 1, "snapshot")
	assert_false(restored.is_finished(), "не завершён")


# ============================================================================
# EncounterRunner: подготовка стадии
# ============================================================================

func test_prepare_stage_militia() -> void:
	var content := _real_content()
	var profile : Variant = _make_profile(content, "prep1")
	var runner := EncounterRunner.new(profile)
	var run := RunState.new_run(5)
	run.enter_node("f0_0")
	var stage := runner.prepare_stage(run, "act1_militia", 0, content)
	assert_eq(stage.status, C.STATUS_ONGOING, "статус ongoing")
	assert_eq(stage.side_to_move, C.WHITE, "ход белых")
	assert_eq(stage.ply, 0, "ply 0")
	assert_eq(stage.move_limit_plies, 100, "лимит 100")
	assert_eq(stage.stage_index, 0, "stage_index")
	# Снимок (14.3).
	var snap: Dictionary = run.battle_snapshot
	assert_eq(str(snap.get("encounter_id", "")), "act1_militia", "snapshot encounter")
	assert_eq(int(snap.get("stage_index", -1)), 0, "snapshot stage")
	assert_true(snap.has("ai_seed"), "snapshot ai_seed")
	assert_true(snap.has("heroes"), "snapshot heroes")
	assert_eq(int((snap.get("run_stats", {}) as Dictionary).get("total_captures", -1)), 0, "snapshot run_stats")
	assert_eq(int(snap.get("draft_counter", -1)), 0, "snapshot draft_counter")
	# Militia: враг без способностей; белые — без способностей (новый профиль).
	for uid in stage.pieces:
		var piece: PieceState = stage.pieces[uid]
		assert_eq(piece.abilities.size(), 0, "способности пусты: %s" % str(piece.type))
	assert_eq(stage.heroes.size(), 6, "героев в состоянии 6")


func test_prepare_stage_enemy_upgrades_grouped() -> void:
	var content := _real_content()
	var profile : Variant = _make_profile(content, "prep2")
	var runner := EncounterRunner.new(profile)
	var run := RunState.new_run(5)
	run.enter_node("f0_0")
	var stage := runner.prepare_stage(run, "act1_iron_king", 0, content)
	# Король e8: ДВЕ способности одной цели — группировка (set_piece_abilities
	# заменяет список: по одной на вызов — вторая стёрла бы первую).
	var king: PieceState = stage.piece_at(C.square(4, 7))
	assert_not_null(king, "король e8")
	if king != null:
		var king_abilities: Array = []
		for a in king.abilities:
			king_abilities.append(str(a))
		king_abilities.sort()
		assert_eq(str(king_abilities), str(["king_double_step", "king_swap"]), "король e8")
	# Ладьи: rook_bastion; пешки: pawn_bayonet; ферзь d8: queen_knight_star.
	for file in [0, 7]:
		var rook: PieceState = stage.piece_at(C.square(file, 7))
		assert_not_null(rook, "ладья %d" % file)
		if rook != null:
			assert_true(rook.abilities.has(&"rook_bastion"), "ладья bastion")
	var pawn_count := 0
	for uid in stage.pieces:
		var piece: PieceState = stage.pieces[uid]
		if piece.color == C.BLACK and piece.type == C.TYPE_PAWN:
			pawn_count += 1
			assert_true(piece.abilities.has(&"pawn_bayonet"), "пешка bayonet")
	assert_eq(pawn_count, 8, "пешек 8")
	var queen: PieceState = stage.piece_at(C.square(3, 7))
	assert_not_null(queen, "ферзь d8")
	if queen != null:
		assert_true(queen.abilities.has(&"queen_knight_star"), "ферзь knight_star")


## Регрессия M7 фикса 3 (ошибка консоли в окне): групповая цель "all_queens"
## (act1_court_shadows) падала в клеточную ветку _apply_enemy_upgrades —
## push_error «некорректная цель» и МОЛЧАЛИВЫЙ пропуск всей группы (чёрные
## ферзи оставались без апгрейдов). ContentDB.GROUP_TARGET_TYPES all_queens
## СОДЕРЖАЛ (валидатор пропускал), а match раннера — нет: расхождение списков.
func test_prepare_stage_court_shadows_all_queens() -> void:
	var content := _real_content()
	var profile : Variant = _make_profile(content, "prep3")
	var runner := EncounterRunner.new(profile)
	var run := RunState.new_run(5)
	run.enter_node("f0_0")
	var stage := runner.prepare_stage(run, "act1_court_shadows", 0, content)
	# Чёрный ферзь d8: ОБЕ способности группы (группировка — один set).
	var queen: PieceState = stage.piece_at(C.square(3, 7))
	assert_not_null(queen, "ферзь d8")
	if queen != null:
		var qs: Array = []
		for a in queen.abilities:
			qs.append(str(a))
		qs.sort()
		assert_eq(str(qs), str(["queen_knight_star", "queen_mirror_swap"]),
			"ферзь d8: обе способности группы")
	# Белый ферзь d1 НЕ апгрейдится (враг — только чёрные).
	var white_queen: PieceState = stage.piece_at(C.square(3, 0))
	assert_not_null(white_queen, "белый ферзь d1")
	if white_queen != null:
		assert_eq(white_queen.abilities.size(), 0, "белый ферзь без способностей")
	# Остальные группы той же встречи продолжают работать.
	var knight: PieceState = stage.piece_at(C.square(6, 7))
	assert_not_null(knight, "конь g8")
	if knight != null:
		assert_true(knight.abilities.has(&"knight_gambit"), "конь gambit")
	var bishop: PieceState = stage.piece_at(C.square(5, 7))
	assert_not_null(bishop, "слон f8")
	if bishop != null:
		assert_true(bishop.abilities.has(&"bishop_glide"), "слон glide")


## Синхронизация ContentDB.GROUP_TARGET_TYPES <-> EncounterRunner (корень M7
## фикса 3: списки разошлись — валидатор пропускал группу, которую раннер
## молча пропускал). Каждая групповая цель обязана: (а) иметь способность
## нужного типа в карте теста И (б) реально апгрейдить чёрные фигуры этого
## типа на стандартной доске (белые — не трогать).
func test_group_targets_every_type_upgraded() -> void:
	var group_ability := {
		&"pawn": &"pawn_bayonet", &"knight": &"knight_gambit", &"bishop": &"bishop_glide",
		&"rook": &"rook_bastion", &"queen": &"queen_knight_star", &"king": &"king_double_step",
	}
	var upgrades: Array = []
	for group_key in ContentDB.GROUP_TARGET_TYPES:
		var group_type: StringName = ContentDB.GROUP_TARGET_TYPES[group_key]
		assert_true(group_ability.has(group_type),
			"в карте теста есть способность для группы '%s'" % str(group_key))
		upgrades.append({"target": str(group_key), "ability": group_ability[group_type]})
	var content := _content_with(
		[_encounter("test_all_groups", "regular",
			[_phase("rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1", 3, upgrades)])],
	)
	var profile : Variant = _make_profile(content, "prep4")
	var runner := EncounterRunner.new(profile)
	var run := RunState.new_run(5)
	run.enter_node("f0_0")
	var stage := runner.prepare_stage(run, "test_all_groups", 0, content)
	# Каждая чёрная фигура типа группы получила свою способность; белые — нет.
	for uid in stage.pieces:
		var piece: PieceState = stage.pieces[uid]
		var ability: StringName = group_ability.get(piece.type, StringName(""))
		if ability == StringName(""):
			continue
		if piece.color == C.BLACK:
			assert_true(piece.abilities.has(ability),
				"чёрный %s: '%s'" % [str(piece.type), str(ability)])
		else:
			assert_false(piece.abilities.has(ability),
				"белый %s: '%s' не выдан" % [str(piece.type), str(ability)])


# ============================================================================
# EncounterRunner: порядок победы (XP -> подвиги -> открытия -> черновики)
# ============================================================================

func test_victory_order_elite_unlock_before_draft() -> void:
	_captured_cards.clear()
	var king_pool := {
		"name_key": "HERO_KING_NAME",
		"xp_thresholds": [0, 6, 16, 30],
		"ability_pool": ["king_double_step", "king_swap"],
	}
	var content := _content_with(
		[_encounter("test_elite", "elite", [_phase(MATE_FEN, 6)], "elite")],
		[_achievement("ach_test_elite", "encounter_won", ["king_swap"], {"type": "encounter_won", "tier": "elite"})],
		{"king": king_pool},
	)
	var profile : Variant = _make_profile(content, "order")
	var runner := EncounterRunner.new(profile)
	var run := RunState.new_run(11)
	run.enter_node("f0_0")
	_set_encounter(run, "f0_0", "test_elite")
	var stage := runner.prepare_stage(run, "test_elite", 0, content)
	# Победа: Ra8#.
	var applied := _apply(stage, 0, 56)
	stage = applied["state"]
	assert_eq(stage.status, C.STATUS_WHITE_WON, "мат")
	runner.after_move(run, stage, applied["events"])
	var finish := runner.finish_stage(run, stage, content, Callable(self, "_record_pick"))
	assert_eq(str(finish["outcome"]), "encounter_won", "исход")
	# Подвиг выдан ДО формирования черновиков этого же победы.
	assert_true(profile.is_achievement_completed(&"ach_test_elite"), "подвиг")
	# XP: +6 всем, +1 выжившим (король, ладья) -> уровень 2 у всех.
	for hero in ["king", "queen", "rook", "bishop", "knight", "pawn"]:
		var data: Dictionary = run.heroes[hero]
		var want_xp := 7 if str(hero) in ["king", "rook"] else 6
		assert_eq(int(data["xp"]), want_xp, "xp %s" % hero)
		assert_eq(int(data["level"]), 2, "level %s" % hero)
	# Кандидаты черновика короля ВКЛЮЧАЮТ king_swap (открыт подлогом выше).
	var king_cards: Array = _captured_cards.get("king", [])
	assert_true(king_cards.has("king_swap"), "king_swap в карточках короля: %s" % str(king_cards))
	assert_eq(int(run.draft_counter), 6, "draft_counter 6")
	assert_eq((finish["resolved_drafts"] as Array).size(), 6, "разрешено 6 черновиков")


# ============================================================================
# EncounterRunner: босс
# ============================================================================

func test_boss_phases_and_final_position() -> void:
	var ctx := _setup_boss_phase1()
	var run: RunState = ctx["run"]
	var runner: EncounterRunner = ctx["runner"]
	var content: Dictionary = ctx["content"]
	var profile: Variant = ctx["profile"]
	var stage: GameState = ctx["stage"]
	# Фаза 1: Ra8#.
	var applied := _apply(stage, 0, 56)
	stage = applied["state"]
	assert_eq(stage.status, C.STATUS_WHITE_WON, "фаза 1: мат")
	runner.after_move(run, stage, applied["events"])
	var finish := runner.finish_stage(run, stage, content)
	assert_eq(str(finish["outcome"]), "stage_advance", "переход к фазе 2")
	assert_eq(int(finish["next_stage_index"]), 1, "следующая стадия 1")
	# XP фазы 1: +3 (+1 королю/ладье); уровня 1 нет -> черновиков нет.
	assert_eq(int(run.heroes["king"]["xp"]), 4, "xp короля")
	assert_eq(int(run.heroes["pawn"]["xp"]), 3, "xp пешки")
	assert_eq(int(run.draft_counter), 0, "без черновиков")
	# Боссовые подвиги НЕ срабатывают на промежуточной фазе.
	assert_false(profile.is_achievement_completed(&"ach_test_boss_rook"), "роок-подвиг преждевременно")
	# Фаза 2: carry-статистика, сброс доски, способности фазы 2, снимок.
	var stage2 := runner.prepare_stage(run, "test_boss", 1, content, run.encounter_stats)
	assert_eq(int(run.battle_snapshot.get("stage_index", -1)), 1, "снимок фазы 2")
	assert_eq(stage2.stage_index, 1, "stage_index 1")
	var rook: PieceState = stage2.piece_at(0)
	assert_not_null(rook, "ладья восстановлена")
	if rook != null:
		assert_true(rook.alive, "ладья жива")
	var bayonet_count := 0
	for uid in stage2.pieces:
		var piece: PieceState = stage2.pieces[uid]
		if piece.color == C.BLACK and piece.type == C.TYPE_PAWN and piece.abilities.has(&"pawn_bayonet"):
			bayonet_count += 1
	assert_eq(bayonet_count, 3, "пешки фазы 2 с bayonet")
	assert_eq(int(stage2.heroes[&"king"]["xp"]), 4, "XP сохранён между фазами")
	# Фаза 2: Ra8# -> встреча выиграна, забег завершён.
	var applied2 := _apply(stage2, 0, 56)
	stage2 = applied2["state"]
	assert_eq(stage2.status, C.STATUS_WHITE_WON, "фаза 2: мат")
	runner.after_move(run, stage2, applied2["events"])
	var finish2 := runner.finish_stage(run, stage2, content)
	assert_eq(str(finish2["outcome"]), "encounter_won", "встреча выиграна")
	assert_true(run.is_finished(), "забег завершён")
	assert_eq(run.finish_result, "won", "победа")
	# Подвиги по ФИНАЛЬНОЙ позиции (последняя фаза): ладья жива; ферзей не было.
	assert_true(profile.is_achievement_completed(&"ach_test_boss_rook"), "роок-подвиг")
	assert_false(profile.is_achievement_completed(&"ach_test_queen_fallen"), "ферзь не пал")
	assert_true(run.visited_path.has(str(ctx["boss_id"])), "узел в пути")


func test_boss_snapshot_restore_current_phase() -> void:
	var ctx := _setup_boss_phase2()
	var run: RunState = ctx["run"]
	var runner: EncounterRunner = ctx["runner"]
	var content: Dictionary = ctx["content"]
	# Изменения посреди фазы 2 — должны откатиться к снимку.
	run.heroes["king"]["xp"] = 99
	run.run_stats.total_captures = 42
	run.draft_counter = 5
	run.encounter_stats.white_losses = 3
	var restored := runner.restore_stage(run, content)
	assert_eq(restored.stage_index, 1, "восстановлена текущая фаза (фаза 2, не вся встреча)")
	assert_eq(int(run.heroes["king"]["xp"]), 4, "откат героев")
	assert_eq(run.run_stats.total_captures, 0, "откат run_stats")
	assert_eq(run.draft_counter, 0, "откат draft_counter")
	assert_eq(run.encounter_stats.white_losses, 0, "откат encounter_stats")
	var bayonet := 0
	for uid in restored.pieces:
		var piece: PieceState = restored.pieces[uid]
		if piece.color == C.BLACK and piece.type == C.TYPE_PAWN and piece.abilities.has(&"pawn_bayonet"):
			bayonet += 1
	assert_eq(bayonet, 3, "доска фазы 2")


func test_boss_queen_fallen_with_and_without_phoenix() -> void:
	# Сценарий A: ферзь взят и МЁРТВ (новый профиль: queen_phoenix не открыта).
	var result_a := _run_queen_scenario(false, "queen_a")
	assert_eq(int(result_a["queen_captured"]), 1, "A: ферзь взят")
	assert_eq(int(result_a["white_losses"]), 1, "A: потеря")
	assert_eq(str(result_a["outcome"]), "encounter_won", "A: победа")
	assert_true(bool(result_a["ach_queen_fallen"]), "A: ach_queen_fallen")
	assert_false(bool(result_a["ach_first_capture"]), "A: взятий белых не было")
	assert_eq(int(result_a["white_queens_alive"]), 0, "A: ферзь мёртв")
	# Сценарий B: «Феникс» — ферзь взят (счётчик += 1) и ВОЗВРАЩЁН.
	var result_b := _run_queen_scenario(true, "queen_b")
	assert_eq(int(result_b["queen_captured"]), 1, "B: счётчик всё равно += 1")
	assert_true(bool(result_b["ach_queen_fallen"]), "B: ach_queen_fallen")
	assert_eq(int(result_b["white_queens_alive"]), 1, "B: феникс вернул ферзя")


# ============================================================================
# EncounterRunner: поражение и превращения
# ============================================================================

func test_defeat_keeps_profile() -> void:
	var content := _add_encounter(_real_content().duplicate(true),
		_encounter("test_defeat", "regular", [_phase(MATE_FEN, 3)]))
	var profile : Variant = _make_profile(content, "defeat")
	var runner := EncounterRunner.new(profile)
	var run := RunState.new_run(7)
	run.enter_node("f0_0")
	var stage := runner.prepare_stage(run, "test_defeat", 0, content)
	# Быстрое поражение: лимит 2 полухода.
	stage.move_limit_plies = 2
	var a1 := _apply(stage, C.square(6, 0), C.square(7, 0))  # Kh1
	stage = a1["state"]
	runner.after_move(run, stage, a1["events"])
	assert_eq(stage.status, C.STATUS_ONGOING, "ещё идёт")
	var a2 := _apply(stage, C.square(6, 7), C.square(7, 7))  # Kh8
	stage = a2["state"]
	runner.after_move(run, stage, a2["events"])
	assert_eq(stage.status, C.STATUS_BLACK_WON, "поражение по лимиту")
	assert_eq(str(stage.end_reason), str(C.END_REASON_MOVE_LIMIT), "причина")
	var finish := runner.finish_stage(run, stage, content)
	assert_eq(str(finish["outcome"]), "run_lost", "исход")
	assert_true(run.is_finished(), "завершён")
	assert_eq(run.finish_result, "lost", "результат lost")
	# Профиль цел: подвигов нет (взятий/побед не было), runner статистику не трогал.
	assert_eq(profile.get_completed_achievements().size(), 0, "профиль не тронут")


func test_promotions_stats() -> void:
	var content := _real_content().duplicate(true)
	content = _add_encounter(content, _encounter("test_promo_w", "regular", [_phase(WHITE_PROMO_FEN, 3)]))
	content = _add_encounter(content, _encounter("test_promo_b", "regular", [_phase(BLACK_PROMO_FEN, 3)]))
	var profile : Variant = _make_profile(content, "promo")
	var runner := EncounterRunner.new(profile)
	# Белая пешка a7-a8=Q: +1 превращение + флаг.
	var run := RunState.new_run(7)
	run.enter_node("f0_0")
	var stage := runner.prepare_stage(run, "test_promo_w", 0, content)
	var a1 := _apply(stage, C.square(0, 6), C.square(0, 7), &"queen")
	stage = a1["state"]
	runner.after_move(run, stage, a1["events"])
	assert_eq(run.run_stats.promotions_total, 1, "белое превращение")
	assert_true(run.encounter_stats.promoted_to_queen, "в ферзя")
	# Чёрная пешка b2-b1=Q: статистика забега НЕ меняется.
	var run2 := RunState.new_run(7)
	run2.enter_node("f0_0")
	var stage2 := runner.prepare_stage(run2, "test_promo_b", 0, content)
	var a2 := _apply(stage2, C.square(7, 0), C.square(7, 1))  # Kh2 (тихий ход)
	stage2 = a2["state"]
	runner.after_move(run2, stage2, a2["events"])
	var a3 := _apply(stage2, C.square(1, 1), C.square(1, 0), &"queen")  # b2-b1=Q
	stage2 = a3["state"]
	runner.after_move(run2, stage2, a3["events"])
	assert_eq(run2.run_stats.promotions_total, 0, "чёрное превращение не считается")
	assert_false(run2.encounter_stats.promoted_to_queen, "флаг только белый")


# ============================================================================
# Симулятор (быстрый режим; 15.7)
# ============================================================================

func test_sim_fast_new_profile() -> void:
	var content := _real_content()
	var profile : Variant = _make_profile(content, "sim1")
	var save : Variant = _make_save("sim1")
	var sim := RunSimulator.new(content, profile, save, FAST_AI)
	var result: Dictionary = sim.simulate_run(101, "random")
	assert_eq((result["errors"] as Array).size(), 0, "ошибок нет: %s" % str(result["errors"]))
	assert_ne(str(result["finish_result"]), "", "забег завершён")
	# Детерминизм: тот же (seed, policy) при сброшенном профиле -> тот же результат.
	profile.reset_profile()
	var result2: Dictionary = sim.simulate_run(101, "random")
	assert_eq(str(result2), str(result), "детерминизм симулятора")


func test_sim_fast_full_profile() -> void:
	var content := _real_content()
	var profile : Variant = _make_profile(content, "sim2")
	_complete_all_achievements(profile, content)
	var save : Variant = _make_save("sim2")
	var sim := RunSimulator.new(content, profile, save, FAST_AI)
	var result: Dictionary = sim.simulate_run(202, "greedy")
	assert_eq((result["errors"] as Array).size(), 0, "ошибок нет: %s" % str(result["errors"]))
	assert_ne(str(result["finish_result"]), "", "забег завершён")
	#Greedy на полном профиле: доступны все пулы черновиков; проверяем только
	# отсутствие ошибок и завершённость (победы — предмет balance_report).


## strong-политика (M8): белые — Search veteran (детерминирован), черновики/
## узлы — как greedy. Быстрый режим (FAST_AI): завершённость + детерминизм
## (тот же seed -> тот же результат; «одинаковый seed + ходы + выбор карточек
## -> одинаковый забег», 15.6/M8).
func test_sim_strong_policy() -> void:
	var content := _real_content()
	var profile : Variant = _make_profile(content, "sim3")
	var save : Variant = _make_save("sim3")
	var sim := RunSimulator.new(content, profile, save, FAST_AI)
	var result: Dictionary = sim.simulate_run(404, "strong")
	assert_eq((result["errors"] as Array).size(), 0, "ошибок нет: %s" % str(result["errors"]))
	assert_ne(str(result["finish_result"]), "", "забег завершён")
	profile.reset_profile()
	var result2: Dictionary = sim.simulate_run(404, "strong")
	assert_eq(str(result2), str(result), "детерминизм strong-политики")


func test_sim_full_runs() -> void:
	if not full_run:
		return
	var content := _real_content()
	# 5 забегов random на новом профиле (реальные настройки AI).
	var profile_new : Variant = _make_profile(content, "simfull1")
	var sim_new := RunSimulator.new(content, profile_new, _make_save("simfull1"))
	for seed_value in [1, 2, 3, 4, 5]:
		var r: Dictionary = sim_new.simulate_run(seed_value, "random")
		assert_eq((r["errors"] as Array).size(), 0, "seed %d: ошибок нет" % seed_value)
		assert_ne(str(r["finish_result"]), "", "seed %d: завершён" % seed_value)
		profile_new.reset_profile()
	# 5 забегов greedy на полном профиле.
	var profile_full : Variant = _make_profile(content, "simfull2")
	_complete_all_achievements(profile_full, content)
	var sim_full := RunSimulator.new(content, profile_full, _make_save("simfull2"))
	for seed_value in [6, 7, 8, 9, 10]:
		var r: Dictionary = sim_full.simulate_run(seed_value, "greedy")
		assert_eq((r["errors"] as Array).size(), 0, "seed %d: ошибок нет" % seed_value)
		assert_ne(str(r["finish_result"]), "", "seed %d: завершён" % seed_value)


func test_real_user_files_untouched() -> void:
	var profile_before := _read_file_if_exists("user://profile.json")
	var run_before := _read_file_if_exists("user://run.json")
	var content := _real_content()
	var profile : Variant = _make_profile(content, "untouched")
	var sim := RunSimulator.new(content, profile, _make_save("untouched"), FAST_AI)
	var result: Dictionary = sim.simulate_run(303, "random")
	assert_eq((result["errors"] as Array).size(), 0, "ошибок нет")
	assert_eq(_read_file_if_exists("user://profile.json"), profile_before, "profile.json не тронут")
	assert_eq(_read_file_if_exists("user://run.json"), run_before, "run.json не тронут")


## M8 (15.6): фикстура tests/fixtures/midrun_white.json валидна относительно
## контента: 6 героев × ровно 2 СТАРТОВЕ способности (unlocked_by_default,
## принадлежат герою), уровень 3 (xp=16 — порог 0/6/16/30). Фикстуру использует
## tools/balance_boss.gd (балансовый прогон босса); тест защищает от дрейфа
## данных (переименование/смена unlocked_by_default способностей).
func test_midrun_fixture_valid() -> void:
	var content := _real_content()
	var text := FileAccess.get_file_as_string("res://tests/fixtures/midrun_white.json")
	assert_false(text.is_empty(), "фикстура загружается")
	if text.is_empty():
		return
	var fixture: Variant = JSON.parse_string(text)
	assert_true(fixture is Dictionary, "фикстура — JSON-объект")
	if not (fixture is Dictionary):
		return
	var data: Dictionary = fixture
	assert_eq(int(data.get("level", 0)), 3, "уровень 3")
	assert_eq(int(data.get("xp", -1)), 16, "xp=16 (порог уровня 3: 0/6/16/30)")
	var heroes: Variant = data.get("heroes", null)
	assert_true(heroes is Dictionary, "heroes — объект")
	if not (heroes is Dictionary):
		return
	var by_id := {}
	for entry in content.get("abilities", []):
		if entry is Dictionary:
			by_id[StringName(str((entry as Dictionary).get("id", "")))] = entry
	for hero_key in ["king", "queen", "rook", "bishop", "knight", "pawn"]:
		var list: Variant = (heroes as Dictionary).get(hero_key, null)
		assert_true(list is Array and (list as Array).size() == 2,
			"герой '%s': ровно 2 способности" % hero_key)
		if not (list is Array):
			continue
		for ability_id in (list as Array):
			var id := StringName(str(ability_id))
			assert_true(by_id.has(id), "способность '%s' существует" % str(id))
			if not by_id.has(id):
				continue
			var record: Dictionary = by_id[id]
			assert_eq(str(record.get("hero", "")), hero_key,
				"'%s' принадлежит герою '%s'" % [str(id), hero_key])
			assert_true(bool(record.get("unlocked_by_default", false)),
				"'%s' стартовая (unlocked_by_default)" % str(id))


# ============================================================================
# Сценарии босса с ферзём
# ============================================================================

## Сценарий: W:Ra1-b1 (тихий), B:Qa5xa2 (ферзь белых взят), W:Rb1-b8#.
## phoenix — выдать queen_phoenix (ферзь вернётся на первую свободную клетку
## 1-й горизонтали — a1).
func _run_queen_scenario(phoenix: bool, suffix: String) -> Dictionary:
	var content := _add_encounter(_real_content().duplicate(true),
		_encounter("test_boss_q", "boss", [_phase(QUEEN_FEN, 3)], "boss"))
	var profile : Variant = _make_profile(content, suffix)
	var runner := EncounterRunner.new(profile)
	var run := RunState.new_run(7)
	_walk_to_boss_enter(run)
	_set_encounter(run, run.current_node_id, "test_boss_q")
	var stage := runner.prepare_stage(run, "test_boss_q", 0, content)
	if phoenix:
		stage.grant_hero_ability(&"queen", &"queen_phoenix")
	var a1 := _apply(stage, C.square(0, 0), C.square(1, 0))  # Ra1-b1
	stage = a1["state"]
	runner.after_move(run, stage, a1["events"])
	var a2 := _apply(stage, C.square(0, 4), C.square(0, 1))  # Qa5xa2
	stage = a2["state"]
	runner.after_move(run, stage, a2["events"])
	var a3 := _apply(stage, C.square(1, 0), C.square(1, 7))  # Rb8#
	stage = a3["state"]
	runner.after_move(run, stage, a3["events"])
	assert_eq(stage.status, C.STATUS_WHITE_WON, "мат")
	var finish := runner.finish_stage(run, stage, content)
	var white_queens := 0
	for uid in stage.pieces:
		var piece: PieceState = stage.pieces[uid]
		if piece.color == C.WHITE and piece.type == C.TYPE_QUEEN and piece.alive:
			white_queens += 1
	return {
		"outcome": str(finish["outcome"]),
		"queen_captured": run.run_stats.queen_captured_count,
		"white_losses": run.encounter_stats.white_losses,
		"ach_queen_fallen": profile.is_achievement_completed(&"ach_queen_fallen"),
		"ach_first_capture": profile.is_achievement_completed(&"ach_first_capture"),
		"white_queens_alive": white_queens,
	}


# ============================================================================
# Сетапы
# ============================================================================

## Босс-сценарий до победы в фазе 1 (возвращает контекст для продолжения).
func _setup_boss_phase1() -> Dictionary:
	var content := _boss_content("boss_phases")
	var profile : Variant = _make_profile(content, "boss_phases")
	var runner := EncounterRunner.new(profile)
	var run := RunState.new_run(7)
	_walk_to_boss_enter(run)
	var boss_id := run.current_node_id
	_set_encounter(run, boss_id, "test_boss")
	var stage := runner.prepare_stage(run, "test_boss", 0, content)
	return {
		"run": run, "runner": runner, "content": content,
		"profile": profile, "stage": stage, "boss_id": boss_id,
	}


## Босс-сценарий с подготовленной фазой 2 (снимок — начало фазы 2).
func _setup_boss_phase2() -> Dictionary:
	var ctx := _setup_boss_phase1()
	var run: RunState = ctx["run"]
	var runner: EncounterRunner = ctx["runner"]
	var content: Dictionary = ctx["content"]
	var stage: GameState = ctx["stage"]
	var applied := _apply(stage, 0, 56)
	stage = applied["state"]
	runner.after_move(run, stage, applied["events"])
	runner.finish_stage(run, stage, content)
	stage = runner.prepare_stage(run, "test_boss", 1, content, run.encounter_stats)
	ctx["stage"] = stage
	return ctx


func _boss_content(suffix: String) -> Dictionary:
	return _content_with(
		[_encounter("test_boss", "boss", [
			_phase(MATE_FEN, 3),
			_phase(MATE_FEN, 3, [{"target": "all_pawns", "ability": "pawn_bayonet"}]),
		], "boss")],
		[
			_achievement("ach_test_boss_rook", "boss_defeated", ["rook_bastion"],
				{"type": "boss_defeated", "min_pieces_of_type": {"rook": 1}}),
			_achievement("ach_test_queen_fallen", "boss_defeated", ["queen_phoenix"],
				{"type": "boss_defeated", "min_queen_captured_count": 1}),
		],
	)


# ============================================================================
# Хелперы
# ============================================================================

## Реальный контент (один раз на файл теста).
func _real_content() -> Dictionary:
	if _content.is_empty():
		var db: Variant = load("res://autoload/ContentDB.gd").new()
		_created.append(db)
		assert_true(db.load_all(), "load_all(): %s" % str(db.load_errors))
		_content = db.get_content()
	return _content


## Контент с кастомными встречами/подвигами/пулом героя.
func _content_with(encounters: Array, achievements: Array = [], heroes_patch: Dictionary = {}) -> Dictionary:
	var content := _real_content().duplicate(true)
	content["encounters"] = encounters
	if not achievements.is_empty():
		content["achievements"] = achievements
	if not heroes_patch.is_empty():
		for hero_key in heroes_patch.keys():
			(content["heroes"] as Dictionary)[str(hero_key)] = heroes_patch[hero_key]
	return content


func _add_encounter(content: Dictionary, encounter: Dictionary) -> Dictionary:
	content["encounters"] = (content["encounters"] as Array).duplicate()
	(content["encounters"] as Array).append(encounter)
	return content


func _encounter(id: String, tier: String, phases: Array, ai_profile := "regular", xp_bonus := 0) -> Dictionary:
	return {
		"id": id, "act": 1, "tier": tier, "name_key": "", "desc_key": "",
		"ai_profile": ai_profile, "xp_bonus": xp_bonus, "phases": phases,
	}


func _phase(fen: String, clear_xp: int, upgrades: Array = [], time_limit_ms := 0) -> Dictionary:
	var result := {
		"name_key": "", "intro_key": "", "fen": fen,
		"clear_xp": clear_xp, "enemy_upgrades": upgrades,
	}
	if time_limit_ms > 0:
		result["ai_time_limit_ms"] = time_limit_ms
	return result


func _achievement(id: String, event: String, rewards: Array, condition: Dictionary) -> Dictionary:
	return {
		"id": id, "name_key": "", "desc_key": "", "event": event,
		"reward_abilities": rewards, "condition": condition,
	}


func _make_profile(content: Dictionary, suffix: String) -> Variant:
	var script := load("res://autoload/ProfileService.gd")
	var service: Variant = script.new()
	_created.append(service)
	service.set_profile_path_for_tests("user://test_run_profile_%s.json" % suffix)
	service.set_content_for_tests(content)
	service.bootstrap()
	return service


func _make_save(suffix: String) -> Variant:
	var script := load("res://autoload/SaveService.gd")
	var service: Variant = script.new()
	_created.append(service)
	service.set_run_path_for_tests("user://test_run_save_%s.json" % suffix)
	return service


func _complete_all_achievements(profile: Variant, content: Dictionary) -> void:
	var profile_obj: Profile = profile.get_profile()
	for entry in content.get("achievements", []):
		if entry is Dictionary:
			profile_obj.complete_achievement(StringName(str((entry as Dictionary).get("id", ""))))


## Пройти до входа в босс (без боёв): незавершённый бой — complete, далее
## enter/complete каждого этажа; на боссе — enter и возврат (без complete).
func _walk_to_boss_enter(run: RunState) -> void:
	var guard := 0
	while not run.is_finished() and guard < 32:
		guard += 1
		if run.current_node_id != "":
			run.complete_node(run.current_node_id)
			continue
		var available := run.get_available_nodes()
		assert_false(available.is_empty(), "walk: нет доступных узлов")
		if available.is_empty():
			return
		run.enter_node(available[0])
		if str(run.get_current_node().get("tier", "")) == "boss":
			return


func _set_encounter(run: RunState, node_id: String, encounter_id: String) -> void:
	run.encounter_assignments[node_id] = encounter_id
	var node := run.get_node(node_id)
	if not node.is_empty():
		node["encounter_id"] = encounter_id


## Политика черновика: записывает карточки и берёт первую.
func _record_pick(hero: StringName, cards: Array) -> StringName:
	_captured_cards[str(hero)] = cards.duplicate()
	if cards.is_empty():
		return StringName("")
	return StringName(str(cards[0]))


func _find_move(moves: Array, from_sq: int, to_sq: int, promotion: StringName = &"", ability: StringName = &"") -> Move:
	for m in moves:
		if m.from == from_sq and m.to == to_sq and m.promotion == promotion and m.ability_id == ability:
			return m
	return null


func _apply(state: GameState, from_sq: int, to_sq: int, promotion: StringName = &"", ability: StringName = &"") -> Dictionary:
	var moves := Rules.get_legal_moves(state)
	var move := _find_move(moves, from_sq, to_sq, promotion, ability)
	assert_not_null(move, "ход %d->%d (promo=%s ability=%s) не найден" % [from_sq, to_sq, str(promotion), str(ability)])
	if move == null:
		return {"state": state, "events": []}
	return Rules.apply_move(state, move, {"process_progression": true})


func _read_file_if_exists(path: String) -> String:
	if not FileAccess.file_exists(path):
		return "<missing>"
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return "<unreadable>"
	var text := file.get_as_text()
	file.close()
	return text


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