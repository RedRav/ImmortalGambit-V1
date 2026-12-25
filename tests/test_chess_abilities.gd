# tests/test_chess_abilities.gd
# Тесты 30 способностей (SPECIFICATION.md, 15.3; задача M2): по ≥1 позитивному
# и ≥1 негативному/граничному тесту на способность + обязательные сценарии из
# 15.3 + интеграции (Феникс/Последний рубеж + мат, превращение, XP-суммы).
# Группа: abilities (фильтр --filter=chess_abilities).
extends "res://tests/assertions.gd"

const C := preload("res://core/rules/constants.gd")

# Пустые позиции с королями (индекс = ранг*8 + файл; a1=0 … h8=63).
const FEN_KINGS := "4k3/8/8/8/8/8/8/4K3 w - - 0 1"
const FEN_KINGS_WHITE_TO_MOVE := FEN_KINGS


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


func _has_move(moves: Array[Move], from_sq: int, to_sq: int, promotion: StringName = &"", ability: StringName = &"") -> bool:
	return _find_move(moves, from_sq, to_sq, promotion, ability) != null


func _count_ability_moves(moves: Array[Move], ability: StringName) -> int:
	var n := 0
	for m in moves:
		if m.ability_id == ability:
			n += 1
	return n


func _event_types(events: Array) -> Array[StringName]:
	var types: Array[StringName] = []
	for e in events:
		types.append(StringName(str(e.get("type", ""))))
	return types


func _piece_uid_at(state: GameState, sq: int) -> int:
	return int(state.board[sq])


## Сумма надбавок XP конкретному герою из массива XpAward.
func _sum_xp(awards: Array, hero: StringName) -> int:
	var total := 0
	for award in awards:
		if award.hero == hero:
			total += award.amount
	return total


## Все ли герои (6 типов) перечислены в awards с неотрицательными суммами.
func _has_xp_for(awards: Array, hero: StringName) -> bool:
	for award in awards:
		if award.hero == hero:
			return true
	return false


# ---------------------------------------------------------------------------
# Король: king_double_step
# ---------------------------------------------------------------------------

func test_king_double_step_moves_and_consumption() -> void:
	# Позитив: ход на 2 клетки доступен как спецход; после использования
	# обычные ходы короля остаются, а спецход исчезает (1/бой на фигуру).
	var state := GameState.from_fen(FEN_KINGS)
	state.set_hero_abilities(&"king", [&"king_double_step"])
	var moves := Rules.get_legal_moves(state)
	assert_true(_has_move(moves, 4, 20, &"", &"king_double_step"), "король e1: спецход на e3 доступен")
	assert_true(_has_move(moves, 4, 2, &"", &"king_double_step"), "король e1: спецход на c1 доступен")
	var result := _apply(state, 4, 20, &"", &"king_double_step")
	var new_state: GameState = result.state
	assert_eq(_piece_uid_at(new_state, 20), _piece_uid_at(state, 4), "король встал на e3")
	# Ход чёрных (иначе снова ходят белые и список ходов — чёрные).
	var black_result := _apply(new_state, 60, 52)
	# Счётчик списан: второй спецход недоступен; обычные ходы короля остаются.
	var after := Rules.get_legal_moves(black_result.state)
	assert_false(_has_move(after, 20, 36, &"", &"king_double_step"), "после использования спецход e3->e5 недоступен")
	assert_true(_has_move(after, 20, 28, &""), "после использования обычные ходы короля e3->e4 доступны")


func test_king_double_step_blocked_path() -> void:
	# Негатив: путь перекрыт (пешка на e2) — ход на e3 невозможен, но диагональ
	# c3 (путь через d2) доступна.
	var state := GameState.from_fen("4k3/8/8/8/8/8/4P3/4K3 w - - 0 1")
	state.set_hero_abilities(&"king", [&"king_double_step"])
	var moves := Rules.get_legal_moves(state)
	assert_false(_has_move(moves, 4, 20, &"", &"king_double_step"), "пешка на e2: ход на e3 заблокирован")
	assert_true(_has_move(moves, 4, 18, &"", &"king_double_step"), "путь через d2 свободен: ход на c3 доступен")


func test_king_double_step_attacked_square() -> void:
	# Негатив: клетка под боем — король под шахом ладьёй по e-линии; ход на e3
	# (остаётся на линии) запрещён, ход на c1 (сходит с линии) разрешён.
	var state := GameState.from_fen("4r3/8/8/8/8/8/8/k3K3 w - - 0 1")
	state.set_hero_abilities(&"king", [&"king_double_step"])
	var moves := Rules.get_legal_moves(state)
	assert_false(_has_move(moves, 4, 20, &"", &"king_double_step"), "e3 под боем ладьи: спецход запрещён")
	assert_true(_has_move(moves, 4, 2, &"", &"king_double_step"), "c1 вне линии ладьи: спецход разрешён")


# ---------------------------------------------------------------------------
# Король: king_knight_escort
# ---------------------------------------------------------------------------

func test_king_knight_escort() -> void:
	# Позитив: прыжок конём из e1 на f3/d3.
	var state := GameState.from_fen(FEN_KINGS)
	state.set_hero_abilities(&"king", [&"king_knight_escort"])
	var moves := Rules.get_legal_moves(state)
	assert_true(_has_move(moves, 4, 21, &"", &"king_knight_escort"), "конный эскорт e1->f3")
	assert_true(_has_move(moves, 4, 19, &"", &"king_knight_escort"), "конный эскорт e1->d3")
	# Негатив/граница: после использования второй прыжок недоступен.
	var result := _apply(state, 4, 21, &"", &"king_knight_escort")
	var black_result := _apply(result.state, 60, 52)
	var after := Rules.get_legal_moves(black_result.state)
	assert_false(_has_move(after, 21, 4, &"", &"king_knight_escort"), "после использования прыжок f3->e1 недоступен")
	# Обычные ходы короля остаются.
	assert_true(_has_move(after, 21, 20, &""), "обычный ход короля f3->e3 доступен")


# ---------------------------------------------------------------------------
# Король: king_swap
# ---------------------------------------------------------------------------

func test_king_swap_with_piece() -> void:
	# Позитив: обмен короля с конём на d3; после обмена король на d3, конь на e1.
	var state := GameState.from_fen("4k3/8/8/8/8/3N4/8/4K3 w - - 0 1")
	state.set_hero_abilities(&"king", [&"king_swap"])
	var king_uid := _piece_uid_at(state, 4)
	var knight_uid := _piece_uid_at(state, 19)
	var moves := Rules.get_legal_moves(state)
	assert_true(_has_move(moves, 4, 19, &"", &"king_swap"), "обмен короля с конём d2 доступен")
	var result := _apply(state, 4, 19, &"", &"king_swap")
	var new_state: GameState = result.state
	assert_eq(_piece_uid_at(new_state, 19), king_uid, "после обмена король на d3")
	assert_eq(_piece_uid_at(new_state, 4), knight_uid, "после обмена конь на e1")
	# События SpecialMove + SwapApplied.
	var types := _event_types(result.events)
	assert_has(types, GameEvents.SPECIAL_MOVE, "событие SpecialMove")
	assert_has(types, GameEvents.SWAP_APPLIED, "событие SwapApplied")
	# Негатив: второй обмен недоступен (1/бой).
	var after := Rules.get_legal_moves(new_state)
	assert_eq(_count_ability_moves(after, &"king_swap"), 0, "после использования обменов больше нет")


func test_king_swap_loses_castling() -> void:
	# 4.4: король покинул e1 — права рокировки теряются. Чёрных ладьи нет,
	# иначе a1 была бы под боем и обмен королём на a1 был бы illegален.
	var state := GameState.from_fen("4k3/8/8/8/8/8/8/R3K2R w KQ - 0 1")
	state.set_hero_abilities(&"king", [&"king_swap"])
	var moves := Rules.get_legal_moves(state)
	assert_true(_has_move(moves, 4, 0, &"", &"king_swap"), "обмен короля с ладьёй a1 доступен")
	var king_uid := _piece_uid_at(state, 4)
	var rook_uid := _piece_uid_at(state, 0)
	var result := _apply(state, 4, 0, &"", &"king_swap")
	assert_eq(int(result.state.castling) & (C.CASTLE_WHITE_KING | C.CASTLE_WHITE_QUEEN), 0, "белые потеряли права рокировки")
	# Король на a1, ладья (бывшая с a1) на e1.
	assert_eq(_piece_uid_at(result.state, 0), king_uid, "король на a1")
	assert_eq(_piece_uid_at(result.state, 4), rook_uid, "ладья на e1")


func test_king_swap_not_with_king_or_enemy() -> void:
	# Негатив: нельзя меняться с врагом; с королём — некем (король один).
	var state := GameState.from_fen("4k3/8/8/8/8/3N4/2p5/4K3 w - - 0 1")
	state.set_hero_abilities(&"king", [&"king_swap"])
	var moves := Rules.get_legal_moves(state)
	# Конь d2 (19) — единственная своя не-королевская фигура; обмен только с ней.
	assert_eq(_count_ability_moves(moves, &"king_swap"), 1, "обмен только с конём (не с врагом/королём)")
	assert_true(_has_move(moves, 4, 19, &"", &"king_swap"), "цель обмена — конь d3")


# ---------------------------------------------------------------------------
# Король: king_royal_decree (XP-пассив)
# ---------------------------------------------------------------------------

func test_king_royal_decree() -> void:
	# Позитив: король берёт пешку — король +2, остальные 5 героев +1.
	var state := GameState.from_fen("4k3/8/8/8/8/8/3p4/4K3 w - - 0 1")
	state.set_hero_abilities(&"king", [&"king_royal_decree"])
	var moves := Rules.get_legal_moves(state)
	var capture := _find_move(moves, 4, 11)  # Ke1xd2 (d2 = 11).
	assert_not_null(capture, "король берёт пешку d2")
	if capture == null:
		return
	var awards := Rules.capture_xp_awards(state, capture)
	assert_eq(_sum_xp(awards, &"king"), 2, "королевский указ: король +2")
	for hero: StringName in [&"queen", &"rook", &"bishop", &"knight", &"pawn"]:
		assert_eq(_sum_xp(awards, hero), 1, "королевский указ: %s +1" % str(hero))


