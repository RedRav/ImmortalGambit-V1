# core/rules/game_state.gd
# Состояние стадии (SPECIFICATION.md, 13.3): сериализуемое, без ссылок на сцены.
# Клонирование — полная глубокая копия ВСЕХ вложенных контейнеров (13.3, 16.5):
# разделяемые ссылки между клонами — критический баг.
# FEN-парсер/экспорт здесь же (задача M1 п.9); to_dict/from_dict — основной
# формат сохранения (battle_snapshot), FEN — для установки позиций и отладки.
class_name GameState
extends RefCounted

const C := preload("res://core/rules/constants.gd")

const STANDARD_FEN := "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
const SAVE_VERSION := 1

const _TYPE_TO_CHAR := {
	&"king": "K", &"queen": "Q", &"rook": "R", &"bishop": "B", &"knight": "N", &"pawn": "P",
}
const _CHAR_TO_TYPE := {
	"K": &"king", "Q": &"queen", "R": &"rook", "B": &"bishop", "N": &"knight", "P": &"pawn",
}

## 64 клетки, индекс 0 = a1 … 63 = h8; -1 = пусто, иначе uid фигуры.
var board: Array[int] = []
## uid -> PieceState; включает мёртвые фигуры стадии (нужно «Фениксу», см. piece_state.gd).
var pieces: Dictionary = {}
var side_to_move: int = 0
var castling: int = 0
## -1 или индекс клетки (взятие на проходе); ставится после двухклеточного хода.
var ep_square: int = -1
## Полуходы с начала стадии (4.3: лимит 100).
var ply: int = 0
var move_limit_plies: int = 100
## Сигнатура позиции -> число appearances (4.3; начальная позиция = 1 до первого хода).
var repetition_counts: Dictionary = {}
## hero_id -> {xp:int, level:int, abilities:Array[StringName]}; заполняется в M3B.
var heroes: Dictionary = {}
## piece_uid -> {ability_id -> int} — остатки использований (M2); в M1 пусто.
var usage: Dictionary = {}
## color -> {ability_id -> int} — глобальные счётчики стороны (M2); в M1 пусто.
var side_usage: Dictionary = {}
## [{hero, level}] — очередь черновиков (M3B); в M1 пуста.
var pending_drafts: Array = []
## Белый ферзь взят и должен вернуться в начале следующего хода белых (M2).
var phoenix_pending: bool = false
## uid белого ферзя, ожидающего возврата «Фениксом» (-1 — нет ожидания).
## Сериализуется и клонируется; в signature НЕ входит (флаг phoenix_pending
## между ходами не сохраняется: возврат выполняется в п.8 того же apply_move).
var phoenix_queen_uid: int = -1
## Счётчик фигур со НЕПУСТЫМ списком способностей (включая мёртвых): O(1)-гейт
## скана способностей в AttackMap/MoveGenerator (защита perft-производства).
## Пересчитывается recount_pieces_with_abilities() после любых выдач/превращений.
var pieces_with_abilities: int = 0
var stage_index: int = 0
## Constants.STATUS_*; ничьи = STATUS_BLACK_WON с причиной (13.3).
var status: int = 0
## Constants.WHITE / Constants.BLACK / -1 (нет победителя).
var winner: int = -1
## Constants.END_REASON_* (StringName).
var end_reason: StringName = &""
var last_move: Move = null
## Служебное: следующий выдаваемый uid (>= 1).
var next_uid: int = 1


static func from_standard() -> GameState:
	return from_fen(STANDARD_FEN)


## Разбор FEN; при ошибке — null и понятное сообщение в лог (push_error).
## Принимается 4–6 полей (halfmove/fullmove валидируются, но не хранятся:
## счётчик правил — ply; to_fen() экспортирует halfmove=0, fullmove от ply).
static func from_fen(fen: String) -> GameState:
	# error — Array (ссылочный тип): String в GDScript передаётся по значению.
	var error: Array[String] = []
	var state := _parse_fen(fen, error)
	if state != null:
		# 4.3: начальная позиция стадии учитывается в repetition_counts со значением 1.
		state.repetition_counts[state.position_signature()] = 1
		return state
	push_error("GameState.from_fen: %s (fen: '%s')" % [", ".join(error), fen])
	return null


