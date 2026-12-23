# core/rules/ability_system.gd
# Реестр способностей (SPECIFICATION.md, 13.6): 30 обработчиков, привязанных
# к id; хуки get_move_contributions / filter_move_by_immunity / on_capture_xp /
# get_extra_attacks / after_move / get_status_text. «Магических» проверок по
# имени способности вне этого файла нет: генератор/карта атак/конвейер вызывают
# только хуки AbilitySystem.
#
# Зависимости: pattern/move_contribution/xp_award/events/constants и типы
# GameState/PieceState/Move. НЕ зависит от move_generator/attack_map/rules
# (аттакующих для «Последнего рубежа» передаёт Rules через ctx).
#
# Метро данных способностей (kind/scope/enemy_allowed) — источник для
# GameState.set_hero_abilities/set_piece_abilities (инициализация usage) и
# списания использований в Rules._apply_in_place.
class_name AbilitySystem
extends RefCounted

const C := preload("res://core/rules/constants.gd")

## Other heroes for cross-hero XP bonuses (5.2; king handled separately).
const _OTHER_HEROES: Array[StringName] = [&"queen", &"rook", &"bishop", &"knight", &"pawn"]

## Heroes other than the queen (queen_inspiration: mover = queen, 5.2).
const _NON_QUEEN_HEROES: Array[StringName] = [&"king", &"rook", &"bishop", &"knight", &"pawn"]

## Порядок возврата «Феникса» (6.2): d1, c1, e1, b1, f1, a1, g1, h1 (файлы 1-й горизонтали).
const _PHOENIX_ORDER: Array[int] = [3, 2, 4, 1, 5, 0, 6, 7]

## id -> {hero, kind, scope, enemy_allowed, handlers: {hook -> method name}}.
## Строится лениво (Callable-ы не могут быть const; см. _handler()).
static var _registry: Dictionary = {}
## Кэш шаблонов способностей (строится один раз).
static var _pattern_cache: Dictionary = {}
## Экземпляр-обработчик: хуки реестра — методы экземпляра (статические Callable
## к одноимённым методам класса в GDScript 2.0 выразить нельзя).
static var _handler_instance: AbilitySystem = null


## Все 30 id каталога (детерминированный порядок).
static func ability_ids() -> Array[StringName]:
	_ensure_registry()
	var result: Array[StringName] = []
	for id in _registry.keys():
		result.append(StringName(id))
	result.sort()
	return result


## Метаданные способности (hero/kind/scope/enemy_allowed/handlers) или {}.
static func get_ability_meta(id: StringName) -> Dictionary:
	_ensure_registry()
	return _registry.get(id, {})


## Scope способности: per_piece / per_side / none (&"" — неизвестна).
static func get_scope(id: StringName) -> StringName:
	var meta := get_ability_meta(id)
	if meta.is_empty():
		return &""
	return StringName(meta.get("scope", &"none"))


## Доступна ли способность фигуре прямо сейчас.
## Счётчики использований ЛЕНИВЫЕ: нет записи = способность не использовалась
## = доступна (эквивалентно инициализации usage=1 при выдаче); после списания
## запись = 0 = исчерпана. passive/trigger: достаточно наличия в списке.
static func is_available(state: GameState, piece: PieceState, id: StringName) -> bool:
	var meta := get_ability_meta(id)
	if meta.is_empty():
		return false
	var scope := StringName(meta.get("scope", &"none"))
	if scope == &"per_piece":
		var counters: Dictionary = state.usage.get(piece.uid, {})
		return not counters.has(id) or int(counters[id]) > 0
	if scope == &"per_side":
		return is_counter_available(state, piece.color, id)
	return true


## Доступен ли per_side-счётчик стороны. Счётчики стороны СТРОГИЕ (в отличие
## от ленивых per_piece): выдача (set_hero_abilities/set_piece_abilities)
## инициализирует запись = 1, поэтому «нет записи» = способность не выдавалась
## = недоступна (иначе триггер сработал бы в позиции без способностей вовсе).
static func is_counter_available(state: GameState, color: int, id: StringName) -> bool:
	var side_counters: Dictionary = state.side_usage.get(color, {})
	return side_counters.has(id) and int(side_counters[id]) > 0


