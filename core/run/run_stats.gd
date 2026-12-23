# core/run/run_stats.gd
# Статистика забега для подвигов и итогов (SPECIFICATION.md, 13.8).
# Хранится в RunState и run.json (сохранение — M5); инкременты вызывают
# BattleController/EncounterRunner (M3B). Чистый класс: без файлов и сцен.
# Сброс RunStats — при новом забеге (reset() или новый экземпляр).
class_name RunStats
extends RefCounted

const C := preload("res://core/rules/constants.gd")

## Сколько раз за забег взят белый ферзь (включая превращённого и включая
## случай, когда затем срабатывает «Феникс»; 13.8).
var queen_captured_count: int = 0
## Всего взятий белых фигур за забег.
var total_captures: int = 0
## Взятия по героям (StringName hero_id -> int).
var captures_by_hero: Dictionary = {}
## Всего превращений за забег (любой фигурой).
var promotions_total: int = 0


## Взятие белой фигурой (вызывается BattleController в момент взятия; 13.8:
## queen_captured_count += 1 при взятии ЛЮБОГО белого ферзя).
func on_white_capture(capturing_hero: StringName, captured_type: StringName) -> void:
	total_captures += 1
	captures_by_hero[capturing_hero] = int(captures_by_hero.get(capturing_hero, 0)) + 1
	if captured_type == C.TYPE_QUEEN:
		queen_captured_count += 1


## Превращение белой пешки (общий счётчик; флаг «в ферзя» — EncounterStats).
func on_promotion() -> void:
	promotions_total += 1


## Сброс при новом забеге (13.8).
func reset() -> void:
	queen_captured_count = 0
	total_captures = 0
	captures_by_hero = {}
	promotions_total = 0


func to_dict() -> Dictionary:
	var by_hero: Dictionary = {}
	for hero_id in captures_by_hero.keys():
		by_hero[String(hero_id)] = int(captures_by_hero[hero_id])
	return {
		"queen_captured_count": queen_captured_count,
		"total_captures": total_captures,
		"captures_by_hero": by_hero,
		"promotions_total": promotions_total,
	}


## Загрузка из словаря; неизвестные ключи игнорируются; ключи героев —
## StringName (round-trip to_dict -> from_dict).
func from_dict(data: Dictionary) -> void:
	queen_captured_count = int(data.get("queen_captured_count", 0))
	total_captures = int(data.get("total_captures", 0))
	promotions_total = int(data.get("promotions_total", 0))
	captures_by_hero = {}
	var by_hero: Variant = data.get("captures_by_hero", {})
	if by_hero is Dictionary:
		for hero_key in by_hero.keys():
			captures_by_hero[StringName(str(hero_key))] = int(by_hero[hero_key])


func clone() -> RunStats:
	var copy := RunStats.new()
	copy.queen_captured_count = queen_captured_count
	copy.total_captures = total_captures
	copy.promotions_total = promotions_total
	copy.captures_by_hero = captures_by_hero.duplicate(true)
	return copy