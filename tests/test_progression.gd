# tests/test_progression.gd
# Тесты прогрессии (SPECIFICATION.md, 5.1–5.3, 7.1–7.3, 13.5, 14.1; задача M3B):
# XpSystem (пороги уровней, начисление XP за взятие/победу, cap 30, очередь
# черновиков, порядок героев) + DraftService (кандидаты 3/2/1, детерминизм сидов,
# расширение по подвигу, resolve_pick: выбор/пропуск/очередь, будущие превращения).
# Группа: progression (фильтр --filter=test_progression).
# XpSystem/DraftService — чистые сервисы; unlocked_ids передаются параметром
# (Profile.create_default — без файлов). Файлы — user://test_progression_* (уборка).
extends "res://tests/assertions.gd"

const C := preload("res://core/rules/constants.gd")

var _content: Dictionary = {}
## Node-экземпляры, созданные тестами (освобождаются в _teardown: Node не
## RefCounted — без free() утечка ObjectDB при выходе).
var _created: Array = []


# ============================================================================
# Хелперы
# ============================================================================

## Реальный контент (загружается один раз на файл теста).
func _real_content() -> Dictionary:
	if _content.is_empty():
		var db: Variant = load("res://autoload/ContentDB.gd").new()
		_created.append(db)
		assert_true(db.load_all(), "load_all() реальных данных: %s" % str(db.load_errors))
		_content = db.get_content()
	return _content


## Хук раннера (после всех тестов файла): освободить Node-экземпляры и
## временные файлы.
func _teardown() -> void:
	for instance in _created:
		if is_instance_valid(instance):
			instance.free()
	_created.clear()
	_sweep_test_files()


## Удалить все временные файлы user://test_progression_* (включая .tmp).
func _sweep_test_files() -> void:
	var dir := DirAccess.open("user://")
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not dir.current_is_dir() and entry.begins_with("test_progression_"):
			dir.remove(entry)
		entry = dir.get_next()
	dir.list_dir_end()