static func _parse_fen(fen: String, error: Array) -> GameState:
	var fields := fen.strip_edges().split(" ", false)
	if fields.size() < 4 or fields.size() > 6:
		error.append("expected 4-6 fields, got %d" % fields.size())
		return null
	for i in range(4, fields.size()):
		if not _is_uint(fields[i]):
			error.append("field %d must be a non-negative integer: '%s'" % [i + 1, fields[i]])
			return null
	var state := GameState.new()
	state.board.resize(64)
	state.board.fill(-1)
	if not _parse_placement(fields[0], state, error):
		return null
	match fields[1]:
		"w":
			state.side_to_move = 0
		"b":
			state.side_to_move = 1
		_:
			error.append("side to move must be 'w' or 'b': '%s'" % fields[1])
			return null
	if not _parse_castling(fields[2], state, error):
		return null
	if not _parse_ep(fields[3], state, error):
		return null
	return state


static func _is_uint(text: String) -> bool:
	if text.is_empty():
		return false
	for c in text:
		if c < "0" or c > "9":
			return false
	return true


static func _parse_placement(text: String, state: GameState, error: Array) -> bool:
	var rows := text.split("/", false)
	if rows.size() != 8:
		error.append("placement must have 8 ranks, got %d" % rows.size())
		return false
	# Первая строка FEN — горизонталь 8 (наш rank_index 7).
	for i in range(rows.size()):
		var rank_index := 7 - i
		var file := 0
		for c in rows[i]:
			if c >= "1" and c <= "8":
				file += int(c)
				if file > 8:
					error.append("rank %d overflows 8 squares" % (rank_index + 1))
					return false
			elif _CHAR_TO_TYPE.has(c.to_upper()):
				if file >= 8:
					error.append("rank %d overflows 8 squares" % (rank_index + 1))
					return false
				var type: StringName = _CHAR_TO_TYPE[c.to_upper()]
				var color := 0 if c == c.to_upper() else 1
				# Пешки не на 1/8 горизонтали (проверка валидатора 14.1).
				if type == &"pawn" and (rank_index == 0 or rank_index == 7):
					error.append("pawn on rank %d" % (rank_index + 1))
					return false
				var piece := PieceState.new()
				piece.uid = state.next_uid
				state.next_uid += 1
				piece.color = color
				piece.type = type
				piece.square = (rank_index << 3) | file
				piece.alive = true
				state.pieces[piece.uid] = piece
				state.board[piece.square] = piece.uid
				file += 1
			else:
				error.append("invalid placement character '%s' in rank %d" % [c, rank_index + 1])
				return false
		if file != 8:
			error.append("rank %d has %d squares, expected 8" % [rank_index + 1, file])
			return false
	# Ровно один король каждого цвета (14.1).
	var kings := {0: 0, 1: 0}
	for uid in state.pieces:
		var piece: PieceState = state.pieces[uid]
		if piece.type == &"king":
			kings[piece.color] = int(kings[piece.color]) + 1
	if int(kings[0]) != 1 or int(kings[1]) != 1:
		error.append("expected exactly one king per color (white: %d, black: %d)" % [kings[0], kings[1]])
		return false
	return true


static func _parse_castling(text: String, state: GameState, error: Array) -> bool:
	if text == "-":
		state.castling = 0
		return true
	var seen := {}
	var rights := 0
	for c in text:
		var bit := 0
		match c:
			"K":
				bit = 1
			"Q":
				bit = 2
			"k":
				bit = 4
			"q":
				bit = 8
			_:
				error.append("invalid castling character '%s'" % c)
				return false
		if seen.has(c):
			error.append("duplicate castling right '%s'" % c)
			return false
		seen[c] = true
		rights |= bit
	state.castling = rights
	return true


static func _parse_ep(text: String, state: GameState, error: Array) -> bool:
	if text == "-":
		state.ep_square = -1
		return true
	if text.length() != 2:
		error.append("invalid ep square '%s'" % text)
		return false
	var file := text[0].to_lower().unicode_at(0) - "a".unicode_at(0)
	var rank_index := int(text[1]) - 1
	if file < 0 or file > 7 or rank_index < 0 or rank_index > 7:
		error.append("ep square out of board: '%s'" % text)
		return false
	# ep-клетка возможна только после двухклеточного хода: горизонтали 3 или 6.
	if rank_index != 2 and rank_index != 5:
		error.append("ep square must be on rank 3 or 6: '%s'" % text)
		return false
	state.ep_square = (rank_index << 3) | file
	return true


