# core/rules/move_generator.gd
# Генерация псевдо-ходов (SPECIFICATION.md, 13.4 п.1): базовые шаблоны типов
# фигур + рокировка (отдельная проверка) + взятие на проходе + превращения
# + вклады способностей (AbilitySystem.get_move_contributions).
# Фильтрация легальности и сортировка — в rules.gd (избегает циклических
# зависимостей: move_generator -> ability_system/attack_map/pattern/game_state,
# обратных нет).
class_name MoveGenerator
extends RefCounted

const C := preload("res://core/rules/constants.gd")

static var _pattern_cache: Dictionary = {}


static func _patterns(type: StringName) -> Array:
	if _pattern_cache.is_empty():
		_pattern_cache[&"knight"] = [Pattern.knight()]
		_pattern_cache[&"king"] = [Pattern.king()]
		_pattern_cache[&"rook"] = [Pattern.rook()]
		_pattern_cache[&"bishop"] = [Pattern.bishop()]
		_pattern_cache[&"queen"] = [Pattern.queen()]
	return _pattern_cache.get(type, [])


## Все псевдо-ходы стороны хода (легальность проверяется фильтрацией в rules.gd).
static func generate_pseudo_moves(state: GameState) -> Array[Move]:
	var moves: Array[Move] = []
	var color := state.side_to_move
	for sq in range(C.BOARD_SIZE):
		var uid: int = state.board[sq]
		if uid == -1:
			continue
		var piece: PieceState = state.pieces[uid]
		if piece.color != color or not piece.alive:
			continue
		match piece.type:
			C.TYPE_PAWN:
				_pawn_moves(state, piece, moves)
			C.TYPE_KNIGHT, C.TYPE_KING, C.TYPE_ROOK, C.TYPE_BISHOP, C.TYPE_QUEEN:
				for pattern in _patterns(piece.type):
					if pattern.kind == Pattern.Kind.LEAPER:
						_leaper_moves(state, piece, pattern, moves)
					else:
						_slider_moves(state, piece, pattern, moves)
				if piece.type == C.TYPE_KING:
					_castle_moves(state, piece, moves)
		# O(1)-гейт: без способностей (perft/базовые стадии) скана нет вовсе.
		if state.pieces_with_abilities > 0:
			_ability_moves(state, piece, moves)
	return moves


static func _make_move(piece: PieceState, to: int, ability_id: StringName = &"") -> Move:
	var move := Move.new()
	move.from = piece.square
	move.to = to
	move.piece_uid = piece.uid
	move.ability_id = ability_id
	return move


static func _leaper_moves(state: GameState, piece: PieceState, pattern: Pattern, out: Array[Move], ability_id: StringName = &"") -> void:
	var f := C.file_of(piece.square)
	var r := C.rank_of(piece.square)
	for e in pattern.offsets:
		var tf := f + Pattern.df_of(e)
		var tr := r + Pattern.dr_of(e)
		if tf < 0 or tf > 7 or tr < 0 or tr > 7:
			continue
		var target := (tr << 3) | tf
		var target_uid: int = state.board[target]
		if target_uid == -1:
			if pattern.can_move:
				out.append(_make_move(piece, target, ability_id))
		else:
			var target_piece: PieceState = state.pieces[target_uid]
			if target_piece.color == piece.color:
				continue
			if not pattern.can_capture:
				continue
			var move := _make_move(piece, target, ability_id)
			move.flags["capture"] = true
			out.append(move)


static func _slider_moves(state: GameState, piece: PieceState, pattern: Pattern, out: Array[Move], ability_id: StringName = &"") -> void:
	var f := C.file_of(piece.square)
	var r := C.rank_of(piece.square)
	for e in pattern.offsets:
		var df := Pattern.df_of(e)
		var dr := Pattern.dr_of(e)
		var cf := f
		var cr := r
		var step := 0
		while true:
			cf += df
			cr += dr
			if cf < 0 or cf > 7 or cr < 0 or cr > 7:
				break
			step += 1
			var target := (cr << 3) | cf
			var target_uid: int = state.board[target]
			if target_uid == -1:
				if pattern.can_move:
					out.append(_make_move(piece, target, ability_id))
			elif pattern.ignore_blockers:
				# rook_ghost_step: проходит сквозь ЛЮБЫЕ фигуры (взятия нет).
				pass
			else:
				if pattern.can_capture:
					var target_piece: PieceState = state.pieces[target_uid]
					if target_piece.color != piece.color:
						var move := _make_move(piece, target, ability_id)
						move.flags["capture"] = true
						out.append(move)
				break
			if pattern.max_range > 0 and step >= pattern.max_range:
				break