## 13.6: дополнительные шаблоны/обмены фигуры (активные — только при
## usage > 0; пассивные Contribution-ы стросятся всегда, пока способность есть).
static func get_move_contributions(state: GameState, piece: PieceState) -> Array[MoveContribution]:
	_ensure_registry()
	var result: Array[MoveContribution] = []
	if piece.abilities.is_empty():
		return result
	for ability: StringName in piece.abilities:
		var entry: Dictionary = _registry.get(ability, {})
		if entry.is_empty():
			continue
		var handlers: Dictionary = entry.get("handlers", {})
		if not handlers.has(&"contributions"):
			continue
		if not is_available(state, piece, ability):
			continue
		var contributed: Array = _handler().call(handlers[&"contributions"], state, piece)
		result.append_array(contributed)
	return result


## 13.6: фильтр иммунитетов. true — ход разрешён; false — запрещён иммунитетом
## цели. Проверяются ТОЛЬКО взятия (обмены/ходы immune-фильтр не затрагивает);
## контроль клеток и шахи королю не меняются (13.4 п.2): иммунитеты не участвуют
## в карте атак.
static func filter_move_by_immunity(state: GameState, move: Move) -> bool:
	_ensure_registry()
	if not bool(move.flags.get("capture", false)):
		return true
	var target_uid: int = state.board[move.to]
	if target_uid == -1:
		return true
	var target: PieceState = state.pieces[target_uid]
	if target.abilities.is_empty():
		return true
	var attacker: PieceState = state.pieces[move.piece_uid]
	for ability: StringName in target.abilities:
		var entry: Dictionary = _registry.get(ability, {})
		if entry.is_empty():
			continue
		var handlers: Dictionary = entry.get("handlers", {})
		if not handlers.has(&"immunity"):
			continue
		if bool(_handler().call(handlers[&"immunity"], attacker.type, target)):
			return false
	return true


## 13.6: все XP-надбавки за взятие (БЕЗ базового XP; база — Rules.base_capture_xp).
## ctx (строит Rules.capture_xp_awards из состояния ДО хода):
##   is_capture: bool, mover_uid/mover_type/mover_color, from/to,
##   captured_type/captured_square, ability_id.
## mover_type — тип берущей ПОСЛЕ превращения (5.2: XP превращённой пешки —
## герою нового типа); abilities берущей — на момент состояния (до хода).
static func on_capture_xp(state: GameState, ctx: Dictionary) -> Array[XpAward]:
	_ensure_registry()
	var result: Array[XpAward] = []
	if not bool(ctx.get("is_capture", false)):
		return result
	var ids: Array = _registry.keys()
	ids.sort()
	for id in ids:
		var entry: Dictionary = _registry[id]
		var handlers: Dictionary = entry.get("handlers", {})
		if not handlers.has(&"xp"):
			continue
		var awards: Array = _handler().call(handlers[&"xp"], state, ctx)
		result.append_array(awards)
	return result


## 13.6: дополнительные атаки фигуры для карты атак (активные — только при
## usage > 0). Обмены/ghost_step/reform/forced_march клеток не атакуют (13.4).
static func get_extra_attacks(state: GameState, piece: PieceState) -> Array[int]:
	_ensure_registry()
	var result: Array[int] = []
	if piece.abilities.is_empty():
		return result
	for ability: StringName in piece.abilities:
		var entry: Dictionary = _registry.get(ability, {})
		if entry.is_empty():
			continue
		var handlers: Dictionary = entry.get("handlers", {})
		if not handlers.has(&"extra_attacks"):
			continue
		if not is_available(state, piece, ability):
			continue
		result.append_array(_handler().call(handlers[&"extra_attacks"], state, piece))
	return result


## 13.6: триггеры. ctx.phase: &"capture" (взятие: Феникс arm), &"start"
## (начало хода новой стороны: возврат Феникса), &"outcome" (Последний рубеж).
## ctx.events — Array[Dictionary] (добавляются события); для &"outcome" также
## ctx.attackers (Array[int] uid, строит AttackMap.attacking_pieces) и
## ctx.king_square. Вызывающий (Rules) фильтрует фазу/дешёвые гейты.
static func after_move(state: GameState, ctx: Dictionary) -> void:
	_ensure_registry()
	var ids: Array = _registry.keys()
	ids.sort()
	for id in ids:
		var entry: Dictionary = _registry[id]
		var handlers: Dictionary = entry.get("handlers", {})
		if not handlers.has(&"after_move"):
			continue
		_handler().call(handlers[&"after_move"], state, ctx)


