# core/rules/rules.gd
# Публичный API правил (SPECIFICATION.md, 13.3/13.5):
#   - get_legal_moves(state) -> Array[Move] — детерминированная сортировка
#     (from, to, ability_id, promotion; 13.4 п.4); state НЕ мутируется.
#   - apply_move(state, move, options) -> {"state": GameState, "events": Array} —
#     НЕ мутирует входной state; конвейер 13.5 (валидация -> клон -> исполнение
#     -> progression/trigger-заглушки -> исход).
#   - perft(state, depth) -> int — подсчёт узлов для тестов; внутренний быстрый
#     путь make/unmake (те же правила, что и публичный API).
# Внутренний путь _apply_in_place/_undo_in_place мутирует состояние и
# восстанавливает его точно; публичный apply_move вызывает его на клоне.
class_name Rules
extends RefCounted

const C := preload("res://core/rules/constants.gd")


## Легальные ходы стороны хода (спецходы и превращения; в M1 — базовые).
static func get_legal_moves(state: GameState) -> Array[Move]:
	var work := state.clone()
	var pseudo := MoveGenerator.generate_pseudo_moves(work)
	var legal := _legal_moves_in_place(work, pseudo)
	legal.sort_custom(func(a: Move, b: Move) -> bool:
		return _move_less(a, b))
	return legal


static func _move_less(a: Move, b: Move) -> bool:
	var ka: Array = a.sort_key()
	var kb: Array = b.sort_key()
	for i in range(ka.size()):
		if ka[i] < kb[i]:
			return true
		if ka[i] > kb[i]:
			return false
	return false


## Конвейер применения хода (13.5). options: process_progression (bool, true),
## process_triggers (bool, true), record_repetition (bool, true).
## В M1 прогрессия/триггеры — заглушки (M2–M3), но параметры и их влияние на
## повторение/исход работают. Невалидный ход — push_error и неизменный state.
static func apply_move(state: GameState, move: Move, options: Dictionary = {}) -> Dictionary:
	var opts := {
		"process_progression": true,
		"process_triggers": true,
		"record_repetition": true,
	}
	opts.merge(options, true)
	# п.1: валидация хода.
	var legal := get_legal_moves(state)
	if not _contains_move(legal, move):
		push_error("Rules.apply_move: ход не найден среди легальных (from=%d, to=%d, uid=%d, promotion=%s, ability=%s)" % [
			move.from, move.to, move.piece_uid, str(move.promotion), str(move.ability_id),
		])
		return {"state": state, "events": []}
	# п.2–4: клон + исполнение (перемещение/взятие/рокировка/превращение, права, ep, ply, сторона).
	var new_state := state.clone()
	var info := _apply_in_place(new_state, move)
	var events: Array[Dictionary] = []
	events.append({"type": GameEvents.MOVE_APPLIED, "move": move.to_dict()})
	# События взятия/рокировки/превращения.
	if int(info["captured_uid"]) != -1:
		var captured: PieceState = new_state.pieces[int(info["captured_uid"])]
		events.append({
			"type": GameEvents.PIECE_CAPTURED,
			"captured_uid": captured.uid,
			"captured_type": str(captured.type),
			"captured_color": captured.color,
			"square": int(info["captured_square"]),
			"capturing_uid": move.piece_uid,
		})
		if move.flags.get("en_passant", false):
			events.append({
				"type": GameEvents.EN_PASSANT,
				"piece_uid": move.piece_uid,
				"to": move.to,
				"captured_square": int(info["captured_square"]),
			})
	if move.flags.has("castle_side"):
		events.append({
			"type": GameEvents.CASTLED,
			"color": new_state.pieces[move.piece_uid].color,
			"side": str(move.flags["castle_side"]),
		})
	if move.promotion != &"":
		events.append({
			"type": GameEvents.PROMOTED,
			"piece_uid": move.piece_uid,
			"new_type": str(move.promotion),
			"to": move.to,
		})
	# п.5: XP/черновики — TODO(M2/M3): XpSystem (заглушка; process_progression).
	# п.6/8: «Феникс»/«Последний рубеж» — TODO(M2): AbilitySystem (заглушка; process_triggers).
	# п.9: исход.
	_evaluate_outcome(new_state, opts, events)
	return {"state": new_state, "events": events}