static func _pawn_moves(state: GameState, piece: PieceState, out: Array[Move]) -> void:
	var is_white := piece.color == C.WHITE
	var dir := Pattern.PAWN_FORWARD_WHITE if is_white else Pattern.PAWN_FORWARD_BLACK
	var start_rank := Pattern.PAWN_START_RANK_WHITE if is_white else Pattern.PAWN_START_RANK_BLACK
	var promo_rank := Pattern.PAWN_PROMOTION_RANK_WHITE if is_white else Pattern.PAWN_PROMOTION_RANK_BLACK
	var f := C.file_of(piece.square)
	var r := C.rank_of(piece.square)
	# Ход вперёд на 1 (±8 не пересекает файлов, граница ловится диапазоном индекса).
	var one := piece.square + dir
	if one >= 0 and one < C.BOARD_SIZE and state.board[one] == -1:
		if C.rank_of(one) == promo_rank:
			_promotion_moves(state, piece, one, out, false)
		else:
			out.append(_make_move(piece, one))
			# Двойной ход только со стартовой горизонтали, если обе клетки пусты.
			if r == start_rank:
				var two := piece.square + dir * 2
				if two >= 0 and two < C.BOARD_SIZE and state.board[two] == -1:
					var double_move := _make_move(piece, two)
					double_move.flags["double_step"] = true
					out.append(double_move)
	# Взятия по диагонали вперёд + взятие на проходе.
	var target_rank := r + 1 if is_white else r - 1
	for df: int in [-1, 1]:
		var tf := f + df
		if tf < 0 or tf > 7 or target_rank < 0 or target_rank > 7:
			continue
		var target := (target_rank << 3) | tf
		var target_uid: int = state.board[target]
		if target_uid != -1:
			var target_piece: PieceState = state.pieces[target_uid]
			if target_piece.color == piece.color:
				continue
			if target_rank == promo_rank:
				_promotion_moves(state, piece, target, out, true)
			else:
				var capture := _make_move(piece, target)
				capture.flags["capture"] = true
				out.append(capture)
		elif target == state.ep_square:
			# Взятие на проходе: на клетке-приземлении двойного хода/марша должна
			# стоять вражеская пешка (защита от FEN-ов «осиротевшего» ep-клетка).
			# Маршед стоит за ep-клеткой со стороны ходившей пешки: чёрные берут
			# белого маршеда на target+8, белые — чёрного на target-8 (M2: ep-клетка
			# после pawn_forced_march может быть на любой горизонтали 1–6).
			var landing := target + 8 if piece.color == C.BLACK else target - 8
			if landing < 0 or landing >= C.BOARD_SIZE:
				continue
			var landing_uid: int = state.board[landing]
			if landing_uid == -1:
				continue
			var landing_piece: PieceState = state.pieces[landing_uid]
			if landing_piece.type != C.TYPE_PAWN or landing_piece.color == piece.color:
				continue
			var ep_move := _make_move(piece, target)
			ep_move.flags["capture"] = true
			ep_move.flags["en_passant"] = true
			out.append(ep_move)


static func _promotion_moves(state: GameState, piece: PieceState, target: int, out: Array[Move], is_capture: bool) -> void:
	for type in [C.TYPE_QUEEN, C.TYPE_ROOK, C.TYPE_BISHOP, C.TYPE_KNIGHT]:
		var move := _make_move(piece, target)
		move.promotion = type
		move.flags["promotion"] = true
		if is_capture:
			move.flags["capture"] = true
		out.append(move)


