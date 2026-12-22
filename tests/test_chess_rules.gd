# tests/test_chess_rules.gd
# Тесты базовых шахмат (SPECIFICATION.md, 15.2; задача M1): рокировка, взятие
# на проходе, превращение, шах/мат/пат, связки, двойной шах, исходы стадии,
# неизменяемость apply_move, глубина clone, round-trip сериализации, FEN,
# детерминизм, события, опции. Группа: chess (фильтр --filter=chess_rules).
extends "res://tests/assertions.gd"

const C := preload("res://core/rules/constants.gd")

const FEN_CASTLING := "r3k2r/pppppppp/8/8/8/8/PPPPPPPP/R3K2R w KQkq - 0 1"
const FEN_EP := "4k3/8/8/3Pp3/8/8/8/4K3 w - e6 0 1"
const FEN_EP_ORPHAN := "4k3/8/8/3P4/8/8/8/4K3 w - e6 0 1"
const FEN_PROMO := "4k3/P7/8/8/8/8/8/4K3 w - - 0 1"
const FEN_PROMO_CAPTURE := "1r2k3/P7/8/8/8/8/8/4K3 w - - 0 1"
const FEN_PROMO_BLACK := "4k3/8/8/8/8/8/p7/4K3 b - - 0 1"
const FEN_WHITE_MATE := "6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 1"
const FEN_STALE_BLACK := "7k/5Q2/6K1/8/8/8/8/8 w - - 0 1"
const FEN_STALE_WHITE_SETUP := "8/8/8/8/8/6k1/5q2/7K b - - 0 1"
const FEN_PIN := "4k3/4r3/8/8/8/3p4/4P3/4K3 w - - 0 1"
const FEN_DOUBLE_CHECK := "4k3/4q3/8/8/1b6/8/8/4K3 w - - 0 1"
const FEN_KINGS := "4k3/8/8/8/8/8/8/4K3 w - - 0 1"
const FEN_CAPTURE := "4k3/8/8/8/3p4/2P5/8/4K3 w - - 0 1"
const FEN_CORNER := "r3k3/8/8/8/8/8/8/R3K3 w Qq - 0 1"
const FEN_PATH_ATTACKED := "5k2/5r2/8/8/8/8/8/R3K2R w KQ - 0 1"
const FEN_KING_CHECK := "4k3/8/8/8/8/8/4q3/R3K2R w KQ - 0 1"
const FEN_BISHOP_F1 := "r3k2r/pppppppp/8/8/8/8/PPPPPPPP/R3KB1R w KQkq - 0 1"


func _find(moves: Array[Move], from_sq: int, to_sq: int, promotion: StringName = &"") -> Move:
	for m in moves:
		if m.from == from_sq and m.to == to_sq and m.promotion == promotion:
			return m
	return null


func _apply(state: GameState, from_sq: int, to_sq: int, promotion: StringName = &"", options: Dictionary = {}) -> Dictionary:
	var moves := Rules.get_legal_moves(state)
	var move := _find(moves, from_sq, to_sq, promotion)
	assert_not_null(move, "ход %d->%d не найден среди легальных" % [from_sq, to_sq])
	if move == null:
		return {"state": state, "events": []}
	return Rules.apply_move(state, move, options)


func _has_castle(moves: Array[Move], side: String) -> bool:
	for m in moves:
		if str(m.flags.get("castle_side", "")) == side:
			return true
	return false


func _count_castles(moves: Array[Move]) -> int:
	var n := 0
	for m in moves:
		if m.flags.has("castle_side"):
			n += 1
	return n