## 13.6: текст для UI: остатки использований (per_piece/per_side).
static func get_status_text(state: GameState, piece: PieceState) -> String:
	_ensure_registry()
	if piece.abilities.is_empty():
		return ""
	var parts: Array[String] = []
	for ability: StringName in piece.abilities:
		var entry: Dictionary = _registry.get(ability, {})
		if entry.is_empty():
			continue
		var scope := StringName(entry.get("scope", &"none"))
		var text := str(ability)
		if scope == &"per_piece":
			var counters: Dictionary = state.usage.get(piece.uid, {})
			var left := 1 if not counters.has(ability) else int(counters[ability])
			text += " %d/1" % left
		elif scope == &"per_side":
			var side_counters: Dictionary = state.side_usage.get(piece.color, {})
			var s_left := int(side_counters.get(ability, 0))
			text += " %d/1" % s_left
		parts.append(text)
	return ", ".join(parts)


## ---------------------------------------------------------------------------
## Вспомогательные
## ---------------------------------------------------------------------------

static func _handler() -> AbilitySystem:
	if _handler_instance == null:
		_handler_instance = AbilitySystem.new()
	return _handler_instance


static func _ensure_registry() -> void:
	if not _registry.is_empty():
		return
	# Король.
	_register(&"king_double_step", &"king", &"active", &"per_piece", true,
		{&"contributions": &"_c_double_step", &"extra_attacks": &"_a_two_step"})
	_register(&"king_knight_escort", &"king", &"active", &"per_piece", true,
		{&"contributions": &"_c_knight_leap", &"extra_attacks": &"_a_knight"})
	_register(&"king_swap", &"king", &"active", &"per_piece", true,
		{&"contributions": &"_c_swap_any"})
	_register(&"king_last_stand", &"king", &"trigger", &"per_side", false,
		{&"after_move": &"_t_last_stand"})
	_register(&"king_royal_decree", &"king", &"passive", &"none", false,
		{&"xp": &"_x_royal_decree"})
	# Ферзь.
	_register(&"queen_knight_star", &"queen", &"active", &"per_piece", true,
		{&"contributions": &"_c_knight_leap", &"extra_attacks": &"_a_knight"})
	_register(&"queen_harvest", &"queen", &"passive", &"none", false,
		{&"xp": &"_x_harvest"})
	_register(&"queen_phoenix", &"queen", &"trigger", &"per_side", false,
		{&"after_move": &"_t_phoenix"})
	_register(&"queen_inspiration", &"queen", &"passive", &"none", false,
		{&"xp": &"_x_inspiration"})
	_register(&"queen_mirror_swap", &"queen", &"active", &"per_piece", true,
		{&"contributions": &"_c_swap_any_incl_king"})
	# Ладья.
	_register(&"rook_ram", &"rook", &"active", &"per_piece", true,
		{&"contributions": &"_c_ram", &"extra_attacks": &"_a_ram"})
	_register(&"rook_ghost_step", &"rook", &"active", &"per_piece", true,
		{&"contributions": &"_c_ghost"})
	_register(&"rook_bastion", &"rook", &"active", &"per_piece", true,
		{&"contributions": &"_c_swap_line"})
	_register(&"rook_siege", &"rook", &"passive", &"none", false,
		{&"xp": &"_x_siege"})
	_register(&"rook_knight_bane", &"rook", &"passive", &"none", true,
		{&"immunity": &"_i_knight_bane"})
	# Слон.
	_register(&"bishop_glide", &"bishop", &"active", &"per_piece", true,
		{&"contributions": &"_c_glide", &"extra_attacks": &"_a_king_adjacent"})
	_register(&"bishop_duelist", &"bishop", &"passive", &"none", false,
		{&"xp": &"_x_duelist"})
	_register(&"bishop_crosscut", &"bishop", &"active", &"per_piece", true,
		{&"contributions": &"_c_crosscut", &"extra_attacks": &"_a_orthogonal"})
	_register(&"bishop_leap", &"bishop", &"active", &"per_piece", true,
		{&"contributions": &"_c_knight_leap", &"extra_attacks": &"_a_knight"})
	_register(&"bishop_blessing", &"bishop", &"passive", &"none", false,
		{&"xp": &"_x_blessing"})
	# Конь.
	_register(&"knight_gambit", &"knight", &"active", &"per_piece", true,
		{&"contributions": &"_c_gambit", &"extra_attacks": &"_a_gambit"})
	_register(&"knight_raider", &"knight", &"passive", &"none", false,
		{&"xp": &"_x_raider"})
	_register(&"knight_circus", &"knight", &"active", &"per_piece", true,
		{&"contributions": &"_c_swap_knight"})
	_register(&"knight_phantom", &"knight", &"passive", &"none", true,
		{&"immunity": &"_i_phantom"})
	_register(&"knight_banner", &"knight", &"passive", &"none", false,
		{&"xp": &"_x_banner"})
	# Пешки.
	_register(&"pawn_forced_march", &"pawn", &"passive", &"none", true,
		{&"contributions": &"_c_march"})
	_register(&"pawn_bayonet", &"pawn", &"passive", &"none", true,
		{&"contributions": &"_c_bayonet", &"extra_attacks": &"_a_bayonet"})
	_register(&"pawn_veterans", &"pawn", &"passive", &"none", false,
		{&"xp": &"_x_veterans"})
	_register(&"pawn_reform", &"pawn", &"active", &"per_side", true,
		{&"contributions": &"_c_reform"})
	_register(&"pawn_phalanx", &"pawn", &"passive", &"none", false,
		{&"xp": &"_x_phalanx"})