func test_king_royal_decree_not_king_capture() -> void:
	# Негатив: без указа надбавок нет (даже если король берёт).
	var state := GameState.from_fen("4k3/8/8/8/8/8/3p4/4K3 w - - 0 1")
	var moves := Rules.get_legal_moves(state)
	var capture := _find_move(moves, 4, 11)
	assert_not_null(capture, "король берёт пешку d2")
	if capture == null:
		return
	var awards := Rules.capture_xp_awards(state, capture)
	assert_eq(_sum_xp(awards, &"king"), 0, "без указа король не получает +2")
	assert_eq(awards.size(), 0, "без способностей надбавок нет")

# ---------------------------------------------------------------------------
# Король: king_last_stand (триггер)
# ---------------------------------------------------------------------------

## Мат снимается: чёрные Qd8-d1#, белый король h1 под шахом единственного
## атакующего (ферзь по 1-й горизонтали). Последний рубеж снимает ферзь —
## Kg1 становится доступным, исход ONGOING.
func test_king_last_stand_lifts_mate() -> void:
	var state := GameState.from_fen("k2q4/8/8/8/8/8/6PP/7K b - - 0 1")
	state.set_hero_abilities(&"king", [&"king_last_stand"])
	var queen_uid := _piece_uid_at(state, 59)
	var result := _apply(state, 59, 3)  # Qd8-d1#
	var new_state: GameState = result.state
	var types := _event_types(result.events)
	assert_has(types, GameEvents.LAST_STAND_TRIGGERED, "событие LastStandTriggered")
	assert_eq(_piece_uid_at(new_state, 3), -1, "ферзь-атакующий снят с d1")
	assert_eq(int(new_state.side_to_move), C.WHITE, "белые ходят (мат снят)")
	assert_eq(int(new_state.status), C.STATUS_ONGOING, "исход ONGOING (мат не снят не полностью)")
	# Счётчик израсходован.
	assert_false(AbilitySystem.is_counter_available(new_state, C.WHITE, &"king_last_stand"), "счётчик Last Stand израсходован")
	# Фигуры-цели не тронуты: ферзь чёрных мёртв, белые пешки на месте.
	assert_false(new_state.pieces[queen_uid].alive, "взятый ферзь мёртв")
	assert_true(_piece_uid_at(new_state, 14) != -1, "пешка g2 на месте")


## Мат не снимается (пат после снятия): Qa5-a1#. После снятия ферзя у белых
## остаётся один король: g1/h2 держит Nf3, g2 держит Bh3, шаха нет => пат.
func test_king_last_stand_mate_stands_as_stalemate() -> void:
	var state := GameState.from_fen("k7/8/8/q7/8/5n1b/8/7K b - - 0 1")
	state.set_hero_abilities(&"king", [&"king_last_stand"])
	var knight_uid := _piece_uid_at(state, 21)
	var bishop_uid := _piece_uid_at(state, 23)
	var result := _apply(state, 32, 0)  # Qa5-a1#
	var new_state: GameState = result.state
	var types := _event_types(result.events)
	assert_has(types, GameEvents.LAST_STAND_TRIGGERED, "LastStandTriggered сработал")
	assert_eq(_piece_uid_at(new_state, 0), -1, "ферзь a1 снят")
	assert_eq(_piece_uid_at(new_state, 21), knight_uid, "конь f3 (не атакующий h1) остался")
	assert_eq(_piece_uid_at(new_state, 23), bishop_uid, "слон h3 (не атакующий h1) остался")
	assert_eq(int(new_state.status), C.STATUS_BLACK_WON, "белые проиграли")
	assert_eq(new_state.end_reason, C.END_REASON_STALEMATE, "пат после снятия атакующих")


## Без способности мат стоит: тот же Qd8-d1#, но Последний рубеж не выдан.
func test_king_last_stand_not_available() -> void:
	var state := GameState.from_fen("k2q4/8/8/8/8/8/6PP/7K b - - 0 1")
	var result := _apply(state, 59, 3)
	var types := _event_types(result.events)
	assert_false(types.has(GameEvents.LAST_STAND_TRIGGERED), "без способности LastStandTriggered нет")
	assert_eq(int(result.state.status), C.STATUS_BLACK_WON, "мат стоит — белые проиграли")
	assert_eq(result.state.end_reason, C.END_REASON_CHECKMATE, "checkmate")


## process_triggers = false — триггер не срабатывает (поиск AI/реплей).
func test_king_last_stand_process_triggers_false() -> void:
	var state := GameState.from_fen("k2q4/8/8/8/8/8/6PP/7K b - - 0 1")
	state.set_hero_abilities(&"king", [&"king_last_stand"])
	var result := _apply(state, 59, 3, &"", &"", {"process_triggers": false})
	var types := _event_types(result.events)
	assert_false(types.has(GameEvents.LAST_STAND_TRIGGERED), "process_triggers=false: триггера нет")
	assert_eq(int(result.state.status), C.STATUS_BLACK_WON, "мат стоит")
	assert_true(AbilitySystem.is_counter_available(result.state, C.WHITE, &"king_last_stand"), "счётчик не потрачен")


## Снятие ладьи с h8 лишает чёрных права короткой рокировки (4.4):
## hxg6 — вскрытый шах ладьёй h8 на короля h1 (единственный атакующий);
## после снятия ладьи у белых нет ходов и нет шаха => пат (чёрные побеждают).
func test_king_last_stand_removes_rook_castling_right() -> void:
	var state := GameState.from_fen("4k2r/7p/6P1/6P1/8/6q1/8/7K b k - 0 1")
	state.set_hero_abilities(&"king", [&"king_last_stand"])
	assert_eq(int(state.castling) & C.CASTLE_BLACK_KING, C.CASTLE_BLACK_KING, "до: право k есть")
	# Чёрные hxg6: шах Rh8 (h-линия открыта) — мат (Qg3 держит g1/g2/h2).
	var result := _apply(state, 55, 46)  # hxg6+
	var new_state: GameState = result.state
	var types := _event_types(result.events)
	assert_has(types, GameEvents.LAST_STAND_TRIGGERED, "LastStandTriggered")
	assert_eq(_piece_uid_at(new_state, 63), -1, "ладья h8 снята")
	assert_eq(int(new_state.castling) & C.CASTLE_BLACK_KING, 0, "чёрные потеряли право k")
	var queen_uid := _piece_uid_at(state, 22)
	assert_eq(_piece_uid_at(new_state, 22), queen_uid, "ферзь g3 (не атакующий h1) остался")
	assert_eq(int(new_state.status), C.STATUS_BLACK_WON, "белые проиграли")
	assert_eq(new_state.end_reason, C.END_REASON_STALEMATE, "пат после снятия ладьи")


# ---------------------------------------------------------------------------
# Ферзь: queen_knight_star
# ---------------------------------------------------------------------------

func test_queen_knight_star() -> void:
	var state := GameState.from_fen("4k3/8/8/8/3Q4/8/8/4K3 w - - 0 1")
	state.set_hero_abilities(&"queen", [&"queen_knight_star"])
	var moves := Rules.get_legal_moves(state)
	# Ферзь d4 (27): прыжки конём, в т.ч. на f3 (21).
	assert_true(_has_move(moves, 27, 21, &"", &"queen_knight_star"), "звезда: ферзь d4->f3")
	assert_true(_has_move(moves, 27, 37, &"", &"queen_knight_star"), "звезда: ферзь d4->f5")
	var result := _apply(state, 27, 21, &"", &"queen_knight_star")
	var black_result := _apply(result.state, 60, 52)
	var after := Rules.get_legal_moves(black_result.state)
	assert_false(_has_move(after, 21, 36, &"", &"queen_knight_star"), "после использования звезда недоступна")
	assert_true(_has_move(after, 21, 20, &""), "обычные ходы ферзя остаются")


# ---------------------------------------------------------------------------
# Ферзь: queen_harvest (XP-пассив)
# ---------------------------------------------------------------------------

func test_queen_harvest_pawn() -> void:
	# Ферзь берёт пешку: +2.
	var state := GameState.from_fen("4k3/8/8/3p4/8/3Q4/8/4K3 w - - 0 1")
	state.set_hero_abilities(&"queen", [&"queen_harvest"])
	var moves := Rules.get_legal_moves(state)
	var capture := _find_move(moves, 19, 35)  # Qxd5
	assert_not_null(capture, "ферзь берёт пешку d5")
	if capture == null:
		return
	var awards := Rules.capture_xp_awards(state, capture)
	assert_eq(_sum_xp(awards, &"queen"), 2, "жатва: ферзь берёт пешку — +2")


func test_queen_harvest_rook_or_queen() -> void:
	# Ферзь берёт ладью: +3 вместо +2.
	var state := GameState.from_fen("4k3/8/8/3r4/8/3Q4/8/4K3 w - - 0 1")
	state.set_hero_abilities(&"queen", [&"queen_harvest"])
	var moves := Rules.get_legal_moves(state)
	var capture := _find_move(moves, 19, 35)  # Qxd5 (ладья)
	assert_not_null(capture, "ферзь берёт ладью d5")
	if capture == null:
		return
	var awards := Rules.capture_xp_awards(state, capture)
	assert_eq(_sum_xp(awards, &"queen"), 3, "жатва: ладья/ферзь — +3")


func test_queen_harvest_not_queen() -> void:
	# Негатив: не ферзь берёт — жатва не срабатывает.
	var state := GameState.from_fen("4k3/8/8/3p4/8/3Q4/8/4K3 w - - 0 1")
	var moves := Rules.get_legal_moves(state)
	var capture := _find_move(moves, 19, 35)
	if capture == null:
		return
	var awards := Rules.capture_xp_awards(state, capture)
	assert_eq(_sum_xp(awards, &"queen"), 0, "без жатвы надбавок ферзю нет")


