# core/rules/move.gd
# Ход (SPECIFICATION.md, 13.3): MUST быть JSON-сериализуем для логов/сохранения.
# promotion/ability_id пустые (&"") — базовый ход без способности.
# flags (String-ключи, JSON-типы значений):
#   "capture": bool       — ход-взятие (включая взятие на проходе);
#   "en_passant": bool    — взятие на проходе;
#   "double_step": bool   — двухклеточный ход пешки;
#   "castle_side": String — "K"/"Q" для рокировки;
#   "promotion": bool     — дублирует непустой promotion (для удобств presentation).
class_name Move
extends RefCounted

var from: int = -1
var to: int = -1
var piece_uid: int = 0
var promotion: StringName = &""
var ability_id: StringName = &""
var flags: Dictionary = {}


func clone() -> Move:
	var copy := Move.new()
	copy.from = from
	copy.to = to
	copy.piece_uid = piece_uid
	copy.promotion = promotion
	copy.ability_id = ability_id
	copy.flags = flags.duplicate(true)
	return copy


## Ключ сравнения ходов (валидация в apply_move, детерминированная сортировка):
## from, to, ability_id, promotion (13.4 п.4). castle_side производен от from/to.
func sort_key() -> Array:
	return [from, to, str(ability_id), str(promotion)]


func to_dict() -> Dictionary:
	var flags_out: Dictionary = {}
	for key in flags:
		flags_out[str(key)] = flags[key]
	return {
		"from": from,
		"to": to,
		"piece_uid": piece_uid,
		"promotion": str(promotion),
		"ability_id": str(ability_id),
		"flags": flags_out,
	}


static func from_dict(data: Dictionary) -> Move:
	var move := Move.new()
	move.from = int(data.get("from", -1))
	move.to = int(data.get("to", -1))
	move.piece_uid = int(data.get("piece_uid", 0))
	move.promotion = StringName(str(data.get("promotion", "")))
	move.ability_id = StringName(str(data.get("ability_id", "")))
	move.flags.clear()
	for key in data.get("flags", {}):
		move.flags[str(key)] = data.get("flags", {})[key]
	return move