func _cleanup_file(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


func _find_move(moves: Array[Move], from_sq: int, to_sq: int, promotion: StringName = &"", ability: StringName = &"") -> Move:
	for m in moves:
		if m.from == from_sq and m.to == to_sq and m.promotion == promotion and m.ability_id == ability:
			return m
	return null


func _apply(state: GameState, from_sq: int, to_sq: int, promotion: StringName = &"", ability: StringName = &"", options: Dictionary = {}) -> Dictionary:
	var moves := Rules.get_legal_moves(state)
	var move := _find_move(moves, from_sq, to_sq, promotion, ability)
	assert_not_null(move, "ход %d->%d (ability=%s, promo=%s) не найден среди легальных" % [from_sq, to_sq, str(ability), str(promotion)])
	if move == null:
		return {"state": state, "events": []}
	return Rules.apply_move(state, move, options)


func _event_types(events: Array) -> Array[StringName]:
	var types: Array[StringName] = []
	for e in events:
		types.append(StringName(str(e.get("type", ""))))
	return types


## Количество событий данного типа в массиве.
func _count_events(types: Array, type: StringName) -> int:
	var n := 0
	for t in types:
		if StringName(str(t)) == type:
			n += 1
	return n


## Первое событие данного типа (Dictionary) или {} если нет.
func _find_event(events: Array, type: StringName) -> Dictionary:
	for e in events:
		if e is Dictionary and StringName(str((e as Dictionary).get("type", ""))) == type:
			return e
	return {}


# ============================================================================
# XpSystem: уровни и начисление XP
# ============================================================================

## Пороги уровней 0/6/16/30 (5.1): уровень = максимальный порог <= XP.
func test_level_for_xp_thresholds() -> void:
	assert_eq(XpSystem.level_for_xp(0), 1, "XP 0 -> уровень 1")
	assert_eq(XpSystem.level_for_xp(5), 1, "XP 5 -> уровень 1")
	assert_eq(XpSystem.level_for_xp(6), 2, "XP 6 -> уровень 2")
	assert_eq(XpSystem.level_for_xp(15), 2, "XP 15 -> уровень 2")
	assert_eq(XpSystem.level_for_xp(16), 3, "XP 16 -> уровень 3")
	assert_eq(XpSystem.level_for_xp(29), 3, "XP 29 -> уровень 3")
	assert_eq(XpSystem.level_for_xp(30), 4, "XP 30 -> уровень 4")
	assert_eq(XpSystem.level_for_xp(100), 4, "XP 100 -> уровень 4 (cap)")


## Базовый XP за взятие (5.2/16.5): пешка 2, конь/слон 3, ладья 5, ферзь 8, король 0.
func test_base_capture_xp_values() -> void:
	assert_eq(Rules.base_capture_xp(&"pawn"), 2, "базовый XP пешки")
	assert_eq(Rules.base_capture_xp(&"knight"), 3, "базовый XP коня")
	assert_eq(Rules.base_capture_xp(&"bishop"), 3, "базовый XP слона")
	assert_eq(Rules.base_capture_xp(&"rook"), 5, "базовый XP ладьи")
	assert_eq(Rules.base_capture_xp(&"queen"), 8, "базовый XP ферзя")
	assert_eq(Rules.base_capture_xp(&"king"), 0, "базовый XP короля (завершение стадии)")


## Два уровня за одно начисление (+16 с 0): level 3, ДВЕ записи очереди по
## возрастанию (5.3); события XpGained (1) + DraftOpened (2).
func test_add_xp_two_levels_two_drafts() -> void:
	var state := GameState.from_standard()
	var events: Array = []
	var result = XpSystem.add_xp(state, &"king", 16, events)
	assert_eq(result["gained"], 16, "gained = 16")
	assert_eq(result["new_level"], 3, "новый уровень 3")
	assert_eq(result["drafted"], 2, "два черновика")
	assert_eq(int(state.heroes[&"king"]["xp"]), 16, "XP не обнуляется при повышении")
	assert_eq(int(state.heroes[&"king"]["level"]), 3, "уровень 3")
	assert_eq(state.pending_drafts.size(), 2, "две записи очереди")
	assert_eq(str(state.pending_drafts[0]["hero"]), "king", "первая запись: king")
	assert_eq(int(state.pending_drafts[0]["level"]), 2, "первая запись: уровень 2 (по возрастанию)")
	assert_eq(str(state.pending_drafts[1]["hero"]), "king", "вторая запись: king")
	assert_eq(int(state.pending_drafts[1]["level"]), 3, "вторая запись: уровень 3")
	var types := _event_types(events)
	assert_eq(_count_events(types, GameEvents.XP_GAINED), 1, "одно событие XpGained")
	assert_eq(_count_events(types, GameEvents.DRAFT_OPENED), 2, "два события DraftOpened")


## Cap XP (5.1): сверх 30 не накапливается («МАКС»); 28 + 10 -> 30 (gained 2).
func test_add_xp_caps_at_max() -> void:
	var state := GameState.from_standard()
	var events: Array = []
	XpSystem.add_xp(state, &"king", 28, events)
	assert_eq(int(state.heroes[&"king"]["xp"]), 28, "XP 28")
	assert_eq(int(state.heroes[&"king"]["level"]), 3, "уровень 3")
	var result = XpSystem.add_xp(state, &"king", 10, events)
	assert_eq(result["gained"], 2, "gained ограничен cap (28+10 -> 30)")
	assert_eq(int(state.heroes[&"king"]["xp"]), XpSystem.MAX_XP, "XP = 30 (cap)")
	assert_eq(int(state.heroes[&"king"]["level"]), 4, "уровень 4")
	assert_eq(result["drafted"], 1, "один черновик (уровень 4)")


## amount <= 0 — no-op: запись героя НЕ создаётся (5.3).
func test_add_xp_non_positive_noop() -> void:
	var state := GameState.from_standard()
	var events: Array = []
	var result = XpSystem.add_xp(state, &"king", 0, events)
	assert_eq(result["gained"], 0, "gained = 0")
	assert_false(state.heroes.has(&"king"), "запись героя не создаётся при amount 0")
	assert_true(events.is_empty(), "нет событий при amount 0")
	var result2 = XpSystem.add_xp(state, &"queen", -5, events)
	assert_eq(result2["gained"], 0, "отрицательный amount — no-op")
	assert_false(state.heroes.has(&"queen"), "запись queen не создаётся")


## Порядок героев (5.2): award_victory начисляет в HERO_ORDER; каждый герой
## получает clear_xp + 1 за выживание; очередь детерминирована.
func test_award_victory_hero_order() -> void:
	var state := GameState.from_standard()
	var events: Array = []
	for hero: StringName in [&"king", &"queen", &"rook", &"bishop", &"knight", &"pawn"]:
		XpSystem.add_xp(state, hero, 5, events)
	# Все level 1 (5 < 6). Победа: clear_xp=1 + выживание (+1, все фигуры живы).
	XpSystem.award_victory(state, {"clear_xp": 1, "xp_bonus": 0, "is_final_stage": true}, events)
	for hero: StringName in XpSystem.HERO_ORDER:
		assert_eq(int(state.heroes[hero]["xp"]), 7, "герой %s: 5 + 1 + 1 = 7" % str(hero))
		assert_eq(int(state.heroes[hero]["level"]), 2, "герой %s: уровень 2" % str(hero))
	assert_eq(state.pending_drafts.size(), 6, "по одному черновику на героя")
	for i in XpSystem.HERO_ORDER.size():
		assert_eq(str(state.pending_drafts[i]["hero"]), str(XpSystem.HERO_ORDER[i]),
			"очередь в порядке HERO_ORDER (%d)" % i)
		assert_eq(int(state.pending_drafts[i]["level"]), 2, "запись %d: уровень 2" % i)


## Победа без бонуса встречи (clear_xp=3, xp_bonus=0): всем по 4 (3 + выживание),
## уровень 1 (4 < 6) — черновиков нет.
func test_award_victory_clear_xp_only() -> void:
	var state := GameState.from_standard()
	var events: Array = []
	XpSystem.award_victory(state, {"clear_xp": 3, "xp_bonus": 0, "is_final_stage": true}, events)
	for hero: StringName in XpSystem.HERO_ORDER:
		assert_eq(int(state.heroes[hero]["xp"]), 4, "герой %s: 3 + 1 выживание" % str(hero))
		assert_eq(int(state.heroes[hero]["level"]), 1, "герой %s: уровень 1" % str(hero))
	assert_true(state.pending_drafts.is_empty(), "нет черновиков (уровень 1)")


## Элита (clear_xp=3, xp_bonus=2): всем 6 (3 + 1 + 2), уровень 2; xp_bonus только
## при is_final_stage (14.1).
func test_award_victory_elite_bonus() -> void:
	var state := GameState.from_standard()
	var events: Array = []
	XpSystem.award_victory(state, {"clear_xp": 3, "xp_bonus": 2, "is_final_stage": true}, events)
	for hero: StringName in XpSystem.HERO_ORDER:
		assert_eq(int(state.heroes[hero]["xp"]), 6, "герой %s: 3 + 1 + 2 = 6" % str(hero))
		assert_eq(int(state.heroes[hero]["level"]), 2, "герой %s: уровень 2" % str(hero))
	assert_eq(state.pending_drafts.size(), 6, "шесть черновиков (по одному на героя)")


## xp_bonus НЕ применяется к не-финальной стадии (is_final_stage=false).
func test_award_victory_xp_bonus_not_final_stage() -> void:
	var state := GameState.from_standard()
	var events: Array = []
	XpSystem.award_victory(state, {"clear_xp": 3, "xp_bonus": 5, "is_final_stage": false}, events)
	for hero: StringName in XpSystem.HERO_ORDER:
		assert_eq(int(state.heroes[hero]["xp"]), 4, "герой %s: 3 + 1 (без xp_bonus)" % str(hero))


## Бонус за выживание (5.2): +1 только героям, чья фигура на доске. Белые —
## только король и пешка -> king/pawn получают 4, остальные 3.
func test_award_victory_survival_bonus() -> void:
	var state := GameState.from_fen("4k3/8/8/8/8/8/6P1/4K3 w - - 0 1")
	var events: Array = []
	XpSystem.award_victory(state, {"clear_xp": 3, "xp_bonus": 0, "is_final_stage": true}, events)
	assert_eq(int(state.heroes[&"king"]["xp"]), 4, "king: 3 + 1 (выжил)")
	assert_eq(int(state.heroes[&"pawn"]["xp"]), 4, "pawn: 3 + 1 (выжила)")
	assert_eq(int(state.heroes[&"queen"]["xp"]), 3, "queen: 3 (не выжила)")
	assert_eq(int(state.heroes[&"rook"]["xp"]), 3, "rook: 3 (не выжила)")
	assert_eq(int(state.heroes[&"bishop"]["xp"]), 3, "bishop: 3 (не выжил)")
	assert_eq(int(state.heroes[&"knight"]["xp"]), 3, "knight: 3 (не выжил)")


# ============================================================================
# XpSystem: XP за взятие через apply_move (process_progression)
# ============================================================================

## Взятие белой фигурой: базовый XP герою берущей + событие XpGained; без
## повышения уровня черновиков нет (13.5 п.5).
func test_capture_xp_base() -> void:
	var state := GameState.from_fen("4k3/8/8/3p4/4P3/8/8/4K3 w - - 0 1")
	var result = _apply(state, 28, 35)  # e4xd5 (пешка берёт пешку).
	var new_state: GameState = result.state
	assert_true(new_state.heroes.has(&"pawn"), "запись pawn создана")
	assert_eq(int(new_state.heroes[&"pawn"]["xp"]), 2, "pawn: базовый XP 2")
	assert_eq(int(new_state.heroes[&"pawn"]["level"]), 1, "pawn: уровень 1")
	assert_true(new_state.pending_drafts.is_empty(), "нет черновиков (нет повышения)")
	var types := _event_types(result.events)
	assert_has(types, GameEvents.XP_GAINED, "событие XpGained")
	var ev := _find_event(result.events, GameEvents.XP_GAINED)
	assert_eq(str(ev.get("hero", "")), "pawn", "XpGained: hero pawn")
	assert_eq(int(ev.get("amount", 0)), 2, "XpGained: amount 2")


## Взятие с надбавкой способности (5.2): queen_harvest (+2 за пешку) + базовый
## XP пешки (2) = 4 ферзю.
func test_capture_xp_with_harvest() -> void:
	var state := GameState.from_fen("4k3/8/8/3p4/4Q3/8/8/4K3 w - - 0 1")
	state.set_hero_abilities(&"queen", [&"queen_harvest"])
	var result = _apply(state, 28, 35)  # Qxd5 (ферзь берёт пешку).
	var new_state: GameState = result.state
	assert_eq(int(new_state.heroes[&"queen"]["xp"]), 4, "queen: 2 (база) + 2 (жатва)")
	assert_eq(int(new_state.heroes[&"queen"]["level"]), 1, "queen: уровень 1")
	var ev := _find_event(result.events, GameEvents.XP_GAINED)
	assert_eq(str(ev.get("hero", "")), "queen", "XpGained: hero queen")
	assert_eq(int(ev.get("amount", 0)), 4, "XpGained: amount 4")


## process_progression=false (поиск AI/реплей): XP и черновики НЕ начисляются.
func test_no_progression_when_disabled() -> void:
	var state := GameState.from_fen("4k3/8/8/3p4/4P3/8/8/4K3 w - - 0 1")
	var result = _apply(state, 28, 35, &"", &"", {"process_progression": false})
	var new_state: GameState = result.state
	assert_true(new_state.heroes.is_empty(), "heroes пуст при process_progression=false")
	var types := _event_types(result.events)
	assert_false(types.has(GameEvents.XP_GAINED), "нет XpGained")
	assert_true(new_state.pending_drafts.is_empty(), "нет черновиков")


## XP превращённой пешки (5.2): герою НОВОГО типа (ферзь), а не пешки.
func test_promoted_pawn_capture_xp() -> void:
	var state := GameState.from_fen("3r2k1/4P3/8/8/8/8/8/4K3 w - - 0 1")
	var result = _apply(state, 52, 59, &"queen")  # e7xd8=Q (пешка берёт ладью).
	var new_state: GameState = result.state
	assert_eq(int(new_state.heroes[&"queen"]["xp"]), 5, "queen: базовый XP ладьи 5")
	assert_false(new_state.heroes.has(&"pawn"), "запись pawn НЕ создаётся ( XP ушёл ферзю)")
	var types := _event_types(result.events)
	assert_has(types, GameEvents.XP_GAINED, "событие XpGained")
	var ev := _find_event(result.events, GameEvents.XP_GAINED)
	assert_eq(str(ev.get("hero", "")), "queen", "XpGained: hero queen (новый тип)")


## Черновики СТАТЯТ в очередь, но НЕ разрешаются в apply_move (13.5 п.5):
## способность не добавляется автоматически (выбор — через DraftService).
func test_drafts_queued_not_resolved() -> void:
	var state := GameState.from_fen("4k3/8/8/3p4/4P3/8/8/4K3 w - - 0 1")
	var events: Array = []
	XpSystem.add_xp(state, &"pawn", 5, events)  # XP 5 (уровень 1).
	var result = _apply(state, 28, 35)  # e4xd5 (+2 -> XP 7, уровень 2).
	var new_state: GameState = result.state
	assert_eq(int(new_state.heroes[&"pawn"]["xp"]), 7, "pawn: 5 + 2 = 7")
	assert_eq(int(new_state.heroes[&"pawn"]["level"]), 2, "pawn: уровень 2")
	assert_eq(new_state.pending_drafts.size(), 1, "один черновик в очереди")
	assert_eq(str(new_state.pending_drafts[0]["hero"]), "pawn", "черновик: pawn")
	assert_eq(int(new_state.pending_drafts[0]["level"]), 2, "черновик: уровень 2")
	assert_true(new_state.heroes[&"pawn"]["abilities"].is_empty(),
		"abilities пусты (черновик не разрешён в apply_move)")


# ============================================================================
# DraftService: кандидаты, детерминизм, выбор
# ============================================================================

## Новый профиль (3 открытых на героя): черновики 3/2/1, при 0 кандидатов —
## пропуск без ошибки (5.3).
func test_new_profile_drafts_3_2_1_then_skip() -> void:
	var content := _real_content()
	var service = DraftService.new(content)
	var profile := Profile.create_default()
	var unlocked = profile.get_unlocked_for_hero(&"pawn", content)
	assert_eq(unlocked.size(), 3, "новый профиль: 3 открытых пешке")
	var state := GameState.from_standard()
	# Раунд 1: 3 кандидата -> 3 карточки (<= 3 -> все).
	var candidates = service.get_candidates(&"pawn", unlocked, [])
	assert_eq(candidates.size(), 3, "3 кандидата")
	var cards = DraftService.select_cards(candidates, 12345)
	assert_eq(cards.size(), 3, "3 карточки")
	# Раунд 2: после 1 выбора -> 2 кандидата -> 2 карточки.
	var taken: Array[StringName] = [cards[0]]
	var c2 = service.get_candidates(&"pawn", unlocked, taken)
	assert_eq(c2.size(), 2, "2 кандидата после выбора")
	var cards2 = DraftService.select_cards(c2, 12345)
	assert_eq(cards2.size(), 2, "2 карточки")
	# Раунд 3: после 2 выборов -> 1 кандидат -> 1 карточка.
	taken.append(cards2[0])
	var c3 = service.get_candidates(&"pawn", unlocked, taken)
	assert_eq(c3.size(), 1, "1 кандидат после двух выборов")
	var cards3 = DraftService.select_cards(c3, 12345)
	assert_eq(cards3.size(), 1, "1 карточка")
	# Раунд 4: 0 кандидатов -> пропуск (resolve_pick с пустым ability_id).
	taken.append(cards3[0])
	var c4 = service.get_candidates(&"pawn", unlocked, taken)
	assert_eq(c4.size(), 0, "0 кандидатов после трёх выборов")
	var result = service.resolve_pick(state, &"pawn", &"")
	assert_true(result["skipped"], "пропуск (skipped)")
	assert_false(result["picked"], "не выбрано (picked=false)")


## Кандидаты: никогда закрытые (unlocked) и взятые (taken); порядок — пул.
func test_candidates_never_closed_or_taken() -> void:
	var content := _real_content()
	var service = DraftService.new(content)
	var profile := Profile.create_default()
	var unlocked = profile.get_unlocked_for_hero(&"pawn", content)
	var pool = service.pool_for(&"pawn")
	assert_eq(pool.size(), 5, "пул пешки: 5 способностей")
	var candidates = service.get_candidates(&"pawn", unlocked, [])
	for id in candidates:
		assert_true(unlocked.has(id), "кандидат %s открыт" % str(id))
	# Закрытые способности не попадают.
	assert_false(candidates.has(&"pawn_bayonet"), "pawn_bayonet закрыт — не кандидат")
	assert_false(candidates.has(&"pawn_reform"), "pawn_reform закрыт — не кандидат")
	# Взятые не попадают.
	var taken: Array[StringName] = [&"pawn_forced_march"]
	var c2 = service.get_candidates(&"pawn", unlocked, taken)
	assert_false(c2.has(&"pawn_forced_march"), "взятая способность не кандидат")
	assert_eq(c2.size(), 2, "кандидатов стало 2")


## Детерминизм сидов (5.3): одинаковые параметры -> одинаковый сид; другие
## draft_counter/unlocked -> другие; signature не зависит от порядка.
func test_draft_seed_determinism() -> void:
	var unlocked: Array = [&"a", &"b"]
	var seed1 = DraftService.draft_seed(12345, "node", 0, 0, unlocked)
	var seed2 = DraftService.draft_seed(12345, "node", 0, 0, unlocked)
	assert_eq(seed1, seed2, "одинаковые параметры -> одинаковый сид")
	var seed3 = DraftService.draft_seed(12345, "node", 0, 1, unlocked)
	assert_ne(seed1, seed3, "другой draft_counter -> другой сид")
	var seed4 = DraftService.draft_seed(12345, "node", 0, 0, [&"a", &"b", &"c"])
	assert_ne(seed1, seed4, "другой unlocked -> другой сид")
	var sig1 = DraftService.signature_of_unlocked([&"b", &"a"])
	var sig2 = DraftService.signature_of_unlocked([&"a", &"b"])
	assert_eq(sig1, sig2, "signature не зависит от порядка ID")


## select_cards: > 3 кандидатов -> ровно 3, детерминированно по сиду.
func test_select_cards_determinism() -> void:
	var content := _real_content()
	var service = DraftService.new(content)
	var profile := Profile.create_default()
	var unlocked = profile.get_unlocked_for_hero(&"pawn", content)
	# Эмулируем полный профиль (все 5 открыты).
	var full_unlocked: Array = unlocked.duplicate()
	full_unlocked.append(&"pawn_bayonet")
	full_unlocked.append(&"pawn_reform")
	var candidates = service.get_candidates(&"pawn", full_unlocked, [])
	assert_eq(candidates.size(), 5, "5 кандидатов (все открыты)")
	var seed = DraftService.draft_seed(999, "node", 0, 0, full_unlocked)
	var cards1 = DraftService.select_cards(candidates, seed)
	var cards2 = DraftService.select_cards(candidates, seed)
	assert_eq(cards1, cards2, "одинаковый сид -> одинаковые карточки")
	assert_eq(cards1.size(), 3, "ровно 3 карточки из 5")


## Открытие по подвигу расширяет кандидатов (13.7): ach_first_capture ->
## pawn_bayonet появляется в пуле открытым.
func test_unlock_expansion_widens_candidates() -> void:
	var content := _real_content()
	var service = DraftService.new(content)
	var profile := Profile.create_default()
	var unlocked = profile.get_unlocked_for_hero(&"pawn", content)
	var before = service.get_candidates(&"pawn", unlocked, [])
	assert_false(before.has(&"pawn_bayonet"), "pawn_bayonet закрыт до подвига")
	profile.complete_achievement(&"ach_first_capture")  # награда: pawn_bayonet.
	var after_unlocked = profile.get_unlocked_for_hero(&"pawn", content)
	assert_eq(after_unlocked.size(), 4, "открыто стало 4 (3 + pawn_bayonet)")
	var after = service.get_candidates(&"pawn", after_unlocked, [])
	assert_eq(after.size(), 4, "кандидатов стало 4")
	assert_true(after.has(&"pawn_bayonet"), "pawn_bayonet — кандидат после подвига")


## resolve_pick: способность добавляется герою и ВСЕМ живым белым фигурам его
## типа (5.3; будущие превращения — через heroes[hero].abilities).
func test_resolve_pick_grants_to_all_pieces() -> void:
	var content := _real_content()
	var service = DraftService.new(content)
	var profile := Profile.create_default()
	var unlocked = profile.get_unlocked_for_hero(&"pawn", content)
	var candidates = service.get_candidates(&"pawn", unlocked, [])
	var pick = candidates[0]
	var state := GameState.from_standard()
	var result = service.resolve_pick(state, &"pawn", pick)
	assert_true(result["picked"], "выбор засчитан")
	assert_false(result["skipped"], "не пропуск")
	assert_true(state.heroes[&"pawn"]["abilities"].has(pick), "способность в hero.abilities")
	# Все 8 живых белых пешек получили способность.
	var pawns_with := 0
	for uid in state.pieces:
		var piece: PieceState = state.pieces[uid]
		if piece.color == C.WHITE and piece.alive and piece.type == C.TYPE_PAWN:
			if piece.abilities.has(pick):
				pawns_with += 1
	assert_eq(pawns_with, 8, "все 8 белых пешек получили способность")


## resolve_pick убирает запись героя из pending_drafts (очередь).
func test_resolve_pick_removes_queue_entry() -> void:
	var content := _real_content()
	var service = DraftService.new(content)
	var state := GameState.from_standard()
	state.pending_drafts.append({"hero": "pawn", "level": 2})
	var result = service.resolve_pick(state, &"pawn", &"pawn_bayonet")
	assert_true(result["picked"], "выбор засчитан")
	assert_true(result["removed_draft"], "запись удалена из очереди")
	assert_true(state.pending_drafts.is_empty(), "очередь пуста")
	assert_true(state.heroes[&"pawn"]["abilities"].has(&"pawn_bayonet"), "способность выдана")


## Пропуск (0 кандидатов / нет выбора): resolve_pick с пустым ability_id —
## skipped (не ошибка); запись из очереди удалена; событие DraftSkipped.
func test_resolve_pick_skips_empty() -> void:
	var content := _real_content()
	var service = DraftService.new(content)
	var state := GameState.from_standard()
	state.pending_drafts.append({"hero": "pawn", "level": 2})
	var result = service.resolve_pick(state, &"pawn", &"")
	assert_true(result["skipped"], "пропуск (skipped)")
	assert_false(result["picked"], "не выбрано")
	assert_true(result["removed_draft"], "запись удалена из очереди")
	assert_true(state.pending_drafts.is_empty(), "очередь пуста")
	var types: Array[StringName] = []
	for e in result["events"]:
		types.append(StringName(str(e.get("type", ""))))
	assert_has(types, GameEvents.DRAFT_SKIPPED, "событие DraftSkipped")


## Будущие превращения (5.3): способность выдаётся герою (не фигурам); после
## превращения пешки новый ферзь получает её через heroes[hero].abilities.
func test_future_promotion_gets_ability() -> void:
	var content := _real_content()
	var service = DraftService.new(content)
	var state := GameState.from_fen("3k4/4P3/8/8/8/8/8/4K3 w - - 0 1")
	# resolve_pick до хода: живых белых ферзей нет (только пешка e7 и король e1).
	var result = service.resolve_pick(state, &"queen", &"queen_knight_star")
	assert_true(result["picked"], "выбор засчитан")
	var live_queens := 0
	for uid in state.pieces:
		var piece: PieceState = state.pieces[uid]
		if piece.color == C.WHITE and piece.alive and piece.type == C.TYPE_QUEEN:
			live_queens += 1
	assert_eq(live_queens, 0, "живых белых ферзей до превращения нет")
	# Превращение e7xd8=Q: новый ферзь получает способность героя.
	var applied = _apply(state, 52, 59, &"queen")
	var new_state: GameState = applied.state
	var promoted = new_state.piece_at(59)
	assert_not_null(promoted, "фигура на d8 есть")
	if promoted == null:
		return
	assert_eq(promoted.type, C.TYPE_QUEEN, "фигура на d8 — ферзь")
	assert_true(promoted.abilities.has(&"queen_knight_star"),
		"превращённый ферзь получил способность героя (будущее превращение)")