## п.9: повторение (если включено) -> мат -> пат -> повторение >= 3 -> лимит.
## Ничья/пат/повторение/лимит = STATUS_BLACK_WON (13.3).
static func _evaluate_outcome(state: GameState, opts: Dictionary, events: Array[Dictionary]) -> void:
	if bool(opts["record_repetition"]):
		var sig := state.position_signature()
		state.repetition_counts[sig] = int(state.repetition_counts.get(sig, 0)) + 1
	var mover := state.side_to_move
	var opponent := C.BLACK if mover == C.WHITE else C.WHITE
	var pseudo := MoveGenerator.generate_pseudo_moves(state)
	var legal := _legal_moves_in_place(state, pseudo)
	var king_sq := state.get_king_square(mover)
	if legal.is_empty():
		if AttackMap.is_square_attacked(state, king_sq, opponent):
			# Мат: проигравший — тот, кто должен ходить.
			if mover == C.BLACK:
				state.status = C.STATUS_WHITE_WON
				state.winner = C.WHITE
			else:
				state.status = C.STATUS_BLACK_WON
				state.winner = C.BLACK
			state.end_reason = C.END_REASON_CHECKMATE
			events.append({"type": GameEvents.CHECK, "color": mover, "square": king_sq})
			events.append({"type": GameEvents.STAGE_WON, "winner": state.winner, "reason": str(state.end_reason)})
		else:
			state.status = C.STATUS_BLACK_WON
			state.winner = C.BLACK
			state.end_reason = C.END_REASON_STALEMATE
			events.append({"type": GameEvents.STALEMATE, "side_to_move": mover})
		return
	if AttackMap.is_square_attacked(state, king_sq, opponent):
		events.append({"type": GameEvents.CHECK, "color": mover, "square": king_sq})
	if bool(opts["record_repetition"]):
		var sig := state.position_signature()
		if int(state.repetition_counts.get(sig, 0)) >= 3:
			state.status = C.STATUS_BLACK_WON
			state.winner = C.BLACK
			state.end_reason = C.END_REASON_REPETITION
			events.append({"type": GameEvents.REPETITION_DRAW, "signature": sig})
			return
	if state.ply >= state.move_limit_plies:
		state.status = C.STATUS_BLACK_WON
		state.winner = C.BLACK
		state.end_reason = C.END_REASON_MOVE_LIMIT
		events.append({"type": GameEvents.MOVE_LIMIT_REACHED, "ply": state.ply})


## perft: число достижимых позиций на глубину depth (perft(0) = 1).
#  Терминальные позиции дают 0 продолжений автоматически.
static func perft(state: GameState, depth: int) -> int:
	if depth == 0:
		return 1
	var pseudo := MoveGenerator.generate_pseudo_moves(state)
	var legal := _legal_moves_in_place(state, pseudo)
	if depth == 1:
		return legal.size()
	var total := 0
	for move in legal:
		var undo := _apply_in_place(state, move)
		total += perft(state, depth - 1)
		_undo_in_place(state, undo)
	return total


## Фильтрация легальности на месте (make/unmake): состояние временно мутируется
## и полностью восстанавливается. King safety: после хода свой король не под шахом.
static func _legal_moves_in_place(state: GameState, pseudo: Array[Move]) -> Array[Move]:
	var legal: Array[Move] = []
	var mover := state.side_to_move
	var opponent := C.BLACK if mover == C.WHITE else C.WHITE
	var king_sq := state.get_king_square(mover)
	for move in pseudo:
		# TODO(M2): фильтр иммунитетов (AbilitySystem.filter_move_by_immunity):
		# rook_knight_bane, knight_phantom — запрещают только взятие конкретной фигуры.
		var undo := _apply_in_place(state, move)
		var piece: PieceState = state.pieces[move.piece_uid]
		var check_sq := move.to if piece.type == C.TYPE_KING else king_sq
		if not AttackMap.is_square_attacked(state, check_sq, opponent):
			legal.append(move)
		_undo_in_place(state, undo)
	return legal


static func _contains_move(legal: Array[Move], move: Move) -> bool:
	for m in legal:
		if m.from == move.from and m.to == move.to and m.piece_uid == move.piece_uid \
				and m.promotion == move.promotion and m.ability_id == move.ability_id:
			return true
	return false