## Экспорт FEN (отладка/установка позиций). halfmove=0, fullmove — по ply:
## часы полуходов правилом не используются (4.3), точная сериализация — to_dict().
func to_fen() -> String:
	var rows: Array[String] = []
	for i in range(7, -1, -1):
		var row := ""
		var empty := 0
		for file in range(8):
			var uid: int = board[(i << 3) | file]
			if uid == -1:
				empty += 1
				continue
			if empty > 0:
				row += str(empty)
				empty = 0
			var piece: PieceState = pieces[uid]
			var ch: String = _TYPE_TO_CHAR[piece.type]
			row += ch if piece.color == 0 else ch.to_lower()
		if empty > 0:
			row += str(empty)
		rows.append(row)
	var castling_text := ""
	if castling & 1 != 0:
		castling_text += "K"
	if castling & 2 != 0:
		castling_text += "Q"
	if castling & 4 != 0:
		castling_text += "k"
	if castling & 8 != 0:
		castling_text += "q"
	if castling_text.is_empty():
		castling_text = "-"
	var ep_text := "-"
	if ep_square != -1:
		ep_text = "%c%d" % [char("a".unicode_at(0) + C.file_of(ep_square)), C.rank_of(ep_square) + 1]
	var fullmove := (ply >> 1) + 1
	return "%s %s %s %s 0 %d" % ["/".join(rows), "w" if side_to_move == 0 else "b", castling_text, ep_text, fullmove]


## Сигнатура позиции для повторений (4.3): расстановка и типы фигур, сторона хода,
## права рокировки, ep-клетка ТОЛЬКО если взятие на проходе реально возможно
## (пешка стороны хода может взять, и взятая пешка на месте), остатки использований
## одноразовых способностей (фигуры и сторона) и способности героев.
## Формат не менялся с M1; в M2 способности/остатки реально заполняются.
func position_signature() -> String:
	var placement := ""
	for sq in range(64):
		var uid: int = board[sq]
		if uid == -1:
			placement += "."
			continue
		var piece: PieceState = pieces[uid]
		var ch: String = _TYPE_TO_CHAR[piece.type]
		placement += ch if piece.color == 0 else ch.to_lower()
	var ep_part := "-"
	if _is_ep_capture_possible():
		ep_part = str(ep_square)
	# Остатки использований: детерминированный обход по uid/ключам (13.1 п.3).
	var usage_parts: Array[String] = []
	for uid in usage.keys():
		var counters: Dictionary = usage[uid]
		var keys: Array = counters.keys()
		keys.sort()
		for key in keys:
			usage_parts.append("%s:%s=%d" % [uid, key, counters[key]])
	for color in side_usage.keys():
		var side_counters: Dictionary = side_usage[color]
		var side_keys := side_counters.keys()
		side_keys.sort()
		for key in side_keys:
			usage_parts.append("side%d:%s=%d" % [color, key, side_counters[key]])
	for uid in pieces.keys():
		var piece: PieceState = pieces[uid]
		if not piece.alive:
			continue
		if not piece.abilities.is_empty() or not piece.usage.is_empty():
			var abilities := piece.abilities.duplicate()
			abilities.sort()
			usage_parts.append("p%d:[%s]{%s}" % [uid, ",".join(abilities), _dict_to_sorted_str(piece.usage)])
	var hero_parts: Array[String] = []
	for hero in heroes.keys():
		var data: Dictionary = heroes[hero]
		var hero_abilities: Array = (data.get("abilities", []) as Array).duplicate()
		hero_abilities.sort()
		hero_parts.append("%s:[%s]" % [hero, ",".join(hero_abilities)])
	usage_parts.sort()
	hero_parts.sort()
	return "%s|%d|%d|%s|%s|%s" % [placement, side_to_move, castling, ep_part, ";".join(usage_parts), ";".join(hero_parts)]