# ---------------------------------------------------------------------------
# Ферзь: queen_inspiration (XP-пассив)
# ---------------------------------------------------------------------------

func test_queen_inspiration() -> void:
	# Ферзь берёт: все ОСТАЛЬНЫЕ герои +1 (сам ферзь — нет).
	var state := GameState.from_fen("4k3/8/8/3p4/8/3Q4/8/4K3 w - - 0 1")
	state.set_hero_abilities(&"queen", [&"queen_inspiration"])
	var moves := Rules.get_legal_moves(state)
	var capture := _find_move(moves, 19, 35)
	assert_not_null(capture, "ферзь берёт пешку d5")
	if capture == null:
		return
	var awards := Rules.capture_xp_awards(state, capture)
	assert_eq(_sum_xp(awards, &"queen"), 0, "вдохновение: ферзь не получает")
	for hero: StringName in [&"king", &"rook", &"bishop", &"knight", &"pawn"]:
		assert_eq(_sum_xp(awards, hero), 1, "вдохновение: %s +1" % str(hero))


# ---------------------------------------------------------------------------
# Ферзь: queen_mirror_swap
# ---------------------------------------------------------------------------

func test_queen_mirror_swap_with_king() -> void:
	# Зеркальный обмен меняется даже с королём (в отличие от king_swap).
	var state := GameState.from_fen("4k3/8/8/8/8/8/4Q3/4K3 w - - 0 1")
	state.set_hero_abilities(&"queen", [&"queen_mirror_swap"])
	var king_uid := _piece_uid_at(state, 4)
	var queen_uid := _piece_uid_at(state, 12)
	var moves := Rules.get_legal_moves(state)
	assert_true(_has_move(moves, 12, 4, &"", &"queen_mirror_swap"), "зеркальный обмен ферзя с королём e1")
	var result := _apply(state, 12, 4, &"", &"queen_mirror_swap")
	assert_eq(_piece_uid_at(result.state, 4), queen_uid, "ферзь на e1")
	assert_eq(_piece_uid_at(result.state, 12), king_uid, "король на e2")


func test_queen_mirror_swap_consumed() -> void:
	# Негатив: после использования обмен недоступен.
	var state := GameState.from_fen("4k3/8/8/8/8/8/4Q3/4K3 w - - 0 1")
	state.set_hero_abilities(&"queen", [&"queen_mirror_swap"])
	var result := _apply(state, 12, 4, &"", &"queen_mirror_swap")
	var black_result := _apply(result.state, 60, 52)
	var after := Rules.get_legal_moves(black_result.state)
	assert_eq(_count_ability_moves(after, &"queen_mirror_swap"), 0, "после использования обменов нет")


# ---------------------------------------------------------------------------
# Ферзь: queen_phoenix (триггер)
# ---------------------------------------------------------------------------

## Позитив: чёрные берут белого ферзя — Феникс arm-ится и сразу возвращает
## ферзя на первую свободную клетку 1-й горизонтали (d1). uid/способности/
## счётчики сохраняются; side-счётчик израсходован; флаги сброшены.
func test_queen_phoenix_returns_to_d1() -> void:
	var state := GameState.from_fen("3rk3/8/8/8/3Q4/8/8/4K3 b - - 0 1")
	state.set_hero_abilities(&"queen", [&"queen_phoenix"])
	var queen_uid := _piece_uid_at(state, 27)
	var result := _apply(state, 59, 27)  # Rd8xd4
	var new_state: GameState = result.state
	var types := _event_types(result.events)
	assert_has(types, GameEvents.PIECE_CAPTURED, "ферзь взят")
	assert_has(types, GameEvents.PHOENIX_ARMED, "PhoenixArmed")
	assert_has(types, GameEvents.PHOENIX_RETURNED, "PhoenixReturned")
	assert_eq(_piece_uid_at(new_state, 3), queen_uid, "ферзь вернулся на d1")
	assert_true(new_state.pieces[queen_uid].alive, "ферзь снова жив")
	assert_true(new_state.pieces[queen_uid].abilities.has(&"queen_phoenix"), "способности ферзя сохранены")
	assert_false(new_state.phoenix_pending, "phoenix_pending сброшен")
	assert_eq(new_state.phoenix_queen_uid, -1, "phoenix_queen_uid сброшен")
	assert_false(AbilitySystem.is_counter_available(new_state, C.WHITE, &"queen_phoenix"), "side-счётчик израсходован")


## Порядок d1->c1->e1: d1 занят (конь) — ферзь возвращается на c1.
func test_queen_phoenix_return_order_c1() -> void:
	var state := GameState.from_fen("3rk3/8/8/8/3Q4/8/8/3NK3 b - - 0 1")
	state.set_hero_abilities(&"queen", [&"queen_phoenix"])
	var queen_uid := _piece_uid_at(state, 27)
	var knight_uid := _piece_uid_at(state, 3)
	var result := _apply(state, 59, 27)  # Rd8xd4
	var new_state: GameState = result.state
	assert_eq(_piece_uid_at(new_state, 2), queen_uid, "d1 занят — ферзь на c1")
	assert_eq(_piece_uid_at(new_state, 3), knight_uid, "конь d1 не тронут")


## Граница: все 8 клеток 1-й горизонтали заняты — ферзь не возвращается,
## флаг снят, но счётчик израсходован (arm уже случился), PHOENIX_RETURNED нет.
func test_queen_phoenix_no_free_square() -> void:
	var state := GameState.from_fen("3rk3/8/8/8/3Q4/8/8/RNBRKBNR b - - 0 1")
	state.set_hero_abilities(&"queen", [&"queen_phoenix"])
	var queen_uid := _piece_uid_at(state, 27)
	var d1_uid := _piece_uid_at(state, 3)
	var result := _apply(state, 59, 27)  # Rd8xd4
	var new_state: GameState = result.state
	var types := _event_types(result.events)
	assert_has(types, GameEvents.PHOENIX_ARMED, "PhoenixArmed есть")
	assert_false(types.has(GameEvents.PHOENIX_RETURNED), "нет свободных клеток — возврата нет")
	assert_eq(_piece_uid_at(new_state, 3), d1_uid, "d1 всё ещё своя ладья")
	assert_false(new_state.pieces[queen_uid].alive, "ферзь остаётся мёртвым")
	assert_false(new_state.phoenix_pending, "флаг снят")
	assert_false(AbilitySystem.is_counter_available(new_state, C.WHITE, &"queen_phoenix"), "счётчик израсходован")


## Интеграция: мат снимается. Чёрные Qd8xd1# (белый ферзь взят), Феникс
## возвращает ферзя на c1 (d1 занят чёрным ферзём) — Qc1xd1 снимает шах.
func test_queen_phoenix_lifts_mate() -> void:
	var state := GameState.from_fen("3qk3/8/8/8/8/8/6PP/3Q3K b - - 0 1")
	state.set_hero_abilities(&"queen", [&"queen_phoenix"])
	var queen_uid := _piece_uid_at(state, 3)
	var result := _apply(state, 59, 3)  # Qd8xd1#
	var new_state: GameState = result.state
	var types := _event_types(result.events)
	assert_has(types, GameEvents.PHOENIX_ARMED, "PhoenixArmed")
	assert_has(types, GameEvents.PHOENIX_RETURNED, "PhoenixReturned")
	assert_eq(_piece_uid_at(new_state, 2), queen_uid, "ферзь на c1 (d1 занят)")
	assert_eq(int(new_state.status), C.STATUS_ONGOING, "мат снят — игра продолжается")
	# Единственный спасение-ход: Qc1xd1.
	var moves := Rules.get_legal_moves(new_state)
	assert_true(_has_move(moves, 2, 3), "Qc1xd1 доступен")


## Без Феникса тот же Qd8xd1 — стойкий мат (контроль).
func test_queen_phoenix_mate_without_phoenix() -> void:
	var state := GameState.from_fen("3qk3/8/8/8/8/8/6PP/3Q3K b - - 0 1")
	var result := _apply(state, 59, 3)  # Qd8xd1#
	var types := _event_types(result.events)
	assert_false(types.has(GameEvents.PHOENIX_ARMED), "без способности arm нет")
	assert_eq(int(result.state.status), C.STATUS_BLACK_WON, "мат стоит")
	assert_eq(result.state.end_reason, C.END_REASON_CHECKMATE, "checkmate")


## process_triggers = false — Феникс не arm-ится, мат стоит, счётчик цел.
func test_queen_phoenix_process_triggers_false() -> void:
	var state := GameState.from_fen("3qk3/8/8/8/8/8/6PP/3Q3K b - - 0 1")
	state.set_hero_abilities(&"queen", [&"queen_phoenix"])
	var result := _apply(state, 59, 3, &"", &"", {"process_triggers": false})
	var types := _event_types(result.events)
	assert_false(types.has(GameEvents.PHOENIX_ARMED), "process_triggers=false: arm нет")
	assert_eq(int(result.state.status), C.STATUS_BLACK_WON, "мат стоит")
	assert_true(AbilitySystem.is_counter_available(result.state, C.WHITE, &"queen_phoenix"), "счётчик не потрачен")


## Счётчик израсходован: второй взятие белого ферзя НЕ arm-ится снова.
func test_queen_phoenix_counter_spent() -> void:
	var state := GameState.from_fen("3rk3/8/8/8/3Q4/8/8/4K3 b - - 0 1")
	state.set_hero_abilities(&"queen", [&"queen_phoenix"])
	var queen_uid := _piece_uid_at(state, 27)
	var rook_uid := _piece_uid_at(state, 59)
	# 1-е взятие: ферзь возвращается на d1.
	var r1 := _apply(state, 59, 27)  # Rd8xd4
	assert_eq(_piece_uid_at(r1.state, 3), queen_uid, "ферзь на d1 после 1-го возврата")
	# Белый ход королём.
	var r2 := _apply(r1.state, 4, 12)  # Ke1-e2
	# 2-е взятие ферзя: счётчик = 0 — повторного arm нет.
	var r3 := _apply(r2.state, 27, 3)  # Rd4xd1
	var types := _event_types(r3.events)
	assert_false(types.has(GameEvents.PHOENIX_ARMED), "повторного arm нет (счётчик = 0)")
	assert_eq(_piece_uid_at(r3.state, 3), rook_uid, "ладья заняла d1")
	assert_false(r3.state.pieces[queen_uid].alive, "ферзь не ожил (возврата нет)")