## Вклады способностей (13.4 п.1): шаблоны AbilitySystem раскрываются в ходы.
## Вызывается только при pieces_with_abilities > 0 (гейт в generate_pseudo_moves).
static func _ability_moves(state: GameState, piece: PieceState, out: Array[Move]) -> void:
	for contribution: MoveContribution in AbilitySystem.get_move_contributions(state, piece):
		match contribution.kind:
			MoveContribution.Kind.LEAPER:
				_leaper_moves(state, piece, contribution.pattern, out, contribution.ability_id)
			MoveContribution.Kind.SLIDER:
				_slider_moves(state, piece, contribution.pattern, out, contribution.ability_id)
			MoveContribution.Kind.SWAP:
				_swap_moves(state, piece, contribution, out)
			MoveContribution.Kind.PAWN_STEP:
				_pawn_step_moves(state, piece, contribution, out)


## Обмены местами (4.4: не взятия, не дают XP, не атакуют клетки).
## swap_mode: any (любая своя, кроме короля) / any_incl_king (любая своя) /
## line (своя на той же вертикали/горизонтали, путь свободен) /
## knight (своя на клетке хода коня).
static func _swap_moves(state: GameState, piece: PieceState, contribution: MoveContribution, out: Array[Move]) -> void:
	var f := C.file_of(piece.square)
	var r := C.rank_of(piece.square)
	for sq in range(C.BOARD_SIZE):
		var target_uid: int = state.board[sq]
		if target_uid == -1 or sq == piece.square:
			continue
		var target: PieceState = state.pieces[target_uid]
		if target.color != piece.color or not target.alive:
			continue
		match StringName(contribution.swap_mode):
			&"any":
				if target.type == C.TYPE_KING:
					continue
			&"any_incl_king":
				pass
			&"line":
				if C.file_of(sq) != f and C.rank_of(sq) != r:
					continue
				if contribution.swap_path_free and not _path_free(state, piece.square, sq):
					continue
			&"knight":
				var df := absi(C.file_of(sq) - f)
				var dr := absi(C.rank_of(sq) - r)
				if not ((df == 2 and dr == 1) or (df == 1 and dr == 2)):
					continue
		var move := _make_move(piece, sq, contribution.ability_id)
		move.flags["swap"] = true
		move.flags["swap_target_uid"] = target_uid
		out.append(move)


## Все промежуточные клетки между двумя клетками на одной линии пусты.
static func _path_free(state: GameState, from_sq: int, to_sq: int) -> bool:
	var f1 := C.file_of(from_sq)
	var r1 := C.rank_of(from_sq)
	var f2 := C.file_of(to_sq)
	var r2 := C.rank_of(to_sq)
	var df := signi(f2 - f1)
	var dr := signi(r2 - r1)
	var cf := f1 + df
	var cr := r1 + dr
	while cf != f2 or cr != r2:
		if state.board[(cr << 3) | cf] != -1:
			return false
		cf += df
		cr += dr
	return true


