# core/rules/rules.gd
# Публичный API правил (SPECIFICATION.md, 13.3/13.5):
#   - get_legal_moves(state) -> Array[Move] — детерминированная сортировка
#     (from, to, ability_id, promotion; 13.4 п.4); state НЕ мутируется.
#   - apply_move(state, move, options) -> {"state": GameState, "events": Array} —
#     НЕ мутирует входной state; конвейер 13.5 (валидация -> клон -> исполнение
#     -> спецход/триггеры способностей -> исход).
#   - perft(state, depth) -> int — подсчёт узлов для тестов; внутренний быстрый
#     путь make/unmake (те же правила, что и публичный API).
#   - capture_xp_awards/base_capture_xp — расчёт XP за взятие (начисление
#     героям — XpSystem, M3B).
# Внутренний путь _apply_in_place/_undo_in_place мутирует состояние и
# восстанавливает его точно; публичный apply_move вызывает его на клоне.
class_name Rules
extends RefCounted

const C := preload("res://core/rules/constants.gd")


## Легальные ходы стороны хода (спецходы, обмены, превращения; immunity-фильтр).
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
## M2: спецходы/обмены/триггеры (Феникс, Последний рубеж) работают; прогрессия
## (XP/черновики) — M3B (параметр process_progression пока ни на что не влияет).
## Невалидный ход — push_error и неизменный state.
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
	# M2: события спецхода/обмена (13.1 п.5).
	if move.ability_id != &"":
		events.append({
			"type": GameEvents.SPECIAL_MOVE,
			"piece_uid": move.piece_uid,
			"ability_id": str(move.ability_id),
			"from": move.from,
			"to": move.to,
		})
	if bool(move.flags.get("swap", false)):
		events.append({
			"type": GameEvents.SWAP_APPLIED,
			"piece_uid": move.piece_uid,
			"target_uid": int(move.flags.get("swap_target_uid", -1)),
			"from": move.from,
			"to": move.to,
		})
	# п.5: XP/черновики (XpSystem, M3B): взятие белой фигурой при process_progression.
	# В поиске AI (process_progression=false) XP и черновики не начисляются.
	if bool(opts["process_progression"]) and int(info["captured_uid"]) != -1:
		_apply_capture_progression(state, move, new_state, int(info["captured_uid"]), events)
	# п.6: «Феникс» — триггер взятия белого ферзя (счётчик авторитетен).
	if bool(opts["process_triggers"]) and int(info["captured_uid"]) != -1:
		AbilitySystem.after_move(new_state, {
			"phase": &"capture",
			"captured_uid": int(info["captured_uid"]),
			"events": events,
		})
	# п.8: стартовые триггеры новой стороны (возврат Феникса) — ДО оценки исхода.
	if bool(opts["process_triggers"]) and new_state.phoenix_pending:
		AbilitySystem.after_move(new_state, {"phase": &"start", "events": events})
	# п.9: исход (включая «Последний рубеж» — внутри _evaluate_outcome).
	_evaluate_outcome(new_state, opts, events)
	return {"state": new_state, "events": events}


## Надбавки XP за взятие (5.2, 6.x; БЕЗ базового XP — см. base_capture_xp).
## state — состояние ДО хода, move — ход-взятие (валидация легальности не
## требуется). Сумма по героям — на вызывающем (XpSystem, M3B); порядок
## awards детерминирован (сортировка id в AbilitySystem.on_capture_xp).
static func capture_xp_awards(state: GameState, move: Move) -> Array[XpAward]:
	var awards: Array[XpAward] = []
	if not bool(move.flags.get("capture", false)):
		return awards
	var mover: PieceState = state.pieces[move.piece_uid]
	if mover == null:
		return awards
	var captured_sq := move.to
	if bool(move.flags.get("en_passant", false)):
		captured_sq = move.to + 8 if mover.color == C.BLACK else move.to - 8
	var captured_uid: int = state.board[captured_sq]
	if captured_uid == -1:
		return awards
	var captured: PieceState = state.pieces[captured_uid]
	var ctx := {
		"is_capture": true,
		"mover_uid": move.piece_uid,
		# 5.2: XP взятия превращённой пешки — герою НОВОГО типа.
		"mover_type": move.promotion if move.promotion != &"" else mover.type,
		"mover_color": mover.color,
		"from": move.from,
		"to": move.to,
		"captured_type": captured.type,
		"captured_square": captured_sq,
		"ability_id": move.ability_id,
	}
	return AbilitySystem.on_capture_xp(state, ctx)