# ---------------------------------------------------------------------------
# Ладья: rook_ram (Пролом)
# ---------------------------------------------------------------------------

## Позитив: диагональные ходы на 1–2 клетки как спецход; после использования
## проломом недоступен (1/бой на фигуру).
func test_rook_ram_moves_and_consumption() -> void:
	var state := GameState.from_fen("4k3/8/8/8/8/3R4/8/4K3 w - - 0 1")
	state.set_hero_abilities(&"rook", [&"rook_ram"])
	var moves := Rules.get_legal_moves(state)
	# Ладья d3 (19): проломом на c4 (26) и b5 (33).
	assert_true(_has_move(moves, 19, 26, &"", &"rook_ram"), "проломом d3->c4")
	assert_true(_has_move(moves, 19, 33, &"", &"rook_ram"), "проломом d3->b5")
	var result := _apply(state, 19, 26, &"", &"rook_ram")
	var black_result := _apply(result.state, 60, 52)  # Ke8-e7
	var after := Rules.get_legal_moves(black_result.state)
	assert_eq(_count_ability_moves(after, &"rook_ram"), 0, "после использования проломома нет")
	# Обычные ходы ладьи остаются.
	assert_true(_has_move(after, 26, 27, &""), "обычный ход ладьи c4->d4 доступен")


## Граница: путь на 2-ю клетку перекрыт — взятие на 1-й диагонали есть,
## ход на 2-ю (за блокером) недоступен.
func test_rook_ram_blocked_path() -> void:
	var state := GameState.from_fen("4k3/8/8/8/4p3/3R4/8/4K3 w - - 0 1")
	state.set_hero_abilities(&"rook", [&"rook_ram"])
	var moves := Rules.get_legal_moves(state)
	# Ладья d3 (19): взятие пешки e4 (28) на 1-й диагонали.
	assert_true(_has_move(moves, 19, 28, &"", &"rook_ram"), "проломом d3->e4 (взятие)")
	# f5 (37) — за блокером e4: путь перекрыт.
	assert_false(_has_move(moves, 19, 37, &"", &"rook_ram"), "проломом d3->f5 заблокирован пешкой e4")


# ---------------------------------------------------------------------------
# Ладья: rook_ghost_step (Тень башни)
# ---------------------------------------------------------------------------

## Позитив: перепрыгивание фигур по вертикали/горизонтали на ПУСТУЮ клетку;
## взятия нет (свою пешку не берём, сквозь своего короля проходим).
func test_rook_ghost_step_jump_no_capture() -> void:
	var state := GameState.from_fen("4k3/8/8/8/P7/8/8/R3K3 w - - 0 1")
	state.set_hero_abilities(&"rook", [&"rook_ghost_step"])
	var moves := Rules.get_legal_moves(state)
	# Ладья a1 (0): a5 (32) — за пешкой a4 (24), перепрыгивание.
	assert_true(_has_move(moves, 0, 32, &"", &"rook_ghost_step"), "тень a1->a5 (сквозь пешку a4)")
	# a4 (24) занята своей пешкой — взятия нет.
	assert_false(_has_move(moves, 0, 24, &"", &"rook_ghost_step"), "тень не берёт свою пешку a4")
	# h1 (7) — сквозь своего короля e1.
	assert_true(_has_move(moves, 0, 7, &"", &"rook_ghost_step"), "тень a1->h1 (сквозь короля e1)")


## Негатив: тень, уводящая ладью с линии шаха, оставляет короля под шахом —
## ход запрещён; тень вдоль линии (всё ещё блокирует) разрешена.
func test_rook_ghost_step_exposes_check() -> void:
	var state := GameState.from_fen("k3r3/8/8/8/4R3/8/8/4K3 w - - 0 1")
	state.set_hero_abilities(&"rook", [&"rook_ghost_step"])
	var moves := Rules.get_legal_moves(state)
	# Связка: ладья e4 (28) между Ke1 и Re8. Тень e4->e5 (36) — вдоль линии, ок.
	assert_true(_has_move(moves, 28, 36, &"", &"rook_ghost_step"), "тень e4->e5 (вдоль линии шаха)")
	# Тень e4->a4 (24) — уходит с e-линии, король под шахом -> запрещена.
	assert_false(_has_move(moves, 28, 24, &"", &"rook_ghost_step"), "тень e4->a4 раскрыла шах — запрещена")


## 4.4: тень, уводящая ладью с a1, лишает белых права длинной рокировки
## (право короткой сохраняется).
func test_rook_ghost_step_castling_rights() -> void:
	var state := GameState.from_fen("r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1")
	state.set_hero_abilities(&"rook", [&"rook_ghost_step"])
	var result := _apply(state, 0, 24, &"", &"rook_ghost_step")  # Ra1-a4
	assert_eq(int(result.state.castling) & C.CASTLE_WHITE_QUEEN, 0, "потеряно право Q (ладья ушла с a1)")
	assert_true(int(result.state.castling) & C.CASTLE_WHITE_KING != 0, "право K сохранено (ладья h1 на месте)")


## 13.4: тень клеток НЕ атакует (в отличие от обычных ходов ладьи до блокера).
func test_rook_ghost_step_not_attack() -> void:
	var state := GameState.from_fen("4k3/8/8/8/P7/8/8/R3K3 w - - 0 1")
	state.set_hero_abilities(&"rook", [&"rook_ghost_step"])
	# a3 (16) — ладья атакует обычным лучом (a2 пуст).
	assert_true(AttackMap.is_square_attacked(state, 16, C.WHITE), "a3 атакована ладьёй (обычный луч)")
	# a5 (32) — за пешкой a4: обычный луч закрыт, тень не атакует.
	assert_false(AttackMap.is_square_attacked(state, 32, C.WHITE), "a5 не атакована (тень не атакует)")


# ---------------------------------------------------------------------------
# Ладья: rook_bastion (Крепостная стена)
# ---------------------------------------------------------------------------

## Позитив: обмен со своей фигурой на той же горизонтали при свободном пути;
## события SpecialMove + SwapApplied; не взятие (нет PieceCaptured); 1/бой.
func test_rook_bastion_swap() -> void:
	var state := GameState.from_fen("4k3/8/8/8/8/8/8/R2NK3 w - - 0 1")
	state.set_hero_abilities(&"rook", [&"rook_bastion"])
	var rook_uid := _piece_uid_at(state, 0)
	var knight_uid := _piece_uid_at(state, 3)
	var moves := Rules.get_legal_moves(state)
	assert_true(_has_move(moves, 0, 3, &"", &"rook_bastion"), "обмен ладьи a1 с конём d1")
	var result := _apply(state, 0, 3, &"", &"rook_bastion")
	var new_state: GameState = result.state
	var types := _event_types(result.events)
	assert_has(types, GameEvents.SPECIAL_MOVE, "событие SpecialMove")
	assert_has(types, GameEvents.SWAP_APPLIED, "событие SwapApplied")
	assert_false(types.has(GameEvents.PIECE_CAPTURED), "обмен — не взятие")
	assert_eq(_piece_uid_at(new_state, 3), rook_uid, "ладья на d1")
	assert_eq(_piece_uid_at(new_state, 0), knight_uid, "конь на a1")
	var black_result := _apply(new_state, 60, 52)
	var after := Rules.get_legal_moves(black_result.state)
	assert_eq(_count_ability_moves(after, &"rook_bastion"), 0, "после использования обменов нет")


## Негатив: обмен только при свободном пути. Ладья a1, слон c1, конь d1:
## обмен с конём d1 заблокирован слоём c1; обмен со слоном c1 (путь b1 пуст) есть.
func test_rook_bastion_path_blocked() -> void:
	var state := GameState.from_fen("4k3/8/8/8/8/8/8/R1BNK3 w - - 0 1")
	state.set_hero_abilities(&"rook", [&"rook_bastion"])
	var moves := Rules.get_legal_moves(state)
	assert_true(_has_move(moves, 0, 2, &"", &"rook_bastion"), "обмен с слоном c1 (путь b1 пуст)")
	assert_false(_has_move(moves, 0, 3, &"", &"rook_bastion"), "обмен с конём d1 заблокирован слоном c1")


# ---------------------------------------------------------------------------
# Ладья: rook_siege (Осада, XP-пассив)
# ---------------------------------------------------------------------------

## +2 XP, если взятая фигура стояла на горизонтали 5–8 (rank_index >= 4).
func test_rook_siege_rank5_and_up() -> void:
	var state := GameState.from_fen("k7/8/8/4p3/8/8/8/K3R3 w - - 0 1")
	state.set_hero_abilities(&"rook", [&"rook_siege"])
	var moves := Rules.get_legal_moves(state)
	var capture := _find_move(moves, 4, 36)  # Re1xe5 (ранг 5)
	assert_not_null(capture, "ладья берёт пешку e5")
	if capture == null:
		return
	var awards := Rules.capture_xp_awards(state, capture)
	assert_eq(_sum_xp(awards, &"rook"), 2, "осада: взятие на горизонтали 5+ — +2")


## +1 XP, если взятая фигура на горизонтали 1–4 (rank_index < 4).
func test_rook_siege_rank4_and_below() -> void:
	var state := GameState.from_fen("k7/8/8/8/4p3/8/8/K3R3 w - - 0 1")
	state.set_hero_abilities(&"rook", [&"rook_siege"])
	var moves := Rules.get_legal_moves(state)
	var capture := _find_move(moves, 4, 28)  # Re1xe4 (ранг 4)
	assert_not_null(capture, "ладья берёт пешку e4")
	if capture == null:
		return
	var awards := Rules.capture_xp_awards(state, capture)
	assert_eq(_sum_xp(awards, &"rook"), 1, "осада: взятие на горизонтали 1–4 — +1")


