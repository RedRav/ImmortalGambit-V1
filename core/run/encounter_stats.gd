# core/run/encounter_stats.gd
# Статистика встречи для подвигов (SPECIFICATION.md, 6.8, 13.8). Живёт в
# BattleController/EncounterRunner и входит в battle_snapshot (M5). Чистый
# класс: без файлов и сцен. Сброс — при входе в новый узел
# (reset_for_encounter); white_losses/promoted_to_queen накапливаются за все
# стадии встречи (включая фазы босса).
class_name EncounterStats
extends RefCounted

## ID текущей встречи (StringName; пуст до входа в узел).
var encounter_id: StringName = StringName("")
## Взятые белые фигуры за встречу (все стадии; «Феникс» считается; снятие
## «Последним рубежом» — не взятие и сюда не входит; 13.8).
var white_losses: int = 0
## Белая пешка превращена в ферзя (флаг до конца встречи, включая переход
## между фазами босса; 13.8).
var promoted_to_queen: bool = false
## Индекс текущей стадии/фазы.
var stage_index: int = 0


## Взятие белой фигуры (BattleController; 13.8: +1 за каждую, включая ферзя
## с «Фениксом»).
func on_white_loss() -> void:
	white_losses += 1


## Белая пешка превращена в ферзя (13.8).
func on_promotion_to_queen() -> void:
	promoted_to_queen = true


## Сброс при входе в новый узел (13.8).
func reset_for_encounter(new_encounter_id: StringName) -> void:
	encounter_id = new_encounter_id
	white_losses = 0
	promoted_to_queen = false
	stage_index = 0


func to_dict() -> Dictionary:
	return {
		"encounter_id": String(encounter_id),
		"white_losses": white_losses,
		"promoted_to_queen": promoted_to_queen,
		"stage_index": stage_index,
	}


func from_dict(data: Dictionary) -> void:
	encounter_id = StringName(str(data.get("encounter_id", "")))
	white_losses = int(data.get("white_losses", 0))
	promoted_to_queen = bool(data.get("promoted_to_queen", false))
	stage_index = int(data.get("stage_index", 0))


func clone() -> EncounterStats:
	var copy := EncounterStats.new()
	copy.encounter_id = encounter_id
	copy.white_losses = white_losses
	copy.promoted_to_queen = promoted_to_queen
	copy.stage_index = stage_index
	return copy