## Базовый XP за взятие (5.2/16.5: пешка 2, конь/слон 3, ладья 5, ферзь 8;
## король — 0, его взятие завершает стадию). Начисление героям — M3B.
static func base_capture_xp(captured_type: StringName) -> int:
	match captured_type:
		C.TYPE_PAWN:
			return 2
		C.TYPE_KNIGHT, C.TYPE_BISHOP:
			return 3
		C.TYPE_ROOK:
			return 5
		C.TYPE_QUEEN:
			return 8
		_:
			return 0


## п.5 (M3B): XP за взятие белой фигурой. state_before — состояние ДО хода
## (capture_xp_awards читает доску до взятия и способности берущей); state_after
## — ПОСЛЕ хода (его героям начисляется XP). Базовый XP (5.2) — герою берущей
## фигуры (для превращённой пешки — новому типу); надбавки — AbilitySystem.
## on_capture_xp (включая кросс-геройские: указ/вдохновение/благословение/знамя).
## Начисление в порядке HERO_ORDER (5.2: детерминированный порядок очереди
## черновиков). Черновики НЕ разрешаются здесь (только станут в очередь).
static func _apply_capture_progression(state_before: GameState, move: Move, state_after: GameState, captured_uid: int, events: Array[Dictionary]) -> void:
	var mover: PieceState = state_before.pieces[move.piece_uid]
	if mover == null or mover.color != C.WHITE:
		return
	if not state_after.pieces.has(captured_uid):
		return
	var captured: PieceState = state_after.pieces[captured_uid]
	# Герой базового XP: превращённая пешка — тип НОВОГО типа (5.2).
	var mover_hero: StringName = move.promotion if move.promotion != &"" else mover.type
	var gains: Dictionary = {}
	var base := base_capture_xp(captured.type)
	if base > 0:
		gains[mover_hero] = int(gains.get(mover_hero, 0)) + base
	for award: XpAward in capture_xp_awards(state_before, move):
		gains[award.hero] = int(gains.get(award.hero, 0)) + award.amount
	for hero: StringName in XpSystem.HERO_ORDER:
		if gains.has(hero):
			XpSystem.add_xp(state_after, hero, int(gains[hero]), events)


## п.9: «Последний рубеж» (до сигнатуры — снятие фигур меняет позицию) ->
## повторение (если включено) -> мат -> пат -> повторение >= 3 -> лимит.
## Ничья/пат/повторение/лимит = STATUS_BLACK_WON (13.3).
static func _evaluate_outcome(state: GameState, opts: Dictionary, events: Array[Dictionary]) -> void:
	# п.9 (часть 1): если белые под матом и «Последний рубеж» доступен — потратить
	# способность, снять всех чёрных атакующих короля (4.4/13.5). Дешёвый гейт:
	# только за белых, только при остатке счётчика и шахе (иначе скана нет).
	if bool(opts["process_triggers"]) and state.side_to_move == C.WHITE:
		if AbilitySystem.is_counter_available(state, C.WHITE, &"king_last_stand"):
			var ls_king_sq := state.get_king_square(C.WHITE)
			if AttackMap.is_square_attacked(state, ls_king_sq, C.BLACK):
				var ls_pseudo := MoveGenerator.generate_pseudo_moves(state)
				var ls_legal := _legal_moves_in_place(state, ls_pseudo)
				if ls_legal.is_empty():
					var attackers := AttackMap.attacking_pieces(state, ls_king_sq, C.BLACK)
					if not attackers.is_empty():
						AbilitySystem.after_move(state, {
							"phase": &"outcome",
							"attackers": attackers,
							"king_square": ls_king_sq,
							"events": events,
						})
	# п.9 (часть 2): сигнатура итоговой позиции (после всех триггеров) и исход.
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