## Пешечные вклады способностей: march (2 вперёд), forward (штык), side (reform).
static func _pawn_step_moves(state: GameState, piece: PieceState, contribution: MoveContribution, out: Array[Move]) -> void:
	var is_white := piece.color == C.WHITE
	var dir := Pattern.PAWN_FORWARD_WHITE if is_white else Pattern.PAWN_FORWARD_BLACK
	var promo_rank := Pattern.PAWN_PROMOTION_RANK_WHITE if is_white else Pattern.PAWN_PROMOTION_RANK_BLACK
	var f := C.file_of(piece.square)
	match StringName(contribution.pawn_mode):
		&"march":
			# Форсированный марш: 2 вперёд с ЛЮБОЙ горизонтали, обе клетки пусты,
			# за доску нельзя; ставит double_step (ep); превращение возможно.
			var mid := piece.square + dir
			var to := piece.square + dir * 2
			if mid < 0 or mid >= C.BOARD_SIZE or to < 0 or to >= C.BOARD_SIZE:
				return
			if state.board[mid] != -1 or state.board[to] != -1:
				return
			if C.rank_of(to) == promo_rank:
				for type in [C.TYPE_QUEEN, C.TYPE_ROOK, C.TYPE_BISHOP, C.TYPE_KNIGHT]:
					var promo := _make_move(piece, to, contribution.ability_id)
					promo.promotion = type
					promo.flags["promotion"] = true
					promo.flags["double_step"] = true
					out.append(promo)
			else:
				var march := _make_move(piece, to, contribution.ability_id)
				march.flags["double_step"] = true
				out.append(march)
		&"forward":
			# Штык: взятие прямо вперёд (свою фигуру — нельзя; иммунитеты
			# фильтруются в rules.gd перед применением).
			var to := piece.square + dir
			if to < 0 or to >= C.BOARD_SIZE:
				return
			var to_uid: int = state.board[to]
			if to_uid == -1:
				return
			var target: PieceState = state.pieces[to_uid]
			if target.color == piece.color:
				return
			if C.rank_of(to) == promo_rank:
				for type in [C.TYPE_QUEEN, C.TYPE_ROOK, C.TYPE_BISHOP, C.TYPE_KNIGHT]:
					var promo := _make_move(piece, to, contribution.ability_id)
					promo.promotion = type
					promo.flags["promotion"] = true
					promo.flags["capture"] = true
					out.append(promo)
			else:
				var bayonet := _make_move(piece, to, contribution.ability_id)
				bayonet.flags["capture"] = true
				out.append(bayonet)
		&"side":
			# Перестроение: 1 влево/вправо/назад на ПУСТУЮ (только ход; per_side).
			var targets: Array[int] = []
			if f >= 1:
				targets.append(piece.square - 1)
			if f <= 6:
				targets.append(piece.square + 1)
			var back := piece.square - dir
			if back >= 0 and back < C.BOARD_SIZE:
				targets.append(back)
			for to in targets:
				if state.board[to] == -1:
					out.append(_make_move(piece, to, contribution.ability_id))


## Рокировка (4.1): право; король и ладья на исходных клетках; между ними пусто;
## король не под шахом и не проходит через атакованную клетку; b1/b8 может быть
## занята/атакована. Атака проверяется по позиции ДО рокировки.
static func _castle_moves(state: GameState, king_piece: PieceState, out: Array[Move]) -> void:
	var color := king_piece.color
	var opponent := C.BLACK if color == C.WHITE else C.WHITE
	var home_rank := 0 if color == C.WHITE else 7
	var king_sq := state.get_king_square(color)
	if king_sq == -1 or king_sq != (home_rank << 3) | 4:
		return
	if AttackMap.is_square_attacked(state, king_sq, opponent):
		return
	# Короткая: ладья на h-линии клетки, f/g пусты, f/g не атакованы.
	var k_right := C.CASTLE_WHITE_KING if color == C.WHITE else C.CASTLE_BLACK_KING
	if state.castling & k_right != 0:
		var rook_home := (home_rank << 3) | 7
		var f_sq := (home_rank << 3) | 5
		var g_sq := (home_rank << 3) | 6
		if state.board[rook_home] != -1 and state.board[f_sq] == -1 and state.board[g_sq] == -1:
			var rook: PieceState = state.pieces[state.board[rook_home]]
			if rook.type == C.TYPE_ROOK and rook.color == color \
					and not AttackMap.is_square_attacked(state, f_sq, opponent) \
					and not AttackMap.is_square_attacked(state, g_sq, opponent):
				var move := _make_move(king_piece, g_sq)
				move.flags["castle_side"] = "K"
				out.append(move)
	# Длинная: b/c/d пусты, c/d не атакованы (b — только пустая).
	var q_right := C.CASTLE_WHITE_QUEEN if color == C.WHITE else C.CASTLE_BLACK_QUEEN
	if state.castling & q_right != 0:
		var rook_home := (home_rank << 3) | 0
		var b_sq := (home_rank << 3) | 1
		var c_sq := (home_rank << 3) | 2
		var d_sq := (home_rank << 3) | 3
		if state.board[rook_home] != -1 and state.board[b_sq] == -1 and state.board[c_sq] == -1 and state.board[d_sq] == -1:
			var rook: PieceState = state.pieces[state.board[rook_home]]
			if rook.type == C.TYPE_ROOK and rook.color == color \
					and not AttackMap.is_square_attacked(state, c_sq, opponent) \
					and not AttackMap.is_square_attacked(state, d_sq, opponent):
				var move := _make_move(king_piece, c_sq)
				move.flags["castle_side"] = "Q"
				out.append(move)