func _is_ep_capture_possible() -> bool:
	if ep_square == -1:
		return false
	var ep_rank := C.rank_of(ep_square)
	# Взятая пешка-«маршед» стоит за ep-клеткой со стороны ходившей пешки:
	# после хода БЕЛЫХ (двойной ход/марш) её берут чёрные (маршед на ep+8, чёрная
	# пешка с горизонтали ep_rank+1); после хода ЧЁРНЫХ — белые (маршед на ep-8,
	# пешка с горизонтали ep_rank-1). M2: ep-клетка может быть на любой горизонтали
	# 1–6 (pawn_forced_march), поэтому проверяем оба варианта взятия; цвет маршеда
	# отсекает лишние ветки (своей пешкой не берут).
	for capturer: int in [C.BLACK, C.WHITE]:
		var landing := ep_square + 8 if capturer == C.BLACK else ep_square - 8
		var landing_rank := C.rank_of(landing) if landing >= 0 and landing < C.BOARD_SIZE else -1
		if landing_rank < 0 or landing_rank > 7:
			continue
		var landing_uid: int = board[landing]
		if landing_uid == -1:
			continue
		var landing_piece: PieceState = pieces[landing_uid]
		if landing_piece.type != &"pawn" or landing_piece.color == capturer or not landing_piece.alive:
			continue
		var pawn_rank := ep_rank + 1 if capturer == C.BLACK else ep_rank - 1
		if pawn_rank < 0 or pawn_rank > 7:
			continue
		for delta: int in [-1, 1]:
			var file := C.file_of(ep_square) + delta
			if file < 0 or file > 7:
				continue
			var pawn_uid: int = board[(pawn_rank << 3) | file]
			if pawn_uid == -1:
				continue
			var pawn: PieceState = pieces[pawn_uid]
			if pawn.type == &"pawn" and pawn.color == capturer and pawn.alive:
				return true
	return false


static func _dict_to_sorted_str(data: Dictionary) -> String:
	var keys := data.keys()
	keys.sort()
	var parts: Array[String] = []
	for key in keys:
		parts.append("%s=%d" % [key, data[key]])
	return ",".join(parts)


## Полная глубокая копия (13.3): все вложенные контейнеры дублируются.
func clone() -> GameState:
	var copy := GameState.new()
	copy.board = board.duplicate()
	copy.pieces = {}
	for uid in pieces:
		var piece: PieceState = pieces[uid]
		copy.pieces[uid] = piece.clone()
	copy.side_to_move = side_to_move
	copy.castling = castling
	copy.ep_square = ep_square
	copy.ply = ply
	copy.move_limit_plies = move_limit_plies
	copy.repetition_counts = repetition_counts.duplicate()
	copy.heroes = _clone_heroes()
	copy.usage = usage.duplicate(true)
	copy.side_usage = side_usage.duplicate(true)
	copy.pending_drafts = pending_drafts.duplicate(true)
	copy.phoenix_pending = phoenix_pending
	copy.phoenix_queen_uid = phoenix_queen_uid
	copy.pieces_with_abilities = pieces_with_abilities
	copy.stage_index = stage_index
	copy.status = status
	copy.winner = winner
	copy.end_reason = end_reason
	copy.last_move = last_move.clone() if last_move != null else null
	copy.next_uid = next_uid
	return copy


func _clone_heroes() -> Dictionary:
	var result: Dictionary = {}
	for hero in heroes:
		var data: Dictionary = heroes[hero]
		var copy_data := data.duplicate(true)
		var abilities: Array = copy_data.get("abilities", [])
		var typed: Array[StringName] = []
		for ability in abilities:
			typed.append(StringName(str(ability)))
		copy_data["abilities"] = typed
		result[hero] = copy_data
	return result


## Сериализация в JSON-совместимый словарь (ключи — String, значения — JSON-типы).
func to_dict() -> Dictionary:
	var pieces_out: Dictionary = {}
	for uid in pieces:
		var piece: PieceState = pieces[uid]
		pieces_out[str(uid)] = piece.to_dict()
	var heroes_out: Dictionary = {}
	for hero in heroes:
		var data: Dictionary = heroes[hero]
		var abilities_out: Array[String] = []
		for ability in data.get("abilities", []):
			abilities_out.append(str(ability))
		heroes_out[str(hero)] = {
			"xp": int(data.get("xp", 0)),
			"level": int(data.get("level", 1)),
			"abilities": abilities_out,
		}
	var usage_out: Dictionary = {}
	for uid in usage:
		usage_out[str(uid)] = usage[uid].duplicate()
	var side_usage_out: Dictionary = {}
	for color in side_usage:
		side_usage_out[str(color)] = side_usage[color].duplicate()
	var repetition_out: Dictionary = {}
	for signature in repetition_counts:
		repetition_out[str(signature)] = int(repetition_counts[signature])
	return {
		"version": SAVE_VERSION,
		"board": board.duplicate(),
		"pieces": pieces_out,
		"next_uid": next_uid,
		"side_to_move": side_to_move,
		"castling": castling,
		"ep_square": ep_square,
		"ply": ply,
		"move_limit_plies": move_limit_plies,
		"repetition_counts": repetition_out,
		"heroes": heroes_out,
		"usage": usage_out,
		"side_usage": side_usage_out,
		"pending_drafts": pending_drafts.duplicate(true),
		"phoenix_pending": phoenix_pending,
		"phoenix_queen_uid": phoenix_queen_uid,
		"stage_index": stage_index,
		"status": status,
		"winner": winner,
		"end_reason": str(end_reason),
		"last_move": last_move.to_dict() if last_move != null else null,
	}


