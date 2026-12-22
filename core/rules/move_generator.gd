# core/rules/move_generator.gd
# Генерация псевдо-ходов (SPECIFICATION.md, 13.4 п.1): базовые шаблоны типов
# фигур + рокировка (отдельная проверка) + взятие на проходе + превращения.
# Фильтрация легальности и сортировка — в rules.gd (избегает циклических
# зависимостей: move_generator -> attack_map/pattern/game_state, обратных нет).
#
# ЗАГОТОВКИ M2 (AbilitySystem):
#   - _ability_moves(state, piece, out): шаблоны способностей (slider с
#     ignore_blockers, leaper, swap, reform) — добавляются, если
#     usage[uid][ability_id] > 0 (или глобальный счётчик стороны для reform);
#   - _passes_immunity(state, move): фильтр иммунитетов (rook_knight_bane,
#     knight_phantom) — вызывает rules.gd перед apply.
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
		# TODO(M2): _ability_moves(state, piece, moves) — шаблоны способностей.
	return moves


static func _make_move(piece: PieceState, to: int, ability_id: StringName = &"") -> Move:
	var move := Move.new()
	move.from = piece.square
	move.to = to
	move.piece_uid = piece.uid
	move.ability_id = ability_id
	return move


static func _leaper_moves(state: GameState, piece: PieceState, pattern: Pattern, out: Array[Move]) -> void:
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
			if pattern.targets_empty_only or pattern.can_capture:
				out.append(_make_move(piece, target))
		else:
			var target_piece: PieceState = state.pieces[target_uid]
			if target_piece.color == piece.color:
				continue
			if not pattern.can_capture:
				continue
			var move := _make_move(piece, target)
			move.flags["capture"] = true
			out.append(move)


static func _slider_moves(state: GameState, piece: PieceState, pattern: Pattern, out: Array[Move]) -> void:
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
				if not pattern.targets_empty_only:
					out.append(_make_move(piece, target))
			else:
				var target_piece: PieceState = state.pieces[target_uid]
				if target_piece.color != piece.color and pattern.can_capture:
					var move := _make_move(piece, target)
					move.flags["capture"] = true
					out.append(move)
				break
			if pattern.max_range > 0 and step >= pattern.max_range:
				break
			# TODO(M2): pattern.ignore_blockers — продолжать обход сквозь фигуры.
			if pattern.ignore_blockers:
				continue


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
			# Взятие на проходе: на клетке-приземлении двойного хода должна стоять
			# вражеская пешка (защита от FEN-ов «осиротевшего» ep-клетка).
			var landing := target + 8 if C.rank_of(target) == 2 else target - 8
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
