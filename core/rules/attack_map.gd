# core/rules/attack_map.gd
# Карта атак (SPECIFICATION.md, 13.4): is_square_attacked по ПСЕВДО-атакам всех
# фигур by_color, без проверки собственного короля атакующей стороны.
# M2: учитываются ДОП. атаки способностей (AbilitySystem.get_extra_attacks;
# гейт pieces_with_abilities — O(1) без способностей, perft не замедляется).
# Иммунитеты (rook_knight_bane, knight_phantom) атаку клетки НЕ убирают —
# они запрещают только взятие конкретной фигуры при генерации ходов.
#_attacking_pieces (piece-centric) нужен «Последнему рубежу» (снятие атакующих).
class_name AttackMap
extends RefCounted

const C := preload("res://core/rules/constants.gd")

static var _knight_offsets := PackedInt32Array()
static var _king_offsets := PackedInt32Array()
static var _orthogonal := PackedInt32Array()
static var _diagonal := PackedInt32Array()


static func _ensure_patterns() -> void:
	if not _knight_offsets.is_empty():
		return
	_knight_offsets = Pattern.knight().offsets
	_king_offsets = Pattern.king().offsets
	_orthogonal = Pattern.rook().offsets
	_diagonal = Pattern.bishop().offsets


## Атакуется ли клетка фигурами цвета by_color (пешки/кони/король/слайдеры
## + активные доп. атаки способностей).
static func is_square_attacked(state: GameState, square: int, by_color: int) -> bool:
	if square < 0 or square >= C.BOARD_SIZE:
		return false
	_ensure_patterns()
	var f := C.file_of(square)
	var r := C.rank_of(square)
	# Пешки: белая пешка с (r-1, f+1) бьёт клетку S = P+7; с (r-1, f-1) — S = P+9.
	# Чёрная пешка с (r+1, f-1) бьёт S = P-7; с (r+1, f+1) — S = P-9.
	# Обратный ход: S-7 — пешка с (r-1, f+1) (нужен f <= 6); S-9 — с (r-1, f-1) (нужен f >= 1).
	if by_color == C.WHITE:
		if r >= 1:
			if f <= 6 and _has(state, square - 7, C.WHITE, &"pawn"):
				return true
			if f >= 1 and _has(state, square - 9, C.WHITE, &"pawn"):
				return true
	else:
		if r <= 6:
			if f >= 1 and _has(state, square + 7, C.BLACK, &"pawn"):
				return true
			if f <= 6 and _has(state, square + 9, C.BLACK, &"pawn"):
				return true
	# Конь.
	for e in _knight_offsets:
		var tf := f + Pattern.df_of(e)
		var tr := r + Pattern.dr_of(e)
		if tf < 0 or tf > 7 or tr < 0 or tr > 7:
			continue
		if _has(state, (tr << 3) | tf, by_color, &"knight"):
			return true
	# Король (смежные клетки).
	for e in _king_offsets:
		var tf := f + Pattern.df_of(e)
		var tr := r + Pattern.dr_of(e)
		if tf < 0 or tf > 7 or tr < 0 or tr > 7:
			continue
		if _has(state, (tr << 3) | tf, by_color, &"king"):
			return true
	# Слайдеры: первый предмет на луче; ортогонали — ладья/ферзь, диагонали — слон/ферзь.
	for e in _orthogonal:
		if _ray_attacked(state, square, f, r, Pattern.df_of(e), Pattern.dr_of(e), by_color, [C.TYPE_ROOK, C.TYPE_QUEEN]):
			return true
	for e in _diagonal:
		if _ray_attacked(state, square, f, r, Pattern.df_of(e), Pattern.dr_of(e), by_color, [C.TYPE_BISHOP, C.TYPE_QUEEN]):
			return true
	# M2: доп. атаки способностей (pawn_bayonet, king_double_step и т.п.);
	# учитываются только АКТИВНЫЕ шаблоны с оставшимся использованием
	# (гейт внутри AbilitySystem.is_available). Иммунитеты атаку НЕ убирают.
	if state.pieces_with_abilities > 0:
		for uid in state.pieces:
			var piece: PieceState = state.pieces[uid]
			if not piece.alive or piece.color != by_color or piece.abilities.is_empty():
				continue
			var extra: Array[int] = AbilitySystem.get_extra_attacks(state, piece)
			if extra.has(square):
				return true
	return false