static func _register(id: StringName, hero: StringName, kind: StringName, scope: StringName, enemy_allowed: bool, handlers: Dictionary) -> void:
	_registry[id] = {
		"hero": hero,
		"kind": kind,
		"scope": scope,
		"enemy_allowed": enemy_allowed,
		"handlers": handlers,
	}


## ---------------------------------------------------------------------------
## Шаблоны (кэш)
## ---------------------------------------------------------------------------

static func _cached(key: StringName, builder: Callable) -> Pattern:
	if not _pattern_cache.has(key):
		_pattern_cache[key] = builder.call()
	return _pattern_cache[key]


static func _build_two_step() -> Pattern:
	var p := Pattern.new()
	p.kind = Pattern.Kind.SLIDER
	p.offsets = Pattern.king().offsets
	p.max_range = 2
	return p


static func _build_knight() -> Pattern:
	return Pattern.knight()


static func _build_ram() -> Pattern:
	var p := Pattern.new()
	p.kind = Pattern.Kind.SLIDER
	p.offsets = Pattern.bishop().offsets
	p.max_range = 2
	return p


static func _build_ghost() -> Pattern:
	var p := Pattern.new()
	p.kind = Pattern.Kind.SLIDER
	p.offsets = Pattern.rook().offsets
	p.ignore_blockers = true
	p.can_move = true
	p.can_capture = false
	return p


static func _build_glide() -> Pattern:
	return Pattern.king()


static func _build_crosscut() -> Pattern:
	var p := Pattern.new()
	p.kind = Pattern.Kind.LEAPER
	p.offsets = Pattern.rook().offsets
	p.can_move = false
	p.can_capture = true
	return p


static func _build_gambit() -> Pattern:
	var p := Pattern.new()
	p.kind = Pattern.Kind.LEAPER
	p.offsets = PackedInt32Array([
		Pattern.enc(3, 1), Pattern.enc(1, 3), Pattern.enc(-3, 1), Pattern.enc(-1, 3),
		Pattern.enc(3, -1), Pattern.enc(1, -3), Pattern.enc(-3, -1), Pattern.enc(-1, -3),
	])
	return p


## ---------------------------------------------------------------------------
## Contributions (generate moves)
## ---------------------------------------------------------------------------

func _c_double_step(_state: GameState, _piece: PieceState) -> Array[MoveContribution]:
	var c := MoveContribution.new()
	c.ability_id = &"king_double_step"
	c.kind = MoveContribution.Kind.SLIDER
	c.pattern = _cached(&"double_step", _build_two_step)
	return [c]


