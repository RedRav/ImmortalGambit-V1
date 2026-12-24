# core/ai/evaluator.gd
# Оценочная функция (SPECIFICATION.md, 8.2): с точки зрения ЧЁРНЫХ
# (положительно — хорошо чёрным). eval = material + pst + mobility +
# king_safety + ability_value.
#
# tempo_noise НЕ внутри evaluate: шум применяется на КОРНЕ поиска (Search)
# для recruit/regular — иначе ломается точная симметрия «отражённая позиция ->
# противоположная оценка» (шум зависел бы от стороны хода/раскладки).
# Чистая функция: без сцен, autoload-ов, RNG и системного времени; не зависит
# от heroes/XP (оценивает только доску и способности фигур).
class_name Evaluator
extends RefCounted

const C := preload("res://core/rules/constants.gd")

## Материал (8.2, сантипешки); превращённая фигура — по новому типу.
const MATERIAL: Dictionary = {
	&"pawn": 100,
	&"knight": 320,
	&"bishop": 330,
	&"rook": 500,
	&"queen": 900,
	&"king": 0,
}

## Мобильность (8.2): +2 сантипешки за каждый доступный ход (кроме короля),
## с ограничением вклада на сторону. Считается по БАЗОВЫМ шаблонам (вклады
## способностей не учитываются — эвристика; способности покрывает
## ability_value, чтобы не удваивать вклад и не дорого не стоило).
const MOBILITY_PER_MOVE := 2
const MOBILITY_CAP_PER_SIDE := 40

## Ценность способностей (8.2): константа за неиспользованную одноразовую
## (активные per_piece — за фигуру; per_side/триггеры — один раз на сторону).
## Подобраны так, чтобы AI не жертвовал ферзя ради спецхода (900 >> 60).
const ABILITY_PER_PIECE := 20
const ABILITY_PER_SIDE := 30
const ABILITY_CAP_PER_SIDE := 60

## Безопасность короля (8.2): штраф за файлы без своего пешечного прикрытия
## и полностью открытые файлы (без пешек обеих сторон) в тройке файлов вокруг короля.
const KING_PENALTY_NO_PAWN := 10
const KING_PENALTY_OPEN_FILE := 15

## Упрощённые PST (симметричные слева-направо; первая строка — горизонталь 8).
## Белый: индекс (7-rank)*8+file; чёрный: rank*8+file (зеркало по вертикали, 8.2).
const PST_PAWN: Array[int] = [
	0, 0, 0, 0, 0, 0, 0, 0,
	50, 50, 50, 50, 50, 50, 50, 50,
	10, 10, 20, 30, 30, 20, 10, 10,
	5, 5, 10, 25, 25, 10, 5, 5,
	0, 0, 0, 20, 20, 0, 0, 0,
	5, -5, -10, 0, 0, -10, -5, 5,
	5, 10, 10, -20, -20, 10, 10, 5,
	0, 0, 0, 0, 0, 0, 0, 0,
]
const PST_KNIGHT: Array[int] = [
	-50, -40, -30, -30, -30, -30, -40, -50,
	-40, -20, 0, 0, 0, 0, -20, -40,
	-30, 0, 10, 15, 15, 10, 0, -30,
	-30, 5, 15, 20, 20, 15, 5, -30,
	-30, 0, 15, 20, 20, 15, 0, -30,
	-30, 5, 10, 15, 15, 10, 5, -30,
	-40, -20, 0, 5, 5, 0, -20, -40,
	-50, -40, -30, -30, -30, -30, -40, -50,
]
const PST_BISHOP: Array[int] = [
	-20, -10, -10, -10, -10, -10, -10, -20,
	-10, 0, 0, 0, 0, 0, 0, -10,
	-10, 0, 5, 10, 10, 5, 0, -10,
	-10, 5, 5, 10, 10, 5, 5, -10,
	-10, 0, 10, 10, 10, 10, 0, -10,
	-10, 10, 10, 10, 10, 10, 10, -10,
	-10, 5, 0, 0, 0, 0, 5, -10,
	-20, -10, -10, -10, -10, -10, -10, -20,
]
const PST_ROOK: Array[int] = [
	0, 0, 0, 0, 0, 0, 0, 0,
	5, 10, 10, 10, 10, 10, 10, 5,
	-5, 0, 0, 0, 0, 0, 0, -5,
	-5, 0, 0, 0, 0, 0, 0, -5,
	-5, 0, 0, 0, 0, 0, 0, -5,
	-5, 0, 0, 0, 0, 0, 0, -5,
	-5, 0, 0, 0, 0, 0, 0, -5,
	0, 0, 0, 5, 5, 0, 0, 0,
]
const PST_QUEEN: Array[int] = [
	-20, -10, -10, -5, -5, -10, -10, -20,
	-10, 0, 0, 0, 0, 0, 0, -10,
	-10, 0, 5, 5, 5, 5, 0, -10,
	-5, 0, 5, 5, 5, 5, 0, -5,
	0, 0, 5, 5, 5, 5, 0, -5,
	-10, 5, 5, 5, 5, 5, 0, -10,
	-10, 0, 5, 0, 0, 0, 0, -10,
	-20, -10, -10, -5, -5, -10, -10, -20,
]
const PST_KING: Array[int] = [
	-30, -40, -40, -50, -50, -40, -40, -30,
	-30, -40, -40, -50, -50, -40, -40, -30,
	-30, -40, -40, -50, -50, -40, -40, -30,
	-30, -40, -40, -50, -50, -40, -40, -30,
	-20, -30, -30, -40, -40, -30, -30, -20,
	-10, -20, -20, -20, -20, -20, -20, -10,
	20, 20, 0, 0, 0, 0, 20, 20,
	20, 30, 10, 0, 0, 10, 30, 20,
]