# ---------------------------------------------------------------------------
# Ладья: rook_knight_bane (Гроза конницы, иммунитет)
# ---------------------------------------------------------------------------

## Вражеский конь не может брать ладью с Groza конницы; другие фигуры могут.
## Карта атак НЕ меняется: конь по-прежнему «атакует» клетку ладьи (шахи целы).
func test_rook_knight_bane() -> void:
	# Чёрные Nf6 (45) и Re4 (28, под шахом Ke8 по e-линии); белые Ke1.
	var with_bane := GameState.from_fen("4k3/8/5n2/8/4R3/8/8/4K3 b - - 0 1")
	with_bane.set_hero_abilities(&"rook", [&"rook_knight_bane"])
	var moves_bane := Rules.get_legal_moves(with_bane)
	assert_false(_has_move(moves_bane, 45, 28), "конь не берёт ладью с Groza конницы")
	# Иммунитет не убирает атаку из карты атак: e4 всё ещё под боем чёрных (конь).
	assert_true(AttackMap.is_square_attacked(with_bane, 28, C.BLACK), "карта атак не изменилась (конь атакует e4)")
	# Контроль: без иммунитета конь берёт ладью.
	var no_bane := GameState.from_fen("4k3/8/5n2/8/4R3/8/8/4K3 b - - 0 1")
	var moves_plain := Rules.get_legal_moves(no_bane)
	assert_true(_has_move(moves_plain, 45, 28), "без иммунитета конь берёт ладью e4")


# ---------------------------------------------------------------------------
# Слон: bishop_glide (Скольжение)
# ---------------------------------------------------------------------------

## Позитив: ход/взятие на 1 клетку в любом направлении (ортоналии — только
## через скольжение); после использования 1/бой израсходован.
func test_bishop_glide() -> void:
	var state := GameState.from_fen("4k3/8/8/8/3B4/8/8/4K3 w - - 0 1")
	state.set_hero_abilities(&"bishop", [&"bishop_glide"])
	var moves := Rules.get_legal_moves(state)
	# Слон d4 (27): ортогональные соседние клетки (только через скольжение).
	assert_true(_has_move(moves, 27, 19, &"", &"bishop_glide"), "скольжение d4->d3 (ортогональ)")
	assert_true(_has_move(moves, 27, 28, &"", &"bishop_glide"), "скольжение d4->e4 (ортогональ)")
	var result := _apply(state, 27, 19, &"", &"bishop_glide")
	var black_result := _apply(result.state, 60, 52)  # Ke8-e7
	var after := Rules.get_legal_moves(black_result.state)
	assert_eq(_count_ability_moves(after, &"bishop_glide"), 0, "после использования скольжения нет")
	# Обычные диагонали слона остаются.
	assert_true(_has_move(after, 19, 26, &""), "обычный ход слона d3->c4 доступен")


## Механизм «короля впритык» (M7 ручная проверка): bishop_glide — 1/бой на
## фигуру; после траты слон БОЛЬШЕ НЕ АТАКУЕТ 8 соседних клеток — король
## может подойти вплотную (ход легален). До траты ортоналии соседних клеток
## атакованы скольжением. Позиция: черные Ka8+Bd5(скольжение), белые Kf5.
func test_bishop_glide_consumed_allows_king_adjacent() -> void:
	var state := GameState.from_fen("k7/8/8/3b1K2/8/8/8/8 w - - 0 1")
	state.set_piece_abilities(35, [&"bishop_glide"])  # черный слон d5 (35)
	# e5 (36) — ортогональный сосед d5: атакован скольжением -> король f5 не может.
	assert_true(AttackMap.is_square_attacked(state, 36, C.BLACK), "e5 атакована скольжением (доступно)")
	var moves := Rules.get_legal_moves(state)
	assert_false(_has_move(moves, 37, 36), "король f5->e5 закрыт атакой скольжения")
	assert_true(_has_move(moves, 37, 45), "король f5->f6 доступен (санити: ход есть)")
	# Белый выжидательный ход; черные ТРАТЯТ скольжение: d5->c5 (ортогональ).
	var after_white := _apply(state, 37, 45)
	var after_black := _apply(after_white.state, 35, 34, &"", &"bishop_glide")
	# После траты: e5 не атакована (диагонали c5 её некрывают, скольжения нет).
	assert_false(AttackMap.is_square_attacked(after_black.state, 36, C.BLACK), "e5 не атакована после траты скольжения")
	var moves_after := Rules.get_legal_moves(after_black.state)
	assert_true(_has_move(moves_after, 45, 36), "после траты король f6->e5 доступен (клетка «остыла»)")


# ---------------------------------------------------------------------------
# Слон: bishop_crosscut (Крестовый удар)
# ---------------------------------------------------------------------------

## Только взятие по ортогональной соседней клетке; на пустую клетку хода нет.
func test_bishop_crosscut() -> void:
	var state := GameState.from_fen("4k3/8/8/3p4/3B4/8/8/4K3 w - - 0 1")
	state.set_hero_abilities(&"bishop", [&"bishop_crosscut"])
	var moves := Rules.get_legal_moves(state)
	# Слон d4 (27): взятие пешки d5 (35) по вертикали.
	assert_true(_has_move(moves, 27, 35, &"", &"bishop_crosscut"), "крестовый удар d4->d5 (взятие)")
	# d3 (19) и e4 (28) пусты — крестовый удар на пустую клетку невозможен.
	assert_false(_has_move(moves, 27, 19, &"", &"bishop_crosscut"), "крестовый удар не ходит на пустую d3")
	assert_false(_has_move(moves, 27, 28, &"", &"bishop_crosscut"), "крестовый удар не ходит на пустую e4")


# ---------------------------------------------------------------------------
# Слон: bishop_leap (Прыжок веры)
# ---------------------------------------------------------------------------

## Позитив: ход/взятие по шаблону коня; после использования 1/бой израсходован.
func test_bishop_leap() -> void:
	var state := GameState.from_fen("4k3/8/8/8/3B4/8/8/4K3 w - - 0 1")
	state.set_hero_abilities(&"bishop", [&"bishop_leap"])
	var moves := Rules.get_legal_moves(state)
	# Слон d4 (27): прыжки конём на b5 (33) и f3 (21).
	assert_true(_has_move(moves, 27, 33, &"", &"bishop_leap"), "прыжок d4->b5")
	assert_true(_has_move(moves, 27, 21, &"", &"bishop_leap"), "прыжок d4->f3")
	var result := _apply(state, 27, 33, &"", &"bishop_leap")
	var black_result := _apply(result.state, 60, 52)  # Ke8-e7 (размен шаха)
	var after := Rules.get_legal_moves(black_result.state)
	assert_eq(_count_ability_moves(after, &"bishop_leap"), 0, "после использования прыжков нет")


# ---------------------------------------------------------------------------
# Слон: bishop_duelist (Дуэлист, XP-пассив)
# ---------------------------------------------------------------------------

## +2 XP за каждое взятие слоном; без способности надбавок нет.
func test_bishop_duelist() -> void:
	var state := GameState.from_fen("4k3/8/8/8/3p4/4B3/8/4K3 w - - 0 1")
	state.set_hero_abilities(&"bishop", [&"bishop_duelist"])
	var moves := Rules.get_legal_moves(state)
	var capture := _find_move(moves, 20, 27)  # Bxd4
	assert_not_null(capture, "слон берёт пешку d4")
	if capture == null:
		return
	var awards := Rules.capture_xp_awards(state, capture)
	assert_eq(_sum_xp(awards, &"bishop"), 2, "дуэлист: взятие слоном — +2")
	# Контроль: без способности надбавок слону нет.
	var plain := GameState.from_fen("4k3/8/8/8/3p4/4B3/8/4K3 w - - 0 1")
	var moves2 := Rules.get_legal_moves(plain)
	var capture2 := _find_move(moves2, 20, 27)
	if capture2 != null:
		var awards2 := Rules.capture_xp_awards(plain, capture2)
		assert_eq(_sum_xp(awards2, &"bishop"), 0, "без дуэлиста надбавок нет")


# ---------------------------------------------------------------------------
# Слон: bishop_blessing (Благословение, XP-пассив)
# ---------------------------------------------------------------------------

## Пока свой слон с благословением жив — +1 пешкам за ЛЮБОЕ взятие своей
## стороны; за ДВУХ слонов не удваивается.
func test_bishop_blessing() -> void:
	# Один слон с благословением: пешка d4 берёт e5 — +1 пешкам.
	var state := GameState.from_fen("4k3/8/8/4p3/3P4/4B3/8/4K3 w - - 0 1")
	state.set_hero_abilities(&"bishop", [&"bishop_blessing"])
	var moves := Rules.get_legal_moves(state)
	var capture := _find_move(moves, 27, 36)  # d4xe5
	assert_not_null(capture, "пешка d4 берёт e5")
	if capture == null:
		return
	var awards := Rules.capture_xp_awards(state, capture)
	assert_eq(_sum_xp(awards, &"pawn"), 1, "благословение: +1 пешкам за взятие")
	# Два слона с благословением — всё равно +1 (не удваивается).
	var two := GameState.from_fen("4k3/8/8/4p3/3P4/4B3/2B5/4K3 w - - 0 1")
	two.set_hero_abilities(&"bishop", [&"bishop_blessing"])
	var moves2 := Rules.get_legal_moves(two)
	var capture2 := _find_move(moves2, 27, 36)
	if capture2 != null:
		var awards2 := Rules.capture_xp_awards(two, capture2)
		assert_eq(_sum_xp(awards2, &"pawn"), 1, "за двух слонов не удваивается")