func _board_eq(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i in range(a.size()):
		if a[i] != b[i]:
			return false
	return true


func _event_types(events: Array) -> Array[StringName]:
	var types: Array[StringName] = []
	for e in events:
		types.append(StringName(str(e.get("type", ""))))
	return types


func _piece_uid_at(state: GameState, sq: int) -> int:
	return int(state.board[sq])


func test_initial_state() -> void:
	var state := GameState.from_standard()
	assert_not_null(state, "стандартная позиция должна разбираться")
	assert_eq(state.side_to_move, C.WHITE, "белые начинают")
	assert_eq(state.castling, C.CASTLE_ALL, "полные права рокировки")
	assert_eq(state.ep_square, -1, "нет клетки ep")
	assert_eq(state.ply, 0, "ply = 0")
	assert_eq(state.status, C.STATUS_ONGOING, "статус ONGOING")
	assert_eq(state.winner, -1, "победителя нет")
	assert_eq(state.end_reason, C.END_REASON_NONE, "причина пустая")
	# 4.3: начальная позиция учитывается в repetition_counts со значением 1.
	assert_eq(state.repetition_counts.size(), 1, "сигнатура начальной позиции засчитана")
	assert_eq(int(state.repetition_counts.get(state.position_signature(), 0)), 1, "значение 1 до первого хода")
	assert_eq(Rules.get_legal_moves(state).size(), 20, "20 легальных ходов из начальной позиции")


func test_castling_generation() -> void:
	# Обе рокировки доступны.
	var state := GameState.from_fen(FEN_CASTLING)
	var moves := Rules.get_legal_moves(state)
	assert_true(_has_castle(moves, "K"), "белые: короткая рокировка доступна")
	assert_true(_has_castle(moves, "Q"), "белые: длинная рокировка доступна")
	var result := Rules.apply_move(state, _find(moves, 4, 6))
	assert_eq(int(result.state.side_to_move), C.BLACK, "ход выполнен")
	var black_moves := Rules.get_legal_moves(result.state)
	assert_true(_has_castle(black_moves, "K"), "чёрные: короткая рокировка доступна")
	assert_true(_has_castle(black_moves, "Q"), "чёрные: длинная рокировка доступна")
	# Прав нет — рокировки нет.
	var no_rights := GameState.from_fen("r3k2r/pppppppp/8/8/8/8/PPPPPPPP/R3K2R w - - 0 1")
	assert_eq(_count_castles(Rules.get_legal_moves(no_rights)), 0, "без прав рокировки нет")
	# Король под шахом — рокировки нет.
	var in_check := GameState.from_fen(FEN_KING_CHECK)
	assert_eq(_count_castles(Rules.get_legal_moves(in_check)), 0, "король под шахом: рокировка запрещена")
	# Фигуры на пути — короткая запрещена, длинная доступна.
	var blocked := GameState.from_fen(FEN_BISHOP_F1)
	var blocked_moves := Rules.get_legal_moves(blocked)
	assert_false(_has_castle(blocked_moves, "K"), "ладья/фигура на f1: короткая рокировка запрещена")
	assert_true(_has_castle(blocked_moves, "Q"), "d1/c1/b1 пусты: длинная рокировка доступна")
	# Проходная клетка attack'нута (f1), король не под шахом — короткая запрещена, длинная доступна.
	var attacked := GameState.from_fen(FEN_PATH_ATTACKED)
	var attacked_moves := Rules.get_legal_moves(attacked)
	assert_false(_has_castle(attacked_moves, "K"), "f1 под боем: короткая рокировка запрещена")
	assert_true(_has_castle(attacked_moves, "Q"), "c1/d1 не под боем: длинная доступна")


func test_castling_apply() -> void:
	# Короткая: король g1, ладья f1, белые права сняты.
	var state := GameState.from_fen(FEN_CASTLING)
	var result := _apply(state, 4, 6)
	var new_state: GameState = result.state
	assert_eq(new_state.get_king_square(C.WHITE), 6, "король на g1")
	assert_eq(_piece_uid_at(new_state, 5), _piece_uid_at(state, 7), "ладья на f1")
	assert_eq(new_state.castling, C.CASTLE_BLACK_KING | C.CASTLE_BLACK_QUEEN, "белые права сняты")
	assert_true(_event_types(result.events).has(GameEvents.CASTLED), "событие Castled")
	assert_true(_event_types(result.events).has(GameEvents.MOVE_APPLIED), "событие MoveApplied")
	# Длинная: король c1, ладья d1.
	var result_q := _apply(state, 4, 2)
	assert_eq(result_q.state.get_king_square(C.WHITE), 2, "король на c1")
	assert_eq(_piece_uid_at(result_q.state, 3), _piece_uid_at(state, 0), "ладья на d1")
	# Чёрная короткая (сторона чёрных).
	var black_state := GameState.from_fen("r3k2r/pppppppp/8/8/8/8/PPPPPPPP/R3K2R b KQkq - 0 1")
	var black_result := _apply(black_state, 60, 62)
	assert_eq(black_result.state.get_king_square(C.BLACK), 62, "чёрный король на g8")
	assert_eq(_piece_uid_at(black_result.state, 61), _piece_uid_at(black_state, 63), "чёрная ладья на f8")
	assert_eq(black_result.state.castling, C.CASTLE_WHITE_KING | C.CASTLE_WHITE_QUEEN, "чёрные права сняты")
	# Взятие ладьи на углу снимает соответствующее право (4.4).
	var corner := GameState.from_fen(FEN_CORNER)
	var corner_result := _apply(corner, 0, 56)
	assert_eq(corner_result.state.castling, C.CASTLE_NONE, " Rook a1->a8 снимает оба права (свой уход + взятие на a8)")


func test_en_passant() -> void:
	# Взятие на проходе из FEN: d5xe6 ep.
	var state := GameState.from_fen(FEN_EP)
	var moves := Rules.get_legal_moves(state)
	var ep_move := _find(moves, 35, 44)
	assert_not_null(ep_move, "взятие на проходе d5xe6 доступно")
	if ep_move == null:
		return
	assert_true(bool(ep_move.flags.get("en_passant", false)), "флаг en_passant")
	assert_true(bool(ep_move.flags.get("capture", false)), "флаг capture")
	var result := Rules.apply_move(state, ep_move)
	var new_state: GameState = result.state
	assert_eq(int(new_state.board[44]), _piece_uid_at(state, 35), "белая пешка на e6")
	assert_eq(int(new_state.board[36]), -1, "чёрная пешка e5 снята")
	assert_false(new_state.pieces[_piece_uid_at(state, 36)].alive, "взятая пешка alive=false")
	var types := _event_types(result.events)
	assert_true(types.has(GameEvents.EN_PASSANT), "событие EnPassant")
	assert_true(types.has(GameEvents.PIECE_CAPTURED), "событие PieceCaptured")
	assert_eq(int(new_state.ep_square), -1, "ep_square сброшен")
	# Жизненный цикл ep-клетки после реальных ходов.
	var after_e4: GameState = _apply(GameState.from_standard(), 12, 28).state
	assert_eq(after_e4.ep_square, 20, "после e2-e4 ep = e3")
	var after_a6: GameState = _apply(after_e4, 48, 40).state
	assert_eq(after_a6.ep_square, -1, "после любого хода ep сброшен")
	var after_nf3: GameState = _apply(after_a6, 6, 21).state
	var after_d5: GameState = _apply(after_nf3, 51, 35).state
	assert_eq(after_d5.ep_square, 43, "после d7-d5 ep = d6")
	# Осиротевшая ep-клетка (нет пешки на месте приземления) — взятия нет.
	var orphan := GameState.from_fen(FEN_EP_ORPHAN)
	var orphan_moves := Rules.get_legal_moves(orphan)
	var found := false
	for m in orphan_moves:
		if bool(m.flags.get("en_passant", false)):
			found = true
	assert_false(found, "без пешки на e5 взятия на проходе нет")
	assert_null(_find(orphan_moves, 35, 44), "d5-e6 по диагонали — не ход пешки")


func test_promotion() -> void:
	# Превращение на толчке: 4 варианта.
	var state := GameState.from_fen(FEN_PROMO)
	var moves := Rules.get_legal_moves(state)
	var promos: Array[StringName] = []
	for m in moves:
		if m.from == 48 and m.to == 56:
			promos.append(m.promotion)
	assert_eq(promos.size(), 4, "4 варианта превращения")
	assert_true(promos.has(&"queen") and promos.has(&"rook") and promos.has(&"bishop") and promos.has(&"knight"), "ферзь/ладья/слон/конь")
	var result := _apply(state, 48, 56, &"queen")
	var promoted: PieceState = result.state.pieces[_piece_uid_at(state, 48)]
	assert_eq(promoted.type, &"queen", "пешка стала ферзём")
	assert_true(promoted.usage.is_empty(), "счётчики usage обнулены (4.4)")
	assert_true(_event_types(result.events).has(GameEvents.PROMOTED), "событие Promoted")
	# Превращение со взятием.
	var cap_state := GameState.from_fen(FEN_PROMO_CAPTURE)
	var cap_moves := Rules.get_legal_moves(cap_state)
	var cap_count := 0
	for m in cap_moves:
		if m.from == 48 and m.to == 57 and bool(m.flags.get("capture", false)):
			cap_count += 1
	assert_eq(cap_count, 4, "4 варианта превращённого взятия a7xb8")
	var cap_result := _apply(cap_state, 48, 57, &"knight")
	assert_eq(cap_result.state.pieces[_piece_uid_at(cap_state, 48)].type, &"knight", "превращение в коня")
	var types := _event_types(cap_result.events)
	assert_true(types.has(GameEvents.PROMOTED), "Promoted при взятии")
	assert_true(types.has(GameEvents.PIECE_CAPTURED), "PieceCaptured при взятии")
	# Превращение чёрных.
	var black_state := GameState.from_fen(FEN_PROMO_BLACK)
	var black_moves := Rules.get_legal_moves(black_state)
	var black_promos := 0
	for m in black_moves:
		if m.from == 8 and m.to == 0:
			black_promos += 1
	assert_eq(black_promos, 4, "чёрные: 4 варианта a2-a1")
	var black_result := _apply(black_state, 8, 0, &"rook")
	assert_eq(black_result.state.pieces[_piece_uid_at(black_state, 8)].type, &"rook", "чёрная пешка стала ладьёй")


func test_checkmate() -> void:
	# Классический донський мат: 1.f3 e5 2.g4 Qh4#.
	var state := GameState.from_standard()
	state = _apply(state, 13, 21).state
	state = _apply(state, 52, 36).state
	state = _apply(state, 14, 30).state
	var result := _apply(state, 59, 31)
	var new_state: GameState = result.state
	assert_eq(new_state.status, C.STATUS_BLACK_WON, "чёрные поставили мат — BLACK_WON")
	assert_eq(new_state.winner, C.BLACK, "winner = BLACK")
	assert_eq(new_state.end_reason, C.END_REASON_CHECKMATE, "checkmate")
	assert_eq(new_state.side_to_move, C.WHITE, "матнутые — белые (ходят первыми после мата)")
	var types := _event_types(result.events)
	assert_true(types.has(GameEvents.CHECK), "событие Check")
	assert_true(types.has(GameEvents.STAGE_WON), "событие StageWon")
	# Мат белых: RA8 по задней горизонтали.
	var wm := GameState.from_fen(FEN_WHITE_MATE)
	var wm_result := _apply(wm, 0, 56)
	assert_eq(wm_result.state.status, C.STATUS_WHITE_WON, "белые поставили мат — WHITE_WON")
	assert_eq(wm_result.state.winner, C.WHITE, "winner = WHITE")
	assert_eq(wm_result.state.end_reason, C.END_REASON_CHECKMATE, "checkmate")
	var wm_types := _event_types(wm_result.events)
	assert_true(wm_types.has(GameEvents.CHECK) and wm_types.has(GameEvents.STAGE_WON), "Check + StageWon")


func test_stalemate() -> void:
	# Пат чёрных (после хода белых Kg6-h6): любая ничья = поражение белых.
	var sb := GameState.from_fen(FEN_STALE_BLACK)
	var sb_result := _apply(sb, 46, 47)
	assert_eq(sb_result.state.status, C.STATUS_BLACK_WON, "пат чёрных = BLACK_WON")
	assert_eq(sb_result.state.winner, C.BLACK, "winner = BLACK")
	assert_eq(sb_result.state.end_reason, C.END_REASON_STALEMATE, "stalemate")
	assert_eq(sb_result.state.side_to_move, C.BLACK, "патнутые — чёрные")
	assert_true(_event_types(sb_result.events).has(GameEvents.STALEMATE), "событие Stalemate")
	assert_false(_event_types(sb_result.events).has(GameEvents.CHECK), "при пате события Check нет")
	# Пат белых (чёрный король под шахом ферзём f2; после хода чёрных Kg3-h3
	# у белых нет ходов и их нет под шахом) — тоже BLACK_WON.
	var sw := GameState.from_fen(FEN_STALE_WHITE_SETUP)
	var sw_result := _apply(sw, 22, 23)
	assert_eq(sw_result.state.status, C.STATUS_BLACK_WON, "пат белых = BLACK_WON (поражение игрока)")
	assert_eq(sw_result.state.end_reason, C.END_REASON_STALEMATE, "stalemate")
	assert_eq(sw_result.state.side_to_move, C.WHITE, "патнутые — белые")


func test_pin() -> void:
	# Абсолютная связка: Re7 прижимает пешку e2 к королю e1; взятие exd3 нелегально.
	var state := GameState.from_fen(FEN_PIN)
	var moves := Rules.get_legal_moves(state)
	var from_e2: Array[int] = []
	for m in moves:
		if m.from == 12:
			from_e2.append(m.to)
	from_e2.sort()
	assert_eq(from_e2, [20, 28], "пешка e2 ходит только e3/e4 (вдоль связки)")
	assert_null(_find(moves, 12, 19), "exd3 ломает связку — запрещён")


func test_double_check() -> void:
	# Двойной шах (Qe7 + Bb4): разрешены только ходы королём.
	var state := GameState.from_fen(FEN_DOUBLE_CHECK)
	var moves := Rules.get_legal_moves(state)
	var tos: Array[int] = []
	for m in moves:
		assert_eq(m.from, 4, "при двойном шахе ходит только король")
		tos.append(m.to)
	tos.sort()
	assert_eq(tos, [3, 5, 13], " Kd1/Kf1/Kf2 — единственные разгрузки двойного шаха")


func test_insufficient_material() -> void:
	# Недостаток материала НЕ завершает игру автоматически (15.2).
	var state := GameState.from_fen(FEN_KINGS)
	assert_eq(state.status, C.STATUS_ONGOING, "K vs K — игра продолжается")
	assert_eq(state.end_reason, C.END_REASON_NONE, "причина пустая")
	assert_true(Rules.get_legal_moves(state).size() > 0, "ходы есть")
	var result := _apply(state, 4, 3)
	assert_eq(result.state.status, C.STATUS_ONGOING, "после хода всё ещё ONGOING")


func test_repetition_third_occurrence() -> void:
	# Троекратное повторение ВКЛЮЧАЯ начальную позицию: 1.Nf3 Nf6 2.Ng1 Ng8 x2.
	var state := GameState.from_standard()
	var initial_sig := state.position_signature()
	var seq := [[6, 21], [62, 45], [21, 6], [45, 62]]
	var last_events: Array = []
	for round_index in range(2):
		for step in seq:
			var result := _apply(state, int(step[0]), int(step[1]))
			state = result.state
			last_events = result.events
			if round_index == 0 and state.ply == 4:
				assert_eq(state.status, C.STATUS_ONGOING, "второе появление — игра продолжается")
				assert_eq(int(state.repetition_counts.get(initial_sig, 0)), 2, "счётчик сигнатуры = 2")
	assert_eq(state.ply, 8, "8 полуходов")
	assert_eq(state.status, C.STATUS_BLACK_WON, "третье появление = поражение белых")
	assert_eq(state.winner, C.BLACK, "winner = BLACK")
	assert_eq(state.end_reason, C.END_REASON_REPETITION, "repetition")
	assert_true(_event_types(last_events).has(GameEvents.REPETITION_DRAW), "событие RepetitionDraw")


func test_repetition_disabled_option() -> void:
	# record_repetition=false: повторения не считаются и не завершают игру.
	var state := GameState.from_standard()
	var initial_sig := state.position_signature()
	var seq := [[6, 21], [62, 45], [21, 6], [45, 62]]
	for round_index in range(2):
		for step in seq:
			var result := _apply(state, int(step[0]), int(step[1]), &"", {"record_repetition": false})
			state = result.state
	assert_eq(state.ply, 8, "ходы сделаны")
	assert_eq(state.status, C.STATUS_ONGOING, "исход repetition не наступает")
	assert_eq(int(state.repetition_counts.get(initial_sig, 0)), 1, "счётчики не обновлялись")


func test_move_limit() -> void:
	# Мат на 100-м полуходе имеет приоритет над лимитом (4.3, 13.5 п.9).
	var mate_state := GameState.from_fen(FEN_WHITE_MATE)
	mate_state.ply = 99
	var mate_result := _apply(mate_state, 0, 56)
	assert_eq(mate_result.state.ply, 100, "ply = 100")
	assert_eq(mate_result.state.end_reason, C.END_REASON_CHECKMATE, "мат важнее лимита")
	# Лимит: не матующий ход на 100-м полуходе = поражение.
	var limit_state := GameState.from_fen(FEN_WHITE_MATE)
	limit_state.ply = 99
	var limit_result := _apply(limit_state, 6, 7)
	assert_eq(limit_result.state.end_reason, C.END_REASON_MOVE_LIMIT, "move_limit")
	assert_eq(limit_result.state.status, C.STATUS_BLACK_WON, "лимит = BLACK_WON")
	assert_true(_event_types(limit_result.events).has(GameEvents.MOVE_LIMIT_REACHED), "событие MoveLimitReached")
	# Граница: ply 99 (50-й ход белых) — игра продолжается.
	var boundary := GameState.from_fen(FEN_WHITE_MATE)
	boundary.ply = 98
	var boundary_result := _apply(boundary, 6, 7)
	assert_eq(boundary_result.state.ply, 99, "ply = 99")
	assert_eq(boundary_result.state.status, C.STATUS_ONGOING, "после 99-го полухода игра продолжается")


func test_apply_move_does_not_mutate() -> void:
	var state := GameState.from_standard()
	var board_before := state.board.duplicate()
	var pieces_before := {}
	for uid in state.pieces:
		pieces_before[uid] = state.pieces[uid].square
	var result := _apply(state, 12, 28)
	assert_true(result.state != state, "apply_move возвращает новый объект")
	assert_true(_board_eq(state.board, board_before), "входная доска не изменена")
	for uid in pieces_before:
		assert_eq(int(state.pieces[uid].square), int(pieces_before[uid]), "позиции фигур не изменены")
	assert_eq(state.ply, 0, "ply не изменён")
	assert_eq(state.side_to_move, C.WHITE, "сторона не изменена")
	assert_eq(state.castling, C.CASTLE_ALL, "права не изменены")
	assert_eq(state.ep_square, -1, "ep не изменён")
	assert_eq(state.repetition_counts.size(), 1, "repetition_counts не изменён")
	assert_eq(int(result.state.ply), 1, "у результата ply = 1")
	assert_eq(int(result.state.ep_square), 20, "у результата ep = e3")


func test_clone_deep_independence() -> void:
	var state := GameState.from_standard()
	# Инъекция тестовых данных во все вложенные контейнеры.
	state.usage[3] = {"abl": 2}
	state.side_usage[0] = {"glob": 1}
	state.heroes["king"] = {"xp": 3, "level": 2, "abilities": [&"king_swap"]}
	state.pending_drafts = [{"hero": "queen", "level": 2}]
	state.repetition_counts["fake_sig"] = 1
	var clone := state.clone()
	# Мутация клона — оригинал не должен измениться (16.5: разделяемые ссылки = баг).
	clone.usage[3]["abl"] = 9
	clone.side_usage[0]["glob"] = 9
	clone.heroes["king"]["xp"] = 9
	clone.heroes["king"]["abilities"].append(&"king_last_stand")
	clone.pending_drafts[0]["hero"] = "rook"
	clone.repetition_counts["fake_sig"] = 5
	clone.repetition_counts["extra"] = 1
	clone.board[0] = -1
	clone.pieces[_piece_uid_at(state, 0)].square = 63
	clone.pieces[_piece_uid_at(state, 0)].alive = false
	assert_eq(int(state.usage[3]["abl"]), 2, "usage не разделился")
	assert_eq(int(state.side_usage[0]["glob"]), 1, "side_usage не разделился")
	assert_eq(int(state.heroes["king"]["xp"]), 3, "heroes не разделились")
	assert_eq(state.heroes["king"]["abilities"].size(), 1, "abilities героя не разделились")
	assert_eq(str(state.pending_drafts[0]["hero"]), "queen", "pending_drafts не разделился")
	assert_eq(int(state.repetition_counts.get("fake_sig", 0)), 1, "repetition_counts не разделился")
	assert_false(state.repetition_counts.has("extra"), "новые ключи клона не попадают в оригинал")
	assert_eq(int(state.board[0]), _piece_uid_at(state, 0), "доска не разделилась")
	assert_eq(int(state.pieces[_piece_uid_at(state, 0)].square), 0, "PieceState не разделился")
	assert_true(state.pieces[_piece_uid_at(state, 0)].alive, "alive PieceState не разделился")


func test_serialization_roundtrip() -> void:
	var state := GameState.from_standard()
	state.usage[3] = {"abl": 2}
	state.side_usage[0] = {"glob": 1}
	state.heroes["king"] = {"xp": 3, "level": 2, "abilities": [&"king_swap"]}
	state.pending_drafts = [{"hero": "queen", "level": 2}]
	state.stage_index = 2
	var result := _apply(state, 12, 28)
	state = result.state
	# Round-trip через НАСТОЯЩИЙ JSON (требование 13.3: JSON-сериализуемость).
	var json_text := JSON.stringify(state.to_dict())
	var parsed = JSON.parse_string(json_text)
	assert_not_null(parsed, "to_dict сериализуется в JSON")
	var restored := GameState.from_dict(parsed)
	assert_true(_board_eq(restored.board, state.board), "доска round-trip")
	assert_eq(restored.pieces.size(), state.pieces.size(), "число фигур round-trip")
	for uid in state.pieces:
		var a: PieceState = state.pieces[uid]
		var b: PieceState = restored.pieces[uid]
		assert_eq(b.uid, a.uid, "uid round-trip")
		assert_eq(b.color, a.color, "color round-trip")
		assert_eq(b.type, a.type, "type round-trip")
		assert_eq(b.square, a.square, "square round-trip")
		assert_eq(b.alive, a.alive, "alive round-trip")
	assert_eq(restored.side_to_move, state.side_to_move, "side_to_move round-trip")
	assert_eq(restored.castling, state.castling, "castling round-trip")
	assert_eq(restored.ep_square, state.ep_square, "ep_square round-trip")
	assert_eq(restored.ply, state.ply, "ply round-trip")
	assert_eq(restored.move_limit_plies, state.move_limit_plies, "move_limit_plies round-trip")
	assert_eq(restored.status, state.status, "status round-trip")
	assert_eq(restored.winner, state.winner, "winner round-trip")
	assert_eq(restored.end_reason, state.end_reason, "end_reason round-trip")
	assert_eq(restored.stage_index, state.stage_index, "stage_index round-trip")
	assert_eq(restored.next_uid, state.next_uid, "next_uid round-trip")
	assert_eq(restored.repetition_counts.size(), state.repetition_counts.size(), "repetition_counts round-trip")
	assert_eq(int(restored.usage[3]["abl"]), 2, "usage round-trip")
	assert_eq(int(restored.side_usage[0]["glob"]), 1, "side_usage round-trip")
	assert_eq(int(restored.heroes["king"]["xp"]), 3, "heroes round-trip")
	assert_eq(restored.heroes["king"]["abilities"][0], &"king_swap", "abilities героя round-trip")
	assert_eq(str(restored.pending_drafts[0]["hero"]), "queen", "pending_drafts round-trip")
	assert_not_null(restored.last_move, "last_move round-trip")
	assert_eq(restored.last_move.from, state.last_move.from, "last_move.from")
	assert_eq(restored.last_move.to, state.last_move.to, "last_move.to")
	assert_eq(restored.last_move.piece_uid, state.last_move.piece_uid, "last_move.piece_uid")
	# Round-trip самого Move.
	var move := Move.new()
	move.from = 12
	move.to = 28
	move.piece_uid = 5
	move.promotion = &"queen"
	move.ability_id = &"king_double_step"
	move.flags = {"capture": true, "double_step": false, "castle_side": "K"}
	var move_restored := Move.from_dict(move.to_dict())
	assert_eq(move_restored.from, move.from, "Move.from")
	assert_eq(move_restored.to, move.to, "Move.to")
	assert_eq(move_restored.piece_uid, move.piece_uid, "Move.piece_uid")
	assert_eq(move_restored.promotion, move.promotion, "Move.promotion")
	assert_eq(move_restored.ability_id, move.ability_id, "Move.ability_id")
	assert_eq(bool(move_restored.flags["capture"]), true, "Move.flags.capture")
	assert_eq(str(move_restored.flags["castle_side"]), "K", "Move.flags.castle_side")


func test_fen_parse_and_errors() -> void:
	# Round-trip стандартной позиции и позиции с ep.
	assert_eq(GameState.from_fen(GameState.STANDARD_FEN).to_fen(), GameState.STANDARD_FEN, "FEN round-trip (стандарт)")
	var ep_state = GameState.from_fen(FEN_EP)
	assert_eq(ep_state.to_fen(), FEN_EP, "FEN round-trip (ep)")
	# Некорректные FEN — null + понятная ошибка в лог.
	assert_null(GameState.from_fen("rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR x KQkq - 0 1"), "неверная сторона хода")
	assert_null(GameState.from_fen("8/8/8/8/8/8/8/8 w - - 0 1"), "нет королей")
	assert_null(GameState.from_fen("4k3/K7/8/8/8/8/8/4K3 w - - 0 1"), "два белых короля")
	assert_null(GameState.from_fen("P3k3/8/8/8/8/8/8/4K3 w - - 0 1"), "пешка на последней горизонтали")
	assert_null(GameState.from_fen("z3k3/8/8/8/8/8/8/4K3 w - - 0 1"), "недопустимый символ расстановки")
	assert_null(GameState.from_fen("8/8/8/8/8/8/8 w - - 0 1"), "меньше 8 горизонталей")
	assert_null(GameState.from_fen("9k3/8/8/8/8/8/8/4K3 w - - 0 1"), "горизонталь шире 8 клеток")
	assert_null(GameState.from_fen("4k3/8/8/8/8/8/8/4K3 w - e4 0 1"), "ep-клетка не на горизонтали 3/6")
	assert_null(GameState.from_fen("4k3/8/8/8/8/8/8/4K3 w KQxq - 0 1"), "недопустимый символ прав")
	assert_null(GameState.from_fen("4k3/8/8/8/8/8/8/4K3 w - - x 1"), "нечисловой halfmove")


func test_legal_moves_determinism() -> void:
	var state := GameState.from_standard()
	var first := Rules.get_legal_moves(state)
	var second := Rules.get_legal_moves(state)
	assert_eq(first.size(), second.size(), "число ходов одинаково")
	for i in range(first.size()):
		assert_eq(second[i].from, first[i].from, "порядок отбора: from")
		assert_eq(second[i].to, first[i].to, "порядок отбора: to")
		assert_eq(second[i].piece_uid, first[i].piece_uid, "порядок отбора: uid")
		assert_eq(second[i].promotion, first[i].promotion, "порядок отбора: promotion")
		assert_eq(second[i].ability_id, first[i].ability_id, "порядок отбора: ability_id")


func test_illegal_move_rejected() -> void:
	var state := GameState.from_standard()
	var bad := Move.new()
	bad.from = 0
	bad.to = 8
	bad.piece_uid = _piece_uid_at(state, 0)
	var result := Rules.apply_move(state, bad)
	assert_true(result.state == state, "невалидный ход: state возвращён без изменений")
	assert_eq((result.events as Array).size(), 0, "невалидный ход: события пусты")


func test_capture_events() -> void:
	var state := GameState.from_fen(FEN_CAPTURE)
	var result := _apply(state, 18, 27)
	var types := _event_types(result.events)
	assert_true(types.has(GameEvents.MOVE_APPLIED), "MoveApplied при взятии")
	assert_true(types.has(GameEvents.PIECE_CAPTURED), "PieceCaptured при взятии")
	var captured_event: Dictionary = {}
	for e in result.events:
		if str(e.get("type", "")) == str(GameEvents.PIECE_CAPTURED):
			captured_event = e
	assert_eq(int(captured_event.get("square", -1)), 27, "клетка взятия")
	assert_eq(str(captured_event.get("captured_type", "")), "pawn", "тип взятой фигуры")
	assert_eq(int(captured_event.get("captured_color", -1)), C.BLACK, "цвет взятой фигуры")
	assert_eq(int(captured_event.get("capturing_uid", 0)), _piece_uid_at(state, 18), "capturing_uid")


func test_search_mode_options() -> void:
	# Режим поиска (process_progression=false): XP/черновики не появляются (заглушка M1).
	var state := GameState.from_standard()
	var result := _apply(state, 12, 28, &"", {"process_progression": false, "process_triggers": false})
	var new_state: GameState = result.state
	assert_true(new_state.pending_drafts.is_empty(), "черновиков нет")
	assert_eq(int(new_state.ply), 1, "ход применён")
	assert_eq(new_state.status, C.STATUS_ONGOING, "исход продолжается")
	assert_eq(new_state.ep_square, 20, "ep установлен и в режиме поиска")