static func from_dict(data: Dictionary) -> GameState:
	var state := GameState.new()
	var board_data: Array = data.get("board", [])
	state.board.assign(board_data)
	state.pieces = {}
	var pieces_data: Dictionary = data.get("pieces", {})
	for uid_str in pieces_data:
		var piece := PieceState.from_dict(pieces_data[uid_str])
		state.pieces[int(uid_str)] = piece
	state.next_uid = int(data.get("next_uid", 1))
	state.side_to_move = int(data.get("side_to_move", 0))
	state.castling = int(data.get("castling", 0))
	state.ep_square = int(data.get("ep_square", -1))
	state.ply = int(data.get("ply", 0))
	state.move_limit_plies = int(data.get("move_limit_plies", 100))
	state.repetition_counts = {}
	var repetition_data: Dictionary = data.get("repetition_counts", {})
	for signature in repetition_data:
		state.repetition_counts[str(signature)] = int(repetition_data[signature])
	state.heroes = {}
	var heroes_data: Dictionary = data.get("heroes", {})
	for hero_str in heroes_data:
		var hero_data: Dictionary = heroes_data[hero_str]
		var typed: Array[StringName] = []
		for ability in hero_data.get("abilities", []):
			typed.append(StringName(str(ability)))
		state.heroes[str(hero_str)] = {
			"xp": int(hero_data.get("xp", 0)),
			"level": int(hero_data.get("level", 1)),
			"abilities": typed,
		}
	state.usage = {}
	var usage_data: Dictionary = data.get("usage", {})
	for uid_str in usage_data:
		var counters: Dictionary = {}
		for key in usage_data[uid_str]:
			counters[str(key)] = int(usage_data[uid_str][key])
		state.usage[int(uid_str)] = counters
	state.side_usage = {}
	var side_usage_data: Dictionary = data.get("side_usage", {})
	for color_str in side_usage_data:
		var counters: Dictionary = {}
		for key in side_usage_data[color_str]:
			counters[str(key)] = int(side_usage_data[color_str][key])
		state.side_usage[int(color_str)] = counters
	state.pending_drafts = (data.get("pending_drafts", []) as Array).duplicate(true)
	state.phoenix_pending = bool(data.get("phoenix_pending", false))
	state.phoenix_queen_uid = int(data.get("phoenix_queen_uid", -1))
	# Гейт скана способностей пересчитывается из загруженных фигур.
	state.recount_pieces_with_abilities()
	state.stage_index = int(data.get("stage_index", 0))
	state.status = int(data.get("status", 0))
	state.winner = int(data.get("winner", -1))
	state.end_reason = StringName(str(data.get("end_reason", "")))
	var last_move_data = data.get("last_move", null)
	state.last_move = Move.from_dict(last_move_data) if last_move_data != null else null
	return state


## uid фигуры на клетке или -1 (служебный хелпер для генераторов).
func piece_at(square_index: int) -> PieceState:
	var uid: int = board[square_index]
	if uid == -1:
		return null
	return pieces[uid]


## Клетка короля цвета или -1 (служебный хелпер).
func get_king_square(color: int) -> int:
	for sq in range(64):
		var uid: int = board[sq]
		if uid == -1:
			continue
		var piece: PieceState = pieces[uid]
		if piece.type == &"king" and piece.color == color:
			return sq
	return -1


## Пересчитать pieces_with_abilities (гейт скана способностей; 13.3).
## Вызывать после ЛЮБЫХ изменений abilities фигур (выдачи, превращения,
## from_dict). Мёртвые фигуры учитываются (overcount допустим: гейт лишь
## включает скан; недоучёт пропустил бы атаку способности).
func recount_pieces_with_abilities() -> void:
	var count := 0
	for uid in pieces:
		var piece: PieceState = pieces[uid]
		if not piece.abilities.is_empty():
			count += 1
	pieces_with_abilities = count