## Негатив: своего слона с благословением нет — +1 пешкам не начисляется.
func test_bishop_blessing_negative() -> void:
	var state := GameState.from_fen("4k3/8/8/4p3/3P4/4B3/8/4K3 w - - 0 1")
	# Слон e3 есть, но благословения не выдано.
	var moves := Rules.get_legal_moves(state)
	var capture := _find_move(moves, 27, 36)  # d4xe5
	assert_not_null(capture, "пешка d4 берёт e5")
	if capture == null:
		return
	var awards := Rules.capture_xp_awards(state, capture)
	assert_eq(_sum_xp(awards, &"pawn"), 0, "без благословения надбавок пешкам нет")


# ---------------------------------------------------------------------------
# Конь: knight_gambit (Гамбитный прыжок)
# ---------------------------------------------------------------------------

## Позитив: прыжок на (3,1) — 8 клеток; после использования 1/бой израсходован.
func test_knight_gambit() -> void:
	var state := GameState.from_fen("4k3/8/8/8/3N4/8/8/7K w - - 0 1")
	state.set_hero_abilities(&"knight", [&"knight_gambit"])
	var moves := Rules.get_legal_moves(state)
	# Конь d4 (27): гамбит на g5 (38) и g3 (22).
	assert_true(_has_move(moves, 27, 38, &"", &"knight_gambit"), "гамбит d4->g5")
	assert_true(_has_move(moves, 27, 22, &"", &"knight_gambit"), "гамбит d4->g3")
	var result := _apply(state, 27, 38, &"", &"knight_gambit")
	var black_result := _apply(result.state, 60, 52)  # Ke8-e7
	var after := Rules.get_legal_moves(black_result.state)
	assert_eq(_count_ability_moves(after, &"knight_gambit"), 0, "после использования гамбитов нет")
	# Обычные ходы коня остаются.
	assert_true(_has_move(after, 38, 44, &""), "обычный ход коня g5->e6 доступен")


# ---------------------------------------------------------------------------
# Конь: knight_raider (Наскок, XP-пассив)
# ---------------------------------------------------------------------------

## +1 XP за взятие конём; если конь ПОСЛЕ взятия на горизонтали 5–8 — +2.
func test_knight_raider() -> void:
	# Взятие с приземлением на ранг 5 (f5) — +2.
	var hi := GameState.from_fen("4k3/8/8/5p2/3N4/8/8/4K3 w - - 0 1")
	hi.set_hero_abilities(&"knight", [&"knight_raider"])
	var moves_hi := Rules.get_legal_moves(hi)
	var cap_hi := _find_move(moves_hi, 27, 37)  # Nxf5 (ранг 5)
	assert_not_null(cap_hi, "конь берёт пешку f5")
	if cap_hi != null:
		var awards_hi := Rules.capture_xp_awards(hi, cap_hi)
		assert_eq(_sum_xp(awards_hi, &"knight"), 2, "наскок: приземление на ранг 5+ — +2")
	# Взятие с приземлением на ранг 3 (f3) — +1.
	var lo := GameState.from_fen("4k3/8/8/8/3N4/5p2/8/4K3 w - - 0 1")
	lo.set_hero_abilities(&"knight", [&"knight_raider"])
	var moves_lo := Rules.get_legal_moves(lo)
	var cap_lo := _find_move(moves_lo, 27, 21)  # Nxf3 (ранг 3)
	assert_not_null(cap_lo, "конь берёт пешку f3")
	if cap_lo != null:
		var awards_lo := Rules.capture_xp_awards(lo, cap_lo)
		assert_eq(_sum_xp(awards_lo, &"knight"), 1, "наскок: приземление на ранг 1–4 — +1")


# ---------------------------------------------------------------------------
# Конь: knight_circus (Циркач)
# ---------------------------------------------------------------------------

## Позитив: обмен со своей фигурой на клетке хода коня; единственный валидный
## target (ферзь f5); события SpecialMove + SwapApplied; 1/бой израсходован.
func test_knight_circus() -> void:
	var state := GameState.from_fen("4k3/8/8/5R2/3N4/8/8/4K3 w - - 0 1")
	state.set_hero_abilities(&"knight", [&"knight_circus"])
	var knight_uid := _piece_uid_at(state, 27)
	var rook_uid := _piece_uid_at(state, 37)
	var moves := Rules.get_legal_moves(state)
	assert_true(_has_move(moves, 27, 37, &"", &"knight_circus"), "обмен коня d4 с ладьёй f5")
	assert_eq(_count_ability_moves(moves, &"knight_circus"), 1, "единственный target — ладья на клетке хода коня")
	var result := _apply(state, 27, 37, &"", &"knight_circus")
	var new_state: GameState = result.state
	var types := _event_types(result.events)
	assert_has(types, GameEvents.SPECIAL_MOVE, "событие SpecialMove")
	assert_has(types, GameEvents.SWAP_APPLIED, "событие SwapApplied")
	assert_eq(_piece_uid_at(new_state, 37), knight_uid, "конь на f5")
	assert_eq(_piece_uid_at(new_state, 27), rook_uid, "ладья на d4")
	var black_result := _apply(new_state, 60, 61)  # Ke8-f8 (e7 контролирует Nf5)
	var after := Rules.get_legal_moves(black_result.state)
	assert_eq(_count_ability_moves(after, &"knight_circus"), 0, "после использования обменов нет")


# ---------------------------------------------------------------------------
# Конь: knight_phantom (Неуловимый, иммунитет)
# ---------------------------------------------------------------------------

## Вражеские пешки не могут брать коня с phamtom (включая Штык); другие фигуры
## могут; карта атак не меняется (конь по-прежнему атакует клетку короля).
func test_knight_phantom() -> void:
	# Чёрные Ke2 (под шахом Ng3), Pf4, Qg5; белые Ng3 (phantom), Kh1.
	var state := GameState.from_fen("8/8/8/6q1/5p2/6N1/4k3/7K b - - 0 1")
	state.set_hero_abilities(&"knight", [&"knight_phantom"])
	var moves := Rules.get_legal_moves(state)
	# Пешка f4 (29) не может брать коня g3 (22).
	assert_false(_has_move(moves, 29, 22), "пешка не берёт коня с Неуловимым")
	# Ферзь g5 (38) может (он не пешка).
	assert_true(_has_move(moves, 38, 22), "ферзь берёт коня (иммунитет только от пешек)")
	# Карта атак не изменилась: конь атакует e2 (шах королю не убирается).
	assert_true(AttackMap.is_square_attacked(state, 12, C.WHITE), "карта атак не изменилась (Ng3 атакует e2)")
	# Контроль: без иммунитета пешка берёт коня.
	var plain := GameState.from_fen("8/8/8/6q1/5p2/6N1/4k3/7K b - - 0 1")
	var moves2 := Rules.get_legal_moves(plain)
	assert_true(_has_move(moves2, 29, 22), "без иммунитета пешка берёт коня g3")


# ---------------------------------------------------------------------------
# Конь: knight_banner (Знамя, XP-пассив)
# ---------------------------------------------------------------------------

## Когда конь берёт фигуру, все свои пешки получают +1 XP.
func test_knight_banner() -> void:
	var state := GameState.from_fen("4k3/8/8/5p2/3N4/8/8/4K3 w - - 0 1")
	state.set_hero_abilities(&"knight", [&"knight_banner"])
	var moves := Rules.get_legal_moves(state)
	var capture := _find_move(moves, 27, 37)  # Nxf5
	assert_not_null(capture, "конь берёт пешку f5")
	if capture == null:
		return
	var awards := Rules.capture_xp_awards(state, capture)
	assert_eq(_sum_xp(awards, &"pawn"), 1, "знамя: конь берёт — пешкам +1")
	# Контроль: без знамени надбавок пешкам нет.
	var plain := GameState.from_fen("4k3/8/8/5p2/3N4/8/8/4K3 w - - 0 1")
	var moves2 := Rules.get_legal_moves(plain)
	var capture2 := _find_move(moves2, 27, 37)
	if capture2 != null:
		var awards2 := Rules.capture_xp_awards(plain, capture2)
		assert_eq(_sum_xp(awards2, &"pawn"), 0, "без знамени надбавок пешкам нет")


# ---------------------------------------------------------------------------
# Пешка: pawn_forced_march (Форсированный марш)
# ---------------------------------------------------------------------------

## Позитив: марш на 2 клетки с превращением (e6->e8, ability + promotion).
func test_pawn_forced_march_promotion() -> void:
	var state := GameState.from_fen("k7/8/4P3/8/8/8/8/4K3 w - - 0 1")
	state.set_hero_abilities(&"pawn", [&"pawn_forced_march"])
	var pawn_uid := _piece_uid_at(state, 44)
	var moves := Rules.get_legal_moves(state)
	assert_true(_has_move(moves, 44, 60, &"queen", &"pawn_forced_march"), "марш e6->e8 с превращением в ферзя")
	var result := _apply(state, 44, 60, &"queen", &"pawn_forced_march")
	var types := _event_types(result.events)
	assert_has(types, GameEvents.PROMOTED, "событие превращения")
	assert_eq(result.state.pieces[pawn_uid].type, C.TYPE_QUEEN, "пешка стала ферзём")


## Граница: марш уходит за доску (e7->e9) — маршевых ходов нет; обычное
## e7xe8 при этом доступно.
func test_pawn_forced_march_off_board() -> void:
	var state := GameState.from_fen("8/3kP3/8/8/8/8/8/4K3 w - - 0 1")
	state.set_hero_abilities(&"pawn", [&"pawn_forced_march"])
	var moves := Rules.get_legal_moves(state)
	assert_eq(_count_ability_moves(moves, &"pawn_forced_march"), 0, "марш e7->e9 за доской")
	assert_true(_has_move(moves, 52, 60, &"queen"), "обычное превращение e7->e8 доступно")