## Перепроверка исхода после ВНЕШНЕГО изменения состояния не через apply_move
## (напр., выдача способности из черновика ПОСЛЕ хода — 5.3: карта атак
## меняётся доп. атаками, но status устаревает — чёрные могут потерять все
## ходы при status=ONGOING). Повторения НЕ пересчитываются (позиция уже
## учтена в apply_move), триггеры не переигрываются (счётчики авторитетны;
## «Последний рубеж» — только за белых под шахом, здесь неприменим).
## События (шах/мат/пат/лимит) дописываются в переданный массив.
static func refresh_outcome(state: GameState, events: Array[Dictionary] = []) -> void:
	_evaluate_outcome(state, {"process_triggers": false, "record_repetition": false}, events)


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
## M2: фильтр иммунитетов (13.4 п.2) до применения; для обменов клетка короля
## ПЕРЕСЧИТЫВАЕТСЯ после применения (queen_mirror_swap/king_swap могут увести
## короля; обмен также меняет раскладку блоков на лучах к королю).
static func _legal_moves_in_place(state: GameState, pseudo: Array[Move]) -> Array[Move]:
	var legal: Array[Move] = []
	var mover := state.side_to_move
	var opponent := C.BLACK if mover == C.WHITE else C.WHITE
	var king_sq := state.get_king_square(mover)
	for move in pseudo:
		if not AbilitySystem.filter_move_by_immunity(state, move):
			continue
		var undo := _apply_in_place(state, move)
		var piece: PieceState = state.pieces[move.piece_uid]
		var check_sq := king_sq
		if piece.type == C.TYPE_KING:
			check_sq = move.to
		elif bool(move.flags.get("swap", false)):
			check_sq = state.get_king_square(mover)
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
## M2 (13.5 п.2-4): списание использования способности, обмены, выдача
## способностей при превращении.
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
		"piece_abilities_before": [],
		"state_usage_before": {},
		"consumed": null,
		"swap_target_uid": -1,
		"castling_before": state.castling,
		"ep_before": state.ep_square,
		"side_before": state.side_to_move,
		"ply_before": state.ply,
		"last_move_before": state.last_move,
		"rook_from": -1,
		"rook_to": -1,
		"pieces_with_abilities_before": state.pieces_with_abilities,
	}
	# Взятие (обычное или на проходе): снимаем цель, запоминаем клетку.
	# Маршед (double_step/forced_march) стоит за to со стороны ходившей пешки:
	# чёрные берут белого на to+8, белые — чёрного на to-8 (M2: ep на любой горизонтали).
	if move.flags.get("capture", false):
		var captured_sq := move.to
		if move.flags.get("en_passant", false):
			captured_sq = move.to + 8 if piece.color == C.BLACK else move.to - 8
		var captured_uid: int = state.board[captured_sq]
		if captured_uid != -1:
			undo["captured_uid"] = captured_uid
			undo["captured_square"] = captured_sq
			state.board[captured_sq] = -1
			state.pieces[captured_uid].alive = false
	# Обмен местами (4.4: не взятие; board и square меняются у ДВУХ фигур).
	if bool(move.flags.get("swap", false)):
		var target_uid: int = int(move.flags.get("swap_target_uid", -1))
		undo["swap_target_uid"] = target_uid
		if target_uid != -1 and state.pieces.has(target_uid):
			var target: PieceState = state.pieces[target_uid]
			state.board[move.from] = target_uid
			state.board[move.to] = move.piece_uid
			piece.square = move.to
			target.square = move.from
	else:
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
	# Превращение (13.5 п.3): новый тип; способности нового героя (белые) или
	# базовый набор (чёрные — MVP); счётчики использований новой фигуры — свежий
	# остаток per_piece-активных (4.4: обнулить старые).
	if move.promotion != &"":
		undo["promoted"] = true
		undo["piece_usage_before"] = piece.usage.duplicate(true)
		undo["piece_abilities_before"] = piece.abilities.duplicate()
		undo["state_usage_before"] = (state.usage.get(move.piece_uid, {}) as Dictionary).duplicate(true)
		piece.type = move.promotion
		piece.usage.clear()
		var granted: Array[StringName] = []
		if piece.color == C.WHITE:
			var hero_data: Dictionary = state.heroes.get(piece.type, {})
			for ability in hero_data.get("abilities", []):
				granted.append(StringName(str(ability)))
		piece.abilities = granted
		# 4.4: счётчики использований новой фигуры обнулены (ленивая выдача:
		# нет записи = способность доступна).
		state.usage.erase(move.piece_uid)
		state.recount_pieces_with_abilities()
	# Списывание использования активной способности (13.5 п.2). Ленивая
	# семантика: нет записи = остаток 1; после списания запись = 0 (откат
	# точный: «had» различает «не было записи» и «было 1»).
	if move.ability_id != &"":
		var scope := AbilitySystem.get_scope(move.ability_id)
		if scope == &"per_piece":
			var counters: Dictionary = state.usage.get(move.piece_uid, {})
			var was_present := counters.has(move.ability_id)
			var before_piece := int(counters[move.ability_id]) if was_present else 1
			undo["consumed"] = {
				"kind": &"per_piece",
				"uid": move.piece_uid,
				"ability": move.ability_id,
				"before": before_piece,
				"had": was_present,
			}
			counters[move.ability_id] = before_piece - 1
			state.usage[move.piece_uid] = counters
		elif scope == &"per_side":
			var side_counters: Dictionary = state.side_usage.get(piece.color, {})
			var side_was_present := side_counters.has(move.ability_id)
			var before_side := int(side_counters[move.ability_id]) if side_was_present else 1
			undo["consumed"] = {
				"kind": &"per_side",
				"color": piece.color,
				"ability": move.ability_id,
				"before": before_side,
				"had": side_was_present,
			}
			side_counters[move.ability_id] = before_side - 1
			state.side_usage[piece.color] = side_counters
	# Права рокировки: ход короля — свои права; любой ход/взятие на углу — corresponding right.
	if piece.type == C.TYPE_KING:
		if piece.color == C.WHITE:
			state.castling &= ~(C.CASTLE_WHITE_KING | C.CASTLE_WHITE_QUEEN)
		else:
			state.castling &= ~(C.CASTLE_BLACK_KING | C.CASTLE_BLACK_QUEEN)
	# 4.4: при обмене король-ЦЕЛЬ покидает исходную клетку — права цвета теряются.
	if bool(move.flags.get("swap", false)) and int(undo["swap_target_uid"]) != -1:
		var swapped: PieceState = state.pieces[int(undo["swap_target_uid"])]
		if swapped.type == C.TYPE_KING:
			if swapped.color == C.WHITE:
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
	# Обмен: вернуть фигуры на исходные клетки (порядок не важен — клетки разные).
	# ВАЖНО: apply поменял клетки МЕСТАМИ (piece.square=to, target.square=from),
	# поэтому откат восстанавливает square ИНВЕРТНО: piece->from, target->to
	# (иначе piece.square расходился с board — каскад мусора в генерации ходов).
	if int(undo["swap_target_uid"]) != -1:
		var target: PieceState = state.pieces[int(undo["swap_target_uid"])]
		state.board[int(undo["to"])] = int(undo["swap_target_uid"])
		state.board[int(undo["from"])] = int(undo["piece_uid"])
		piece.square = int(undo["from"])
		target.square = int(undo["to"])
	if bool(undo["promoted"]):
		piece.type = undo["piece_type_before"]
		piece.usage = undo["piece_usage_before"]
		piece.abilities = (undo["piece_abilities_before"] as Array[StringName]).duplicate()
		var usage_before: Dictionary = undo["state_usage_before"]
		if usage_before.is_empty():
			state.usage.erase(int(undo["piece_uid"]))
		else:
			state.usage[int(undo["piece_uid"])] = usage_before
	# Взятая фигура (включая пешку на проходе).
	if int(undo["captured_uid"]) != -1:
		state.board[int(undo["captured_square"])] = int(undo["captured_uid"])
		state.pieces[int(undo["captured_uid"])].alive = true
	# Списание использования способности (точный откат: «had» различает
	# «не было записи» и «было 1» — иначе сигнатура позиции отличалась бы).
	var consumed = undo.get("consumed", null)
	if consumed != null:
		if StringName(consumed["kind"]) == &"per_piece":
			var counters: Dictionary = state.usage.get(int(consumed["uid"]), {})
			if bool(consumed["had"]):
				counters[StringName(consumed["ability"])] = int(consumed["before"])
			else:
				counters.erase(StringName(consumed["ability"]))
			if counters.is_empty():
				state.usage.erase(int(consumed["uid"]))
			else:
				state.usage[int(consumed["uid"])] = counters
		else:
			var side_counters: Dictionary = state.side_usage.get(int(consumed["color"]), {})
			if bool(consumed["had"]):
				side_counters[StringName(consumed["ability"])] = int(consumed["before"])
			else:
				side_counters.erase(StringName(consumed["ability"]))
			if side_counters.is_empty():
				state.side_usage.erase(int(consumed["color"]))
			else:
				state.side_usage[int(consumed["color"])] = side_counters
	state.castling = int(undo["castling_before"])
	state.ep_square = int(undo["ep_before"])
	state.side_to_move = int(undo["side_before"])
	state.ply = int(undo["ply_before"])
	state.last_move = undo["last_move_before"]
	state.pieces_with_abilities = int(undo["pieces_with_abilities_before"])