## Выдать способности героя (SPECIFICATION.md, раздел 6 промпта M2 п.1):
## всем ЖИВЫМ белым фигурам типа hero_id + запись в heroes[hero_id].abilities.
## Счётчики использований: per_piece ЛЕНИВЫЕ (нет записи = способность
## доступна, gated списком способностей фигуры), per_side СТРОГИЕ — выдача
## инициализирует side_usage[цвет][ability] = 1 для ВСЕГО списка (счётчик
## стороны авторитетен: «нет записи» = не выдавалась). Повторный вызов
## ОБНУЛЯЕТ per_piece-счётчики фигур героя и сбрасывает side_usage героя.
## В M2 heroes не содержит xp/level (M3B) — поля создаются нулевыми.
func set_hero_abilities(hero_id: StringName, abilities: Array) -> void:
	var typed: Array[StringName] = []
	for ability in abilities:
		typed.append(StringName(str(ability)))
	if not heroes.has(hero_id):
		heroes[hero_id] = {"xp": 0, "level": 1, "abilities": []}
	var hero_data: Dictionary = heroes[hero_id]
	hero_data["abilities"] = typed.duplicate()
	for uid in pieces:
		var piece: PieceState = pieces[uid]
		if piece.color != C.WHITE or not piece.alive or piece.type != hero_id:
			continue
		piece.abilities = typed.duplicate()
		# Обнуление per_piece-счётчиков (ленивая выдача: нет записи = доступна).
		usage.erase(uid)
	# per_side-счётчики стороны ИНИЦИАЛИЗИРУЮТСЯ для всего списка: счётчик
	# авторитетен (список фигур его не отражает), поэтому «нет записи» должно
	# означать «не выдавалась» (иначе триггер сработал бы без способности).
	if not side_usage.has(C.WHITE):
		side_usage[C.WHITE] = {}
	for ability in typed:
		side_usage[C.WHITE][StringName(str(ability))] = 1
	recount_pieces_with_abilities()


##ADDITIVE grant of a single ability to a hero (draft selection, M3B 5.3):
##append to heroes[hero].abilities (if not yet present) and to ALL surviving
##white pieces of the hero's type (future promotions get it through
##heroes[hero].abilities — rules.gd promotion). Unlike set_hero_abilities,
##the piece's existing abilities and per_piece usage counters are NOT reset
##(the new ability has no usage entry = available). The side counter is
##initialized strictly (side_usage[WHITE][ability] = 1 — as in set_hero_abilities).
func grant_hero_ability(hero_id: StringName, ability_id: StringName) -> void:
	var sn := StringName(str(ability_id))
	if sn == StringName(""):
		return
	if not heroes.has(hero_id):
		heroes[hero_id] = {"xp": 0, "level": 1, "abilities": []}
	var hero_data: Dictionary = heroes[hero_id]
	var hero_abilities: Array = hero_data.get("abilities", [])
	if not hero_abilities.has(sn):
		hero_abilities.append(sn)
		hero_data["abilities"] = hero_abilities
	for uid in pieces:
		var piece: PieceState = pieces[uid]
		if piece.color != C.WHITE or not piece.alive or piece.type != hero_id:
			continue
		if not piece.abilities.has(sn):
			piece.abilities.append(sn)
	if not side_usage.has(C.WHITE):
		side_usage[C.WHITE] = {}
	(side_usage[C.WHITE] as Dictionary)[sn] = 1
	recount_pieces_with_abilities()


## Точечная выдача способностей фигуре (чёрные/настройка стадии): target —
## КЛЕТКА (0..63), если она занята фигурой, иначе UID фигуры. Семантика
## per_piece/per_side — как в set_hero_abilities (счётчик стороны — цвет фигуры).
func set_piece_abilities(target: int, abilities: Array) -> bool:
	var piece: PieceState = null
	if target >= 0 and target < C.BOARD_SIZE:
		var uid: int = board[target]
		if uid != -1:
			piece = pieces[uid]
	if piece == null:
		if not pieces.has(target):
			return false
		piece = pieces[target]
	var typed: Array[StringName] = []
	for ability in abilities:
		typed.append(StringName(str(ability)))
	piece.abilities = typed.duplicate()
	# Обнуление per_piece-счётчиков (ленивая выдача: нет записи = доступна).
	usage.erase(piece.uid)
	# per_side-счётчики стороны — строго (см. set_hero_abilities).
	if not side_usage.has(piece.color):
		side_usage[piece.color] = {}
	for ability in typed:
		side_usage[piece.color][StringName(str(ability))] = 1
	recount_pieces_with_abilities()
	return true