## Позитив: марш ставит взятие на проходе: после e4->e6 чёрные d6xe5 снимают
## пешку e6 (события EnPassant + PieceCaptured).
func test_pawn_forced_march_en_passant() -> void:
	var state := GameState.from_fen("4k3/8/3p4/8/4P3/8/8/4K3 w - - 0 1")
	state.set_hero_abilities(&"pawn", [&"pawn_forced_march"])
	var moves := Rules.get_legal_moves(state)
	assert_true(_has_move(moves, 28, 44, &"", &"pawn_forced_march"), "марш e4->e6")
	var result := _apply(state, 28, 44, &"", &"pawn_forced_march")
	var black_moves := Rules.get_legal_moves(result.state)
	assert_true(_has_move(black_moves, 43, 36), "чёрные d6xe5 (взятие на проходе)")
	var ep := _find_move(black_moves, 43, 36)
	var cap_result := Rules.apply_move(result.state, ep)
	var types := _event_types(cap_result.events)
	assert_has(types, GameEvents.EN_PASSANT, "событие взятия на проходе")
	assert_has(types, GameEvents.PIECE_CAPTURED, "событие снятия пешки")
	assert_eq(int(cap_result.state.board[44]), -1, "пешка e6 снята с доски")


## Негатив: промежуточная клетка занята — марша нет.
func test_pawn_forced_march_blocked() -> void:
	var state := GameState.from_fen("4k3/8/8/8/4p3/4P3/8/4K3 w - - 0 1")
	state.set_hero_abilities(&"pawn", [&"pawn_forced_march"])
	var moves := Rules.get_legal_moves(state)
	assert_eq(_count_ability_moves(moves, &"pawn_forced_march"), 0, "марш заблокирован пешкой e5")


# ---------------------------------------------------------------------------
# Пешка: pawn_bayonet (Штык)
# ---------------------------------------------------------------------------

## Позитив: взятие прямо перед собой; карта атак учитывает штык (клетка впереди).
func test_pawn_bayonet_capture_and_attack() -> void:
	var state := GameState.from_fen("4k3/8/8/4n3/4P3/8/8/4K3 w - - 0 1")
	state.set_hero_abilities(&"pawn", [&"pawn_bayonet"])
	var moves := Rules.get_legal_moves(state)
	# Пешка e4 (28) берёт коня e5 (36) прямо впереди.
	assert_true(_has_move(moves, 28, 36, &"", &"pawn_bayonet"), "штык: взятие e4xe5")
	assert_true(AttackMap.is_square_attacked(state, 36, C.WHITE), "карта атак: e5 атакована (штык)")
	# Контроль: без штыка пешка не атакует клетку впереди.
	var plain := GameState.from_fen("4k3/8/8/8/4P3/8/8/4K3 w - - 0 1")
	assert_false(AttackMap.is_square_attacked(plain, 36, C.WHITE), "без штыка пешка не атакует e5")


## Негатив: свою фигуру впереди штыком взять нельзя.
func test_pawn_bayonet_no_own_piece() -> void:
	var state := GameState.from_fen("4k3/8/8/4N3/4P3/8/8/4K3 w - - 0 1")
	state.set_hero_abilities(&"pawn", [&"pawn_bayonet"])
	var moves := Rules.get_legal_moves(state)
	assert_false(_has_move(moves, 28, 36, &"", &"pawn_bayonet"), "штык не берёт своего коня e5")


## Фантомный конь перед пешкой: штыковое взятие отфильтровано иммунитетом
## (Неуловимый); без иммунитета доступено.
func test_pawn_bayonet_phantom_filtered() -> void:
	var state := GameState.from_fen("4k3/8/8/4n3/4P3/8/8/4K3 w - - 0 1")
	state.set_hero_abilities(&"pawn", [&"pawn_bayonet"])
	assert_true(state.set_piece_abilities(36, [&"knight_phantom"]), "выдача Неуловимого коню e5")
	var moves := Rules.get_legal_moves(state)
	assert_false(_has_move(moves, 28, 36, &"", &"pawn_bayonet"), "штыковое взятие отфильтровано иммунитетом")
	var plain := GameState.from_fen("4k3/8/8/4n3/4P3/8/8/4K3 w - - 0 1")
	plain.set_hero_abilities(&"pawn", [&"pawn_bayonet"])
	var moves2 := Rules.get_legal_moves(plain)
	assert_true(_has_move(moves2, 28, 36, &"", &"pawn_bayonet"), "без иммунитета штык берёт")


# ---------------------------------------------------------------------------
# Пешка: pawn_reform (Перестроение)
# ---------------------------------------------------------------------------

## Позитив: 1 клетка влево/вправо/назад на пустую; после использования —
## per_side (1 бой на сторону, счётчик списан).
func test_pawn_reform_targets_and_per_side() -> void:
	var state := GameState.from_fen("4k3/8/8/8/4P3/8/8/4K3 w - - 0 1")
	state.set_hero_abilities(&"pawn", [&"pawn_reform"])
	var moves := Rules.get_legal_moves(state)
	# Пешка e4 (28): d4 (27), f4 (29), e3 (20) — пусты.
	assert_true(_has_move(moves, 28, 27, &"", &"pawn_reform"), "перестроение e4->d4")
	assert_true(_has_move(moves, 28, 29, &"", &"pawn_reform"), "перестроение e4->f4")
	assert_true(_has_move(moves, 28, 20, &"", &"pawn_reform"), "перестроение e4->e3")
	var result := _apply(state, 28, 27, &"", &"pawn_reform")
	var black_result := _apply(result.state, 60, 52)  # Ke8-e7
	var after := Rules.get_legal_moves(black_result.state)
	assert_eq(_count_ability_moves(after, &"pawn_reform"), 0, "per_side: перестроений больше нет")
	assert_false(AbilitySystem.is_counter_available(black_result.state, C.WHITE, &"pawn_reform"), "счётчик перестроения списан")


## Негатив: перестроение — только ход; вражескую фигуру на пути взять нельзя.
func test_pawn_reform_no_capture() -> void:
	var state := GameState.from_fen("k7/8/8/8/3Pp3/8/8/4K3 w - - 0 1")
	state.set_hero_abilities(&"pawn", [&"pawn_reform"])
	var moves := Rules.get_legal_moves(state)
	# Пешка d4 (27): c4 (26) и d3 (19) пусты; e4 (28) занят чёрной пешкой.
	assert_true(_has_move(moves, 27, 26, &"", &"pawn_reform"), "перестроение d4->c4")
	assert_true(_has_move(moves, 27, 19, &"", &"pawn_reform"), "перестроение d4->d3")
	assert_false(_has_move(moves, 27, 28, &"", &"pawn_reform"), "перестроение не берёт пешку e4")


# ---------------------------------------------------------------------------
# Пешка: pawn_veterans (Ветераны, XP-пассив)
# ---------------------------------------------------------------------------

## +1 XP за каждое взятие пешкой.
func test_pawn_veterans() -> void:
	var state := GameState.from_fen("4k3/8/8/4p3/3P4/8/8/4K3 w - - 0 1")
	state.set_hero_abilities(&"pawn", [&"pawn_veterans"])
	var moves := Rules.get_legal_moves(state)
	var capture := _find_move(moves, 27, 36)  # d4xe5
	assert_not_null(capture, "пешка d4 берёт e5")
	if capture == null:
		return
	var awards := Rules.capture_xp_awards(state, capture)
	assert_eq(_sum_xp(awards, &"pawn"), 1, "ветераны: взятие пешкой — +1")
	# Контроль: без способности надбавок нет.
	var plain := GameState.from_fen("4k3/8/8/4p3/3P4/8/8/4K3 w - - 0 1")
	var moves2 := Rules.get_legal_moves(plain)
	var capture2 := _find_move(moves2, 27, 36)
	if capture2 != null:
		var awards2 := Rules.capture_xp_awards(plain, capture2)
		assert_eq(_sum_xp(awards2, &"pawn"), 0, "без ветеранов надбавок нет")


# ---------------------------------------------------------------------------
# Пешка: pawn_phalanx (Сомкнутый строй, XP-пассив)
# ---------------------------------------------------------------------------

## +1 XP, если до взятия у взявшей пешки есть своя пешка ортогонально
## соседняя с её клеткой (d3 под d4).
func test_pawn_phalanx() -> void:
	var state := GameState.from_fen("4k3/8/8/4p3/3P4/3P4/8/4K3 w - - 0 1")
	state.set_hero_abilities(&"pawn", [&"pawn_phalanx"])
	var moves := Rules.get_legal_moves(state)
	var capture := _find_move(moves, 27, 36)  # d4xe5; пешка d3 (19) соседняя
	assert_not_null(capture, "пешка d4 берёт e5")
	if capture == null:
		return
	var awards := Rules.capture_xp_awards(state, capture)
	assert_eq(_sum_xp(awards, &"pawn"), 1, "сомкнутый строй: соседняя пешка есть — +1")


## Негатив: соседняя пешка только диагонально (c3 к d4) — надбавки нет.
func test_pawn_phalanx_diagonal_negative() -> void:
	var state := GameState.from_fen("4k3/8/8/4p3/3P4/8/2P5/4K3 w - - 0 1")
	state.set_hero_abilities(&"pawn", [&"pawn_phalanx"])
	var moves := Rules.get_legal_moves(state)
	var capture := _find_move(moves, 27, 36)  # d4xe5; пешка c3 (18) диагональная
	assert_not_null(capture, "пешка d4 берёт e5")
	if capture == null:
		return
	var awards := Rules.capture_xp_awards(state, capture)
	assert_eq(_sum_xp(awards, &"pawn"), 0, "диагональный сосед не считается")


# ---------------------------------------------------------------------------
# Превращение: набор способностей (13.3, 6.7)
# ---------------------------------------------------------------------------

## Белая пешка: ability-набор героя «ферзь» выдан ДО превращения — превращённая
## ферзь получает способности из heroes[queen]; per_piece-счётчик свежий.
func test_promotion_white_gets_hero_abilities() -> void:
	var state := GameState.from_fen("7k/P7/8/8/8/8/8/4K3 w - - 0 1")
	state.set_hero_abilities(&"queen", [&"queen_knight_star"])
	var moves := Rules.get_legal_moves(state)
	assert_true(_has_move(moves, 48, 56, &"queen"), "превращение a7->a8=Q")
	var result := _apply(state, 48, 56, &"queen")
	var types := _event_types(result.events)
	assert_has(types, GameEvents.PROMOTED, "событие превращения")
	var new_state: GameState = result.state
	var queen: PieceState = new_state.pieces[_piece_uid_at(new_state, 56)]
	assert_eq(queen.type, C.TYPE_QUEEN, "пешка стала ферзём")
	assert_eq(queen.abilities.size(), 1, "ферзь получил одну способность")
	assert_true(queen.abilities.has(&"queen_knight_star"), "способность queen_knight_star от героя")
	assert_true(AbilitySystem.is_available(new_state, queen, &"queen_knight_star"), "способность доступна (per_piece свежий)")