const PST_TABLES: Dictionary = {
	&"pawn": PST_PAWN,
	&"knight": PST_KNIGHT,
	&"bishop": PST_BISHOP,
	&"rook": PST_ROOK,
	&"queen": PST_QUEEN,
	&"king": PST_KING,
}

## Смещения прыжков (кэш; строится один раз — см. AttackMap).
static var _knight_offsets := PackedInt32Array()
static var _orthogonal_offsets := PackedInt32Array()
static var _diagonal_offsets := PackedInt32Array()


static func _ensure_offsets() -> void:
	if not _knight_offsets.is_empty():
		return
	_knight_offsets = Pattern.knight().offsets
	_orthogonal_offsets = Pattern.rook().offsets
	_diagonal_offsets = Pattern.bishop().offsets


## Оценка позиции с точки зрения чёрных (8.2). Положительно — хорошо чёрным.
static func evaluate(state: GameState) -> int:
	var score := 0
	score += _material_and_pst(state)
	score += _mobility(state)
	score += _king_safety(state)
	score += _ability_value(state)
	return score


## Значение PST фигуры (для упорядочивания ходов Search: спокойные по PST-выгоде).
static func pst_value(type: StringName, color: int, square: int) -> int:
	var table: Array = PST_TABLES.get(type, [])
	if table.is_empty():
		return 0
	var index: int
	if color == C.BLACK:
		index = square
	else:
		index = ((7 - C.rank_of(square)) << 3) | C.file_of(square)
	return int(table[index])


## ---------------------------------------------------------------------------
## Компоненты
## ---------------------------------------------------------------------------

## Материал + PST одним проходом по доске (с точки зрения чёрных).
static func _material_and_pst(state: GameState) -> int:
	_ensure_offsets()
	var board: Array[int] = state.board
	var pieces: Dictionary = state.pieces
	var score := 0
	for sq in range(64):
		var uid: int = board[sq]
		if uid == -1:
			continue
		var piece: PieceState = pieces[uid]
		var value: int = int(MATERIAL.get(piece.type, 0))
		var pst: int = pst_value(piece.type, piece.color, sq)
		if piece.color == C.BLACK:
			score += value + pst
		else:
			score -= value + pst
	return score


## Мобильность (8.2): базовые ходы обеих сторон (кроме короля), +2 cp за ход,
## не более MOBILITY_CAP_PER_SIDE на сторону. Пешка: вперёд/двойной/диагонали;
## превращение считается одним ходом (эвристика).
static func _mobility(state: GameState) -> int:
	_ensure_offsets()
	var board: Array[int] = state.board
	var pieces: Dictionary = state.pieces
	var black_moves := 0
	var white_moves := 0
	for sq in range(64):
		var uid: int = board[sq]
		if uid == -1:
			continue
		var piece: PieceState = pieces[uid]
		var count := _piece_mobility(state, piece, sq)
		if piece.color == C.BLACK:
			black_moves += count
		else:
			white_moves += count
	var black_score := mini(MOBILITY_PER_MOVE * black_moves, MOBILITY_CAP_PER_SIDE)
	var white_score := mini(MOBILITY_PER_MOVE * white_moves, MOBILITY_CAP_PER_SIDE)
	return black_score - white_score


