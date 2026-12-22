# core/rules/piece_state.gd
# Состояние фигуры (SPECIFICATION.md, 13.3).
# Мёртвая фигура (alive = false) остаётся в GameState.pieces до конца стадии:
# это нужно «Фениксу» (возврат того же ферзя по uid с сохранением abilities/usage).
class_name PieceState
extends RefCounted

## Уникальный идентификатор фигуры в пределах стадии (>= 1; 0 — не фигура).
var uid: int = 0
## Цвет: Constants.WHITE / Constants.BLACK.
var color: int = 0
## Тип: Constants.TYPE_* (StringName).
var type: StringName = &""
## Индекс клетки (0 = a1 … 63 = h8); для мёртвой фигуры — клетка гибели.
var square: int = -1
var alive: bool = true
## Способности фигуры (StringName); в M1 всегда пусто (заполняется в M2/M3).
var abilities: Array[StringName] = []
## Остаток использований: ability_id -> int (> 0 — доступна); в M1 всегда пусто.
var usage: Dictionary = {}


func clone() -> PieceState:
	var copy := PieceState.new()
	copy.uid = uid
	copy.color = color
	copy.type = type
	copy.square = square
	copy.alive = alive
	copy.abilities = abilities.duplicate()
	copy.usage = usage.duplicate(true)
	return copy


func to_dict() -> Dictionary:
	var usage_out: Dictionary = {}
	for key in usage:
		usage_out[str(key)] = usage[key]
	var abilities_out: Array[String] = []
	for ability in abilities:
		abilities_out.append(str(ability))
	return {
		"uid": uid,
		"color": color,
		"type": str(type),
		"square": square,
		"alive": alive,
		"abilities": abilities_out,
		"usage": usage_out,
	}


static func from_dict(data: Dictionary) -> PieceState:
	var piece := PieceState.new()
	piece.uid = int(data.get("uid", 0))
	piece.color = int(data.get("color", 0))
	piece.type = StringName(str(data.get("type", "")))
	piece.square = int(data.get("square", -1))
	piece.alive = bool(data.get("alive", true))
	piece.abilities.clear()
	for ability in data.get("abilities", []):
		piece.abilities.append(StringName(str(ability)))
	piece.usage.clear()
	for key in data.get("usage", {}):
		piece.usage[str(key)] = int(data.get("usage", {})[key])
	return piece