func _c_knight_leap(_state: GameState, piece: PieceState) -> Array[MoveContribution]:
	var c := MoveContribution.new()
	c.ability_id = _ability_of(piece, [&"king_knight_escort", &"queen_knight_star", &"bishop_leap"])
	c.kind = MoveContribution.Kind.LEAPER
	c.pattern = _cached(&"knight", _build_knight)
	return [c]


func _c_swap_any(_state: GameState, _piece: PieceState) -> Array[MoveContribution]:
	var c := MoveContribution.new()
	c.ability_id = &"king_swap"
	c.kind = MoveContribution.Kind.SWAP
	c.swap_mode = &"any"
	return [c]


func _c_swap_any_incl_king(_state: GameState, _piece: PieceState) -> Array[MoveContribution]:
	var c := MoveContribution.new()
	c.ability_id = &"queen_mirror_swap"
	c.kind = MoveContribution.Kind.SWAP
	c.swap_mode = &"any_incl_king"
	return [c]


func _c_swap_line(_state: GameState, _piece: PieceState) -> Array[MoveContribution]:
	var c := MoveContribution.new()
	c.ability_id = &"rook_bastion"
	c.kind = MoveContribution.Kind.SWAP
	c.swap_mode = &"line"
	c.swap_path_free = true
	return [c]


func _c_swap_knight(_state: GameState, _piece: PieceState) -> Array[MoveContribution]:
	var c := MoveContribution.new()
	c.ability_id = &"knight_circus"
	c.kind = MoveContribution.Kind.SWAP
	c.swap_mode = &"knight"
	return [c]


func _c_ram(_state: GameState, _piece: PieceState) -> Array[MoveContribution]:
	var c := MoveContribution.new()
	c.ability_id = &"rook_ram"
	c.kind = MoveContribution.Kind.SLIDER
	c.pattern = _cached(&"ram", _build_ram)
	return [c]


func _c_ghost(_state: GameState, _piece: PieceState) -> Array[MoveContribution]:
	var c := MoveContribution.new()
	c.ability_id = &"rook_ghost_step"
	c.kind = MoveContribution.Kind.SLIDER
	c.pattern = _cached(&"ghost", _build_ghost)
	return [c]


func _c_glide(_state: GameState, _piece: PieceState) -> Array[MoveContribution]:
	var c := MoveContribution.new()
	c.ability_id = &"bishop_glide"
	c.kind = MoveContribution.Kind.LEAPER
	c.pattern = _cached(&"glide", _build_glide)
	return [c]


func _c_crosscut(_state: GameState, _piece: PieceState) -> Array[MoveContribution]:
	var c := MoveContribution.new()
	c.ability_id = &"bishop_crosscut"
	c.kind = MoveContribution.Kind.LEAPER
	c.pattern = _cached(&"crosscut", _build_crosscut)
	return [c]


func _c_gambit(_state: GameState, _piece: PieceState) -> Array[MoveContribution]:
	var c := MoveContribution.new()
	c.ability_id = &"knight_gambit"
	c.kind = MoveContribution.Kind.LEAPER
	c.pattern = _cached(&"gambit", _build_gambit)
	return [c]


func _c_march(_state: GameState, _piece: PieceState) -> Array[MoveContribution]:
	var c := MoveContribution.new()
	c.ability_id = &"pawn_forced_march"
	c.kind = MoveContribution.Kind.PAWN_STEP
	c.pawn_mode = &"march"
	return [c]


func _c_bayonet(_state: GameState, _piece: PieceState) -> Array[MoveContribution]:
	var c := MoveContribution.new()
	c.ability_id = &"pawn_bayonet"
	c.kind = MoveContribution.Kind.PAWN_STEP
	c.pawn_mode = &"forward"
	return [c]


func _c_reform(_state: GameState, _piece: PieceState) -> Array[MoveContribution]:
	var c := MoveContribution.new()
	c.ability_id = &"pawn_reform"
	c.kind = MoveContribution.Kind.PAWN_STEP
	c.pawn_mode = &"side"
	return [c]


func _ability_of(piece: PieceState, candidates: Array) -> StringName:
	for candidate: StringName in candidates:
		if piece.abilities.has(candidate):
			return candidate
	return candidates[0]