## Число базовых ходов фигуры (без вклада способностей; король = 0).
static func _piece_mobility(state: GameState, piece: PieceState, sq: int) -> int:
	var board: Array[int] = state.board
	var pieces: Dictionary = state.pieces
	var f := C.file_of(sq)
	var r := C.rank_of(sq)
	match piece.type:
		C.TYPE_KING:
			return 0
		C.TYPE_PAWN:
			var dir := Pattern.PAWN_FORWARD_WHITE if piece.color == C.WHITE else Pattern.PAWN_FORWARD_BLACK
			var count := 0
			var one := sq + dir
			if one >= 0 and one < 64 and board[one] == -1:
				count += 1
				var start_rank := Pattern.PAWN_START_RANK_WHITE if piece.color == C.WHITE else Pattern.PAWN_START_RANK_BLACK
				if r == start_rank:
					var two := sq + dir * 2
					if two >= 0 and two < 64 and board[two] == -1:
						count += 1
			for df: int in [-1, 1]:
				var tf := f + df
				if tf < 0 or tf > 7:
					continue
				var target := (r + (1 if piece.color == C.WHITE else -1)) * 8 + tf
				if target < 0 or target >= 64:
					continue
				var target_uid: int = board[target]
				if target_uid != -1:
					var target_piece: PieceState = pieces[target_uid]
					if target_piece.color != piece.color:
						count += 1
			return count
		C.TYPE_KNIGHT:
			var count := 0
			for e in _knight_offsets:
				var tf := f + Pattern.df_of(e)
				var tr := r + Pattern.dr_of(e)
				if tf < 0 or tf > 7 or tr < 0 or tr > 7:
					continue
				var target_uid: int = board[(tr << 3) | tf]
				if target_uid == -1:
					count += 1
				else:
					var target_piece: PieceState = pieces[target_uid]
					if target_piece.color != piece.color:
						count += 1
			return count
		C.TYPE_BISHOP, C.TYPE_ROOK, C.TYPE_QUEEN:
			var rays: PackedInt32Array
			if piece.type == C.TYPE_BISHOP:
				rays = _diagonal_offsets
			elif piece.type == C.TYPE_ROOK:
				rays = _orthogonal_offsets
			else:
				rays = _orthogonal_offsets
			var count := 0
			for e in rays:
				var df := Pattern.df_of(e)
				var dr := Pattern.dr_of(e)
				var cf := f
				var cr := r
				while true:
					cf += df
					cr += dr
					if cf < 0 or cf > 7 or cr < 0 or cr > 7:
						break
					var target := (cr << 3) | cf
					var target_uid: int = board[target]
					if target_uid == -1:
						count += 1
						continue
					var target_piece: PieceState = pieces[target_uid]
					if target_piece.color != piece.color:
						count += 1
					break
			if piece.type == C.TYPE_QUEEN:
				for e in _diagonal_offsets:
					var df := Pattern.df_of(e)
					var dr := Pattern.dr_of(e)
					var cf := f
					var cr := r
					while true:
						cf += df
						cr += dr
						if cf < 0 or cf > 7 or cr < 0 or cr > 7:
							break
						var target := (cr << 3) | cf
						var target_uid: int = board[target]
						if target_uid == -1:
							count += 1
							continue
						var target_piece: PieceState = pieces[target_uid]
						if target_piece.color != piece.color:
							count += 1
						break
			return count
	return 0


## Безопасность короля (8.2): штраф за отсутствие пешечного прикрытия и
## открытые файлы в тройке файлов вокруг короля. Штраф своей короли снижает
## оценку своей стороны: штраф белых повышает оценку чёрных и наоборот.
static func _king_safety(state: GameState) -> int:
	var white_penalty := _king_penalty(state, C.WHITE)
	var black_penalty := _king_penalty(state, C.BLACK)
	return white_penalty - black_penalty


static func _king_penalty(state: GameState, color: int) -> int:
	var king_sq := state.get_king_square(color)
	if king_sq == -1:
		return 0
	var kf := C.file_of(king_sq)
	var penalty := 0
	for df: int in [-1, 0, 1]:
		var f := kf + df
		if f < 0 or f > 7:
			penalty += KING_PENALTY_NO_PAWN
			continue
		var own_pawn := false
		var any_pawn := false
		for r in range(8):
			var uid: int = state.board[(r << 3) | f]
			if uid == -1:
				continue
			var piece: PieceState = state.pieces[uid]
			if piece.type != C.TYPE_PAWN or not piece.alive:
				continue
			any_pawn = true
			if piece.color == color:
				own_pawn = true
		if not own_pawn:
			penalty += KING_PENALTY_NO_PAWN
		if not any_pawn:
			penalty += KING_PENALTY_OPEN_FILE
	return penalty


## Ценность способностей (8.2): неиспользованные одноразовые — константа за
## штуку (per_piece — за фигуру; per_side/триггеры — один раз на сторону),
## не более ABILITY_CAP_PER_SIDE. Пассивки (scope none) — 0.
static func _ability_value(state: GameState) -> int:
	if state.pieces_with_abilities == 0:
		return 0
	var black_val := 0
	var white_val := 0
	for uid in state.pieces:
		var piece: PieceState = state.pieces[uid]
		if not piece.alive or piece.abilities.is_empty():
			continue
		for ability in piece.abilities:
			var meta := AbilitySystem.get_ability_meta(ability)
			if meta.is_empty():
				continue
			if StringName(meta.get("scope", &"none")) != &"per_piece":
				continue
			if not AbilitySystem.is_available(state, piece, ability):
				continue
			if piece.color == C.BLACK:
				black_val += ABILITY_PER_PIECE
			else:
				white_val += ABILITY_PER_PIECE
	for color: int in [C.BLACK, C.WHITE]:
		var counters: Dictionary = state.side_usage.get(color, {})
		for ability in counters:
			if int(counters[ability]) <= 0:
				continue
			var meta := AbilitySystem.get_ability_meta(ability)
			if meta.is_empty():
				continue
			if StringName(meta.get("scope", &"none")) != &"per_side":
				continue
			if color == C.BLACK:
				black_val += ABILITY_PER_SIDE
			else:
				white_val += ABILITY_PER_SIDE
	return mini(black_val, ABILITY_CAP_PER_SIDE) - mini(white_val, ABILITY_CAP_PER_SIDE)