## Применение хода НА МЕСТЕ (внутренний быстрый путь; публичный apply_move
## вызывает его на клоне). Возвращает запись для точного отката (_undo_in_place).
static func _apply_in_place(state: GameState, move: Move) -> Dictionary:
	var piece: PieceState = state.pieces[move.piece_uid]
	var undo := {
		"piece_uid": move.piece_uid,
		"from": move.from,
		"to": move.to,
		"captured_uid": -1,
		"captured_square": -1,
		"promoted": false,
		"piece_type_before": piece.type,
		"piece_usage_before": {},
		"castling_before": state.castling,
		"ep_before": state.ep_square,
		"side_before": state.side_to_move,
		"ply_before": state.ply,
		"last_move_before": state.last_move,
		"rook_from": -1,
		"rook_to": -1,
	}
	# Взятие (обычное или на проходе): снимаем цель, запоминаем клетку.
	if move.flags.get("capture", false):
		var captured_sq := move.to
		if move.flags.get("en_passant", false):
			captured_sq = move.to + 8 if C.rank_of(move.to) == 2 else move.to - 8
		var captured_uid: int = state.board[captured_sq]
		if captured_uid != -1:
			undo["captured_uid"] = captured_uid
			undo["captured_square"] = captured_sq
			state.board[captured_sq] = -1
			state.pieces[captured_uid].alive = false
	# Перемещение фигуры.
	state.board[move.from] = -1
	state.board[move.to] = move.piece_uid
	piece.square = move.to
	# Рокировка: ладья тоже переезжает.
	if move.flags.has("castle_side"):
		var home_rank := 0 if piece.color == C.WHITE else 7
		var rook_from := (home_rank << 3) | 7 if str(move.flags["castle_side"]) == "K" else (home_rank << 3) | 0
		var rook_to := (home_rank << 3) | 5 if str(move.flags["castle_side"]) == "K" else (home_rank << 3) | 3
		var rook_uid: int = state.board[rook_from]
		if rook_uid != -1:
			undo["rook_from"] = rook_from
			undo["rook_to"] = rook_to
			state.board[rook_from] = -1
			state.board[rook_to] = rook_uid
			state.pieces[rook_uid].square = rook_to
	# Превращение: новый тип; счётчики использований новой фигуры обнуляются (4.4).
	if move.promotion != &"":
		undo["promoted"] = true
		undo["piece_usage_before"] = piece.usage.duplicate(true)
		piece.type = move.promotion
		piece.usage.clear()
	# Права рокировки: ход короля — свои права; любой ход/взятие на углу — corresponding right.
	if piece.type == C.TYPE_KING:
		if piece.color == C.WHITE:
			state.castling &= ~(C.CASTLE_WHITE_KING | C.CASTLE_WHITE_QUEEN)
		else:
			state.castling &= ~(C.CASTLE_BLACK_KING | C.CASTLE_BLACK_QUEEN)
	for sq in [move.from, move.to]:
		match int(sq):
			0:
				state.castling &= ~C.CASTLE_WHITE_QUEEN
			7:
				state.castling &= ~C.CASTLE_WHITE_KING
			56:
				state.castling &= ~C.CASTLE_BLACK_QUEEN
			63:
				state.castling &= ~C.CASTLE_BLACK_KING
	# ep_square: только после двухклеточного хода пешки (иначе -1).
	if move.flags.get("double_step", false):
		state.ep_square = move.from + (Pattern.PAWN_FORWARD_WHITE if piece.color == C.WHITE else Pattern.PAWN_FORWARD_BLACK)
	else:
		state.ep_square = -1
	state.ply += 1
	state.side_to_move = C.BLACK if state.side_to_move == C.WHITE else C.WHITE
	state.last_move = move
	return undo


## Точный откат _apply_in_place (внутренний путь perft/фильтрации легальности).
static func _undo_in_place(state: GameState, undo: Dictionary) -> void:
	# Ладья при рокировке.
	if int(undo["rook_from"]) != -1:
		var rook_uid: int = state.board[int(undo["rook_to"])]
		state.board[int(undo["rook_to"])] = -1
		state.board[int(undo["rook_from"])] = rook_uid
		if rook_uid != -1:
			state.pieces[rook_uid].square = int(undo["rook_from"])
	# Перемещённая фигура — ВАЖНО: до восстановления взятой, иначе при обычном
	# взятии (captured_square == to) очистка board[to] сотрёт только что
	# восстановленную фигуру (ghost: alive=true, но клетки нет).
	var piece: PieceState = state.pieces[int(undo["piece_uid"])]
	state.board[int(undo["to"])] = -1
	state.board[int(undo["from"])] = int(undo["piece_uid"])
	piece.square = int(undo["from"])
	if bool(undo["promoted"]):
		piece.type = undo["piece_type_before"]
		piece.usage = undo["piece_usage_before"]
	# Взятая фигура (включая пешку на проходе).
	if int(undo["captured_uid"]) != -1:
		state.board[int(undo["captured_square"])] = int(undo["captured_uid"])
		state.pieces[int(undo["captured_uid"])].alive = true
	state.castling = int(undo["castling_before"])
	state.ep_square = int(undo["ep_before"])
	state.side_to_move = int(undo["side_before"])
	state.ply = int(undo["ply_before"])
	state.last_move = undo["last_move_before"]