## ---------------------------------------------------------------------------
## Extra attacks (attack map)
## ---------------------------------------------------------------------------

func _a_two_step(state: GameState, piece: PieceState) -> Array[int]:
	var pattern := _cached(&"double_step", _build_two_step)
	return _ray_attacks(state, piece, pattern.offsets, 2)


func _a_knight(_state: GameState, piece: PieceState) -> Array[int]:
	return _offset_attacks(piece, _cached(&"knight", _build_knight).offsets)


func _a_ram(state: GameState, piece: PieceState) -> Array[int]:
	var pattern := _cached(&"ram", _build_ram)
	return _ray_attacks(state, piece, pattern.offsets, 2)


func _a_king_adjacent(_state: GameState, piece: PieceState) -> Array[int]:
	return _offset_attacks(piece, _cached(&"glide", _build_glide).offsets)


func _a_orthogonal(_state: GameState, piece: PieceState) -> Array[int]:
	return _offset_attacks(piece, _cached(&"crosscut", _build_crosscut).offsets)


func _a_gambit(_state: GameState, piece: PieceState) -> Array[int]:
	return _offset_attacks(piece, _cached(&"gambit", _build_gambit).offsets)


func _a_bayonet(_state: GameState, piece: PieceState) -> Array[int]:
	var result: Array[int] = []
	var dir := Pattern.PAWN_FORWARD_WHITE if piece.color == C.WHITE else Pattern.PAWN_FORWARD_BLACK
	var to := piece.square + dir
	if to >= 0 and to < C.BOARD_SIZE:
		result.append(to)
	return result


## Прыжковые атаки: все клетки в пределах доски (путь не проверяется).
func _offset_attacks(piece: PieceState, offsets: PackedInt32Array) -> Array[int]:
	var result: Array[int] = []
	var f := C.file_of(piece.square)
	var r := C.rank_of(piece.square)
	for e in offsets:
		var tf := f + Pattern.df_of(e)
		var tr := r + Pattern.dr_of(e)
		if tf < 0 or tf > 7 or tr < 0 or tr > 7:
			continue
		result.append((tr << 3) | tf)
	return result


## Лучевые атаки дистанции 1..max_range: клетка дистанции n доступна, если
## все промежуточные пусты (дистанция 1 — всегда).
func _ray_attacks(state: GameState, piece: PieceState, offsets: PackedInt32Array, max_range: int) -> Array[int]:
	var result: Array[int] = []
	var f := C.file_of(piece.square)
	var r := C.rank_of(piece.square)
	for e in offsets:
		var df := Pattern.df_of(e)
		var dr := Pattern.dr_of(e)
		var cf := f
		var cr := r
		for step in range(1, max_range + 1):
			cf += df
			cr += dr
			if cf < 0 or cf > 7 or cr < 0 or cr > 7:
				break
			var sq := (cr << 3) | cf
			result.append(sq)
			if state.board[sq] != -1:
				break
	return result


## ---------------------------------------------------------------------------
## Immunities
## ---------------------------------------------------------------------------

func _i_knight_bane(attacker_type: StringName, _target: PieceState) -> bool:
	return attacker_type == C.TYPE_KNIGHT


func _i_phantom(attacker_type: StringName, _target: PieceState) -> bool:
	return attacker_type == C.TYPE_PAWN


## ---------------------------------------------------------------------------
## XP-пассивки (5.2, 6.x). Возвращают НАДБАВКИ (не базовый XP).
## ---------------------------------------------------------------------------

func _x_royal_decree(state: GameState, ctx: Dictionary) -> Array[XpAward]:
	if StringName(ctx.get("mover_type", &"")) != C.TYPE_KING:
		return []
	if not _mover_has(state, ctx, &"king_royal_decree"):
		return []
	var result: Array[XpAward] = [XpAward.new(&"king", 2)]
	for hero: StringName in _OTHER_HEROES:
		result.append(XpAward.new(hero, 1))
	return result


func _x_harvest(state: GameState, ctx: Dictionary) -> Array[XpAward]:
	if StringName(ctx.get("mover_type", &"")) != C.TYPE_QUEEN:
		return []
	if not _mover_has(state, ctx, &"queen_harvest"):
		return []
	var captured: StringName = ctx.get("captured_type", &"")
	var amount := 3 if captured == C.TYPE_ROOK or captured == C.TYPE_QUEEN else 2
	return [XpAward.new(&"queen", amount)]