## Все ЖИВЫЕ фигуры цвета by_color, атакующие клетку (piece-centric; для
## «Последнего рубежа»). Семантика совпадает с is_square_attacked (включая
## доп. атаки способностей), но возвращает uid атакующих. Редкий путь —
## реализован отдельно от оптимизированного is_square_attacked.
static func attacking_pieces(state: GameState, square: int, by_color: int) -> Array[int]:
	var result: Array[int] = []
	if square < 0 or square >= C.BOARD_SIZE:
		return result
	_ensure_patterns()
	for uid in state.pieces:
		var piece: PieceState = state.pieces[uid]
		if not piece.alive or piece.color != by_color or piece.square == -1:
			continue
		if state.board[piece.square] != uid:
			continue  # фигура не на доске
		if _piece_attacks(state, piece, square):
			result.append(uid)
	return result


## Атакует ли конкретная фигура клетку (базовые шаблоны типа + доп. атаки).
static func _piece_attacks(state: GameState, piece: PieceState, square: int) -> bool:
	var f := C.file_of(square)
	var r := C.rank_of(square)
	var pf := C.file_of(piece.square)
	var pr := C.rank_of(piece.square)
	var df := f - pf
	var dr := r - pr
	match piece.type:
		C.TYPE_PAWN:
			var forward := 1 if piece.color == C.WHITE else -1
			if dr == forward and absi(df) == 1:
				return true
		C.TYPE_KNIGHT:
			if (absi(df) == 2 and absi(dr) == 1) or (absi(df) == 1 and absi(dr) == 2):
				return true
		C.TYPE_KING:
			if absi(df) <= 1 and absi(dr) <= 1 and (df != 0 or dr != 0):
				return true
		C.TYPE_ROOK, C.TYPE_BISHOP, C.TYPE_QUEEN:
			if df == 0 and dr == 0:
				return false
			var is_orth := df == 0 or dr == 0
			var is_diag := absi(df) == absi(dr)
			var aligned := false
			if piece.type == C.TYPE_ROOK or piece.type == C.TYPE_QUEEN:
				aligned = aligned or is_orth
			if piece.type == C.TYPE_BISHOP or piece.type == C.TYPE_QUEEN:
				aligned = aligned or is_diag
			if not aligned:
				return false
			var sdf := signi(df)
			var sdr := signi(dr)
			var cf := pf + sdf
			var cr := pr + sdr
			while cf != f or cr != r:
				if state.board[(cr << 3) | cf] != -1:
					return false
				cf += sdf
				cr += sdr
			return true
		_:
			return false
	# Доп. атаки способностей (активные — с учётом остатка использований).
	if state.pieces_with_abilities > 0 and not piece.abilities.is_empty():
		var extra: Array[int] = AbilitySystem.get_extra_attacks(state, piece)
		if extra.has(square):
			return true
	return false


static func _has(state: GameState, square: int, color: int, type: StringName) -> bool:
	var uid: int = state.board[square]
	if uid == -1:
		return false
	var piece: PieceState = state.pieces[uid]
	return piece.alive and piece.color == color and piece.type == type


static func _ray_attacked(state: GameState, from_square: int, f: int, r: int, df: int, dr: int, by_color: int, types: Array) -> bool:
	var cf := f
	var cr := r
	while true:
		cf += df
		cr += dr
		if cf < 0 or cf > 7 or cr < 0 or cr > 7:
			return false
		var uid: int = state.board[(cr << 3) | cf]
		if uid == -1:
			continue
		var piece: PieceState = state.pieces[uid]
		if not piece.alive:
			continue
		if piece.color == by_color and types.has(piece.type):
			return true
		return false
	return false