## Негатив: героя «ферзь» до превращения не наделяли — у превращённой ферзя
## ability-набор пуст (heroes по умолчанию пуст).
func test_promotion_white_no_hero_abilities() -> void:
	var state := GameState.from_fen("7k/P7/8/8/8/8/8/4K3 w - - 0 1")
	var result := _apply(state, 48, 56, &"queen")
	var new_state: GameState = result.state
	var queen: PieceState = new_state.pieces[_piece_uid_at(new_state, 56)]
	assert_eq(queen.abilities.size(), 0, "пустой набор способностей (герой не наделяли)")


## Чёрная пешка: превращение даёт ПУСТОЙ набор, даже если heroes[queen]
## заполнен; usage фигуры после превращения стирается.
func test_promotion_black_empty_abilities_and_usage_erased() -> void:
	var state := GameState.from_fen("4k3/8/8/8/8/8/p7/4K3 b - - 0 1")
	state.set_hero_abilities(&"queen", [&"queen_knight_star"])  # heroes[queen] заполнен
	var pawn_uid := _piece_uid_at(state, 8)
	assert_true(state.set_piece_abilities(8, [&"rook_ram"]), "пешке a2 выдан пролом (rook_ram)")
	# Тратим per_piece-счётчик: пролом a2->b3 (17).
	var r1 := _apply(state, 8, 17, &"", &"rook_ram")
	var r2 := _apply(r1.state, 4, 12)   # белые Ke1-e2
	var r3 := _apply(r2.state, 17, 9)  # чёрные b3->b2
	var r4 := _apply(r3.state, 12, 4)   # белые Ke2-e1
	var moves := Rules.get_legal_moves(r4.state)
	assert_true(_has_move(moves, 9, 1, &"queen"), "превращение b2->b1=Q")
	var r5 := _apply(r4.state, 9, 1, &"queen")
	var new_state: GameState = r5.state
	var queen: PieceState = new_state.pieces[pawn_uid]
	assert_eq(queen.type, C.TYPE_QUEEN, "пешка стала ферзём")
	assert_eq(queen.abilities.size(), 0, "чёрное превращение — пустой набор способностей")
	assert_false(new_state.usage.has(pawn_uid), "usage фигуры стёрт после превращения")


# ---------------------------------------------------------------------------
# Пробелы обязательных сценариев 15.3 (взаимодействия и XP-детали)
# ---------------------------------------------------------------------------

## 15.3: «Гроза конницы» блокирует только коня — другие фигуры (здесь пешка)
## всё ещё берут ладью с иммунитетом. Контроль: без иммунитета конь берёт.
func test_rook_knight_bane_other_pieces_can_capture() -> void:
	var state := GameState.from_fen("4k3/8/5n2/5p2/4R3/8/8/4K3 b - - 0 1")
	state.set_hero_abilities(&"rook", [&"rook_knight_bane"])
	var moves := Rules.get_legal_moves(state)
	# Чёрные под шахом Re4. Пешка f5 (37) берёт ладью e4 (28).
	assert_true(_has_move(moves, 37, 28), "пешка f5 берёт ладью e4 (бань не мешает пешке)")
	# Конь f6 (45) ладью e4 взять не может (иммунитет).
	assert_false(_has_move(moves, 45, 28), "конь f6 не берёт ладью e4 (бань)")
	# Контроль: без иммунитета конь берёт.
	var plain := GameState.from_fen("4k3/8/5n2/5p2/4R3/8/8/4K3 b - - 0 1")
	var moves2 := Rules.get_legal_moves(plain)
	assert_true(_has_move(moves2, 45, 28), "без иммунитета конь f6 берёт e4")


## 15.3 (pawn_reform): перестроение — ход, а не атака; его клетки-цели не
## попадают в карту атак (в отличие от диагоналей пешки).
func test_pawn_reform_not_attack() -> void:
	var state := GameState.from_fen("4k3/8/8/8/4P3/8/8/4K3 w - - 0 1")
	state.set_hero_abilities(&"pawn", [&"pawn_reform"])
	# Цели перестроения d4 (27), f4 (29), e3 (20) пешкой не атакованы.
	assert_false(AttackMap.is_square_attacked(state, 27, C.WHITE), "d4 не атакована (reform не атакует)")
	assert_false(AttackMap.is_square_attacked(state, 29, C.WHITE), "f4 не атакована (reform не атакует)")
	assert_false(AttackMap.is_square_attacked(state, 20, C.WHITE), "e3 не атакована (reform не атакует)")
	# Контроль: диагонали пешки d5 (35)/f5 (37) атакованы.
	assert_true(AttackMap.is_square_attacked(state, 35, C.WHITE), "d5 атакована (диагональ пешки)")
	assert_true(AttackMap.is_square_attacked(state, 37, C.WHITE), "f5 атакована (диагональ пешки)")


## 15.3 (XP-пассивки): суммирование нескольких бонусов — взятие конём при
## «Знамени» (пешкам +1) и живом слоне с «Благословением» (пешкам +1) = +2.
func test_xp_banner_and_blessing_stack() -> void:
	var state := GameState.from_fen("4k3/8/8/5p2/3N4/4B3/8/4K3 w - - 0 1")
	state.set_hero_abilities(&"knight", [&"knight_banner"])
	state.set_hero_abilities(&"bishop", [&"bishop_blessing"])
	var moves := Rules.get_legal_moves(state)
	var capture := _find_move(moves, 27, 37)  # Nxf5
	assert_not_null(capture, "конь d4 берёт f5")
	if capture == null:
		return
	var awards := Rules.capture_xp_awards(state, capture)
	assert_eq(_sum_xp(awards, &"pawn"), 2, "знамя + благословение: пешкам +2")


## 15.3 (XP-пассивки): «Благословение» привязано к цвету берущего — благословение
## белых не даёт надбавку за взятие чёрных (XP-пассивки «только игрок», 5.5).
func test_xp_blessing_color_scoped() -> void:
	var state := GameState.from_fen("4k3/8/8/8/8/5n2/3P4/4KB2 b - - 0 1")
	state.set_hero_abilities(&"bishop", [&"bishop_blessing"])  # белый слон f1
	var moves := Rules.get_legal_moves(state)
	var capture := _find_move(moves, 21, 11)  # чёрные Nf3xd2
	assert_not_null(capture, "чёрный конь f3 берёт пешку d2")
	if capture == null:
		return
	var awards := Rules.capture_xp_awards(state, capture)
	assert_eq(_sum_xp(awards, &"pawn"), 0, "благословение белых не применяется к взятию чёрных")


## 15.3 (queen_phoenix): превращённая ферзь — первое взятие белого ферзя —
## arm-ится и возвращается (277: «первое взятие ферзя»; счётчик стороны при
## превращении сохраняется — 172). «Второй ферзь не возвращается» = counter_spent.
func test_queen_phoenix_promoted_queen_returns() -> void:
	var state := GameState.from_fen("r3k3/1P6/8/8/8/8/8/4K3 w - - 0 1")
	state.set_hero_abilities(&"queen", [&"queen_phoenix"])
	# Белые превращают b7->b8=Q (превращённый ферзь — первый белый ферзь под боем).
	var r1 := _apply(state, 49, 57, &"queen")
	var promoted_uid := _piece_uid_at(r1.state, 57)
	# Чёрные берут превращённый ферзь Ra8xb8 — «Феникс» arm-ится и возвращает на d1.
	var r2 := _apply(r1.state, 56, 57)
	var types := _event_types(r2.events)
	assert_has(types, GameEvents.PHOENIX_ARMED, "PhoenixArmed (взят превращённый ферзь)")
	assert_has(types, GameEvents.PHOENIX_RETURNED, "PhoenixReturned")
	assert_eq(_piece_uid_at(r2.state, 3), promoted_uid, "превращённый ферзь вернулся на d1")
	assert_true(r2.state.pieces[promoted_uid].alive, "превращённый ферзь снова жив")


## 15.3 (king_last_stand): снятие фигур — не взятие для XP. Ход-мат, который
## вызывает Последний рубеж, надбавок не даёт (у него нет флага capture).
func test_king_last_stand_removals_no_xp() -> void:
	var state := GameState.from_fen("k2q4/8/8/8/8/8/6PP/7K b - - 0 1")
	state.set_hero_abilities(&"king", [&"king_last_stand"])
	var moves := Rules.get_legal_moves(state)
	var mate_move := _find_move(moves, 59, 3)  # Qd8-d1#
	assert_not_null(mate_move, "ход чёрных Qd8-d1 (мат)")
	if mate_move != null:
		assert_eq(Rules.capture_xp_awards(state, mate_move).size(), 0, "Qd8-d1 — не взятие, надбавок нет")
	var result := _apply(state, 59, 3)
	assert_has(_event_types(result.events), GameEvents.LAST_STAND_TRIGGERED, "LastStandTriggered (снятие было)")


## 15.3 (обмены): обмен не является взятием — XP-надбавок не даёт (нет capture).
func test_swap_no_xp() -> void:
	var state := GameState.from_fen("4k3/8/8/8/8/3N4/8/4K3 w - - 0 1")
	state.set_hero_abilities(&"king", [&"king_swap"])
	var moves := Rules.get_legal_moves(state)
	var swap := _find_move(moves, 4, 19, &"", &"king_swap")  # обмен короля с конём d3
	assert_not_null(swap, "обмен короля e1 с конём d3")
	if swap != null:
		assert_eq(Rules.capture_xp_awards(state, swap).size(), 0, "обмен не даёт XP")