func _x_inspiration(state: GameState, ctx: Dictionary) -> Array[XpAward]:
	if StringName(ctx.get("mover_type", &"")) != C.TYPE_QUEEN:
		return []
	if not _mover_has(state, ctx, &"queen_inspiration"):
		return []
	var result: Array[XpAward] = []
	for hero: StringName in _NON_QUEEN_HEROES:
		result.append(XpAward.new(hero, 1))
	return result


func _x_siege(state: GameState, ctx: Dictionary) -> Array[XpAward]:
	if StringName(ctx.get("mover_type", &"")) != C.TYPE_ROOK:
		return []
	if not _mover_has(state, ctx, &"rook_siege"):
		return []
	var rank := C.rank_of(int(ctx.get("captured_square", -1)))
	var amount := 2 if rank >= 4 else 1
	return [XpAward.new(&"rook", amount)]


func _x_duelist(state: GameState, ctx: Dictionary) -> Array[XpAward]:
	if StringName(ctx.get("mover_type", &"")) != C.TYPE_BISHOP:
		return []
	if not _mover_has(state, ctx, &"bishop_duelist"):
		return []
	return [XpAward.new(&"bishop", 2)]


func _x_raider(state: GameState, ctx: Dictionary) -> Array[XpAward]:
	if StringName(ctx.get("mover_type", &"")) != C.TYPE_KNIGHT:
		return []
	if not _mover_has(state, ctx, &"knight_raider"):
		return []
	var rank := C.rank_of(int(ctx.get("to", -1)))
	var amount := 2 if rank >= 4 else 1
	return [XpAward.new(&"knight", amount)]


func _x_veterans(state: GameState, ctx: Dictionary) -> Array[XpAward]:
	if StringName(ctx.get("mover_type", &"")) != C.TYPE_PAWN:
		return []
	if not _mover_has(state, ctx, &"pawn_veterans"):
		return []
	return [XpAward.new(&"pawn", 1)]


func _x_blessing(state: GameState, ctx: Dictionary) -> Array[XpAward]:
	# Пока на доске есть хотя бы один слон цвета берущего с blessing — +1 пешкам
	# за ЛЮБОЕ взятие любой фигурой этого цвета (не удваивается).
	var color := int(ctx.get("mover_color", -1))
	for uid in state.pieces:
		var piece: PieceState = state.pieces[uid]
		if not piece.alive or piece.color != color or piece.type != C.TYPE_BISHOP:
			continue
		if piece.abilities.has(&"bishop_blessing"):
			return [XpAward.new(&"pawn", 1)]
	return []


func _x_banner(state: GameState, ctx: Dictionary) -> Array[XpAward]:
	if StringName(ctx.get("mover_type", &"")) != C.TYPE_KNIGHT:
		return []
	if not _mover_has(state, ctx, &"knight_banner"):
		return []
	return [XpAward.new(&"pawn", 1)]


func _x_phalanx(state: GameState, ctx: Dictionary) -> Array[XpAward]:
	if StringName(ctx.get("mover_type", &"")) != C.TYPE_PAWN:
		return []
	if not _mover_has(state, ctx, &"pawn_phalanx"):
		return []
	# Соседство ДО взятия: своя пешка ортогонально соседняя с клеткой берущей.
	var from_sq := int(ctx.get("from", -1))
	var color := int(ctx.get("mover_color", -1))
	for sq: int in _orthogonal_neighbors(from_sq):
		var uid: int = state.board[sq]
		if uid == -1:
			continue
		var piece: PieceState = state.pieces[uid]
		if piece.alive and piece.color == color and piece.type == C.TYPE_PAWN:
			return [XpAward.new(&"pawn", 1)]
	return []


func _mover_has(state: GameState, ctx: Dictionary, ability_id: StringName) -> bool:
	var mover_uid := int(ctx.get("mover_uid", -1))
	if not state.pieces.has(mover_uid):
		return false
	var mover: PieceState = state.pieces[mover_uid]
	return mover.abilities.has(ability_id)


func _orthogonal_neighbors(sq: int) -> Array[int]:
	var result: Array[int] = []
	if sq < 0 or sq >= C.BOARD_SIZE:
		return result
	var f := C.file_of(sq)
	var r := C.rank_of(sq)
	if f >= 1:
		result.append(sq - 1)
	if f <= 6:
		result.append(sq + 1)
	if r >= 1:
		result.append(sq - 8)
	if r <= 6:
		result.append(sq + 8)
	return result


## ---------------------------------------------------------------------------
## Триггеры (after_move)
## ---------------------------------------------------------------------------

func _t_phoenix(state: GameState, ctx: Dictionary) -> void:
	var phase := StringName(ctx.get("phase", &""))
	var events: Array = ctx.get("events", [])
	if phase == &"capture":
		# п.6: взят белый ферзь и счётчик Феникса не использован (авторитетен
		# счётчик стороны, а не список способностей фигуры).
		var captured_uid := int(ctx.get("captured_uid", -1))
		if captured_uid == -1 or not state.pieces.has(captured_uid):
			return
		var captured: PieceState = state.pieces[captured_uid]
		if captured.type != C.TYPE_QUEEN or captured.color != C.WHITE:
			return
		if not is_counter_available(state, C.WHITE, &"queen_phoenix"):
			return
		var side_counters: Dictionary = state.side_usage[C.WHITE]
		side_counters[&"queen_phoenix"] = int(side_counters[&"queen_phoenix"]) - 1
		state.side_usage[C.WHITE] = side_counters
		state.phoenix_pending = true
		state.phoenix_queen_uid = captured_uid
		events.append({
			"type": GameEvents.PHOENIX_ARMED,
			"queen_uid": captured_uid,
			"color": C.WHITE,
		})
	elif phase == &"start":
		# п.8: вернуть ферзь на первую свободную клетку 1-й горизонтали.
		if not state.phoenix_pending:
			return
		state.phoenix_pending = false
		var uid := state.phoenix_queen_uid
		state.phoenix_queen_uid = -1
		if not state.pieces.has(uid):
			return
		var queen: PieceState = state.pieces[uid]
		for file: int in _PHOENIX_ORDER:
			if state.board[file] == -1:
				state.board[file] = uid
				queen.square = file
				queen.alive = true
				events.append({
					"type": GameEvents.PHOENIX_RETURNED,
					"queen_uid": uid,
					"square": file,
				})
				return
		# Нет свободных клеток — не возвращается (флаг снят).


func _t_last_stand(state: GameState, ctx: Dictionary) -> void:
	if StringName(ctx.get("phase", &"")) != &"outcome":
		return
	if not is_counter_available(state, C.WHITE, &"king_last_stand"):
		return
	var side_counters: Dictionary = state.side_usage[C.WHITE]
	side_counters[&"king_last_stand"] = int(side_counters[&"king_last_stand"]) - 1
	state.side_usage[C.WHITE] = side_counters
	var attackers: Array = ctx.get("attackers", [])
	var events: Array = ctx.get("events", [])
	var removed_uids: Array[int] = []
	var removed_squares: Array[int] = []
	for uid in attackers:
		if not state.pieces.has(int(uid)):
			continue
		var piece: PieceState = state.pieces[int(uid)]
		if not piece.alive:
			continue
		removed_uids.append(piece.uid)
		removed_squares.append(piece.square)
		state.board[piece.square] = -1
		piece.alive = false
		# 4.4: снятая ладья на a8/h8 лишает чёрных соответствующего права.
		if piece.type == C.TYPE_ROOK and piece.color == C.BLACK:
			if piece.square == 56:
				state.castling &= ~C.CASTLE_BLACK_QUEEN
			elif piece.square == 63:
				state.castling &= ~C.CASTLE_BLACK_KING
	# 4.4: снятая пешка только что сделала двойной ход/марш — очистить ep.
	if state.ep_square != -1 and state.last_move != null:
		if bool(state.last_move.flags.get("double_step", false)) \
				and removed_uids.has(int(state.last_move.piece_uid)):
			state.ep_square = -1
	events.append({
		"type": GameEvents.LAST_STAND_TRIGGERED,
		"color": C.WHITE,
		"king_square": int(ctx.get("king_square", -1)),
		"removed_uids": removed_uids,
		"removed_squares": removed_squares,
	})