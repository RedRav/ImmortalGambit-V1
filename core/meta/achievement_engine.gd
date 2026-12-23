# core/meta/achievement_engine.gd
# Движок подвигов: чистая декларативная проверка условий (SPECIFICATION.md,
# 6.8, 13.8, 14.1). Не знает о файлах, сценах и autoload-ах; все данные — из
# аргументов. Условия интерпретируются по condition.type (capture_any /
# encounter_won / boss_defeated), без захардкоженных ID подвигов.
#
# Путь боссовых условий (решение M3A, покрыт тестами):
# - событие "boss_defeated": white_piece_counts/queen_captured_count —
#   верхним уровнем в context;
# - событие "encounter_won" при tier == "boss": те же поля во вложенном
#   словаре context["boss"] (13.8: боссовые условия «могут проверяться в том
#   же вызове encounter_won»).
# Контекст читается устойчиво к String/StringName-ключам (контекст приходит
# из разных мест: тесты, BattleController, JSON).
class_name AchievementEngine
extends RefCounted


## Возвращает ID подвигов, которые становятся выполненными ВПЕРВЫЕ (уже
## выполненные и выполненные в этом вызове исключаются; идемпотентно;
## порядок — порядок каталога content["achievements"]). Профиль НЕ изменяет.
static func evaluate(profile: Profile, event_type: StringName, context: Dictionary, content: Dictionary) -> Array[StringName]:
	var result: Array[StringName] = []
	if profile == null:
		return result
	var catalog: Variant = content.get("achievements", [])
	if not (catalog is Array):
		return result
	for entry in catalog:
		if not (entry is Dictionary):
			continue
		var achievement: Dictionary = entry
		var id := StringName(str(achievement.get("id", "")))
		if id == StringName("") or result.has(id) or profile.is_achievement_completed(id):
			continue
		if _condition_matches(achievement.get("condition", {}), event_type, context):
			result.append(id)
	return result


static func _condition_matches(condition: Variant, event_type: StringName, context: Dictionary) -> bool:
	if not (condition is Dictionary):
		return false
	var cond: Dictionary = condition
	var condition_type := StringName(str(_dict_get(cond, "type")))
	match condition_type:
		&"capture_any":
			return event_type == &"white_capture"
		&"encounter_won":
			if event_type != &"encounter_won":
				return false
			return _encounter_won_matches(cond, context)
		&"boss_defeated":
			if event_type == &"boss_defeated":
				return _boss_defeated_matches(cond, context)
			if event_type == &"encounter_won" and StringName(str(_dict_get(context, "tier"))) == &"boss":
				var boss: Variant = _dict_get(context, "boss")
				if boss is Dictionary:
					return _boss_defeated_matches(cond, boss)
			return false
	return false


## Условия encounter_won: фильтры encounter_id/tier (строка или массив —
## «любой из»), require_promoted_to_queen, max_white_losses. Все заданные
## фильтры должны выполниться (AND).
static func _encounter_won_matches(cond: Dictionary, context: Dictionary) -> bool:
	if _dict_has(cond, "encounter_id"):
		if String(_dict_get(cond, "encounter_id")) != String(_dict_get(context, "encounter_id")):
			return false
	if _dict_has(cond, "tier"):
		var wanted: Variant = _dict_get(cond, "tier")
		var actual := StringName(str(_dict_get(context, "tier")))
		if wanted is Array:
			var found := false
			for tier in wanted:
				if StringName(str(tier)) == actual:
					found = true
					break
			if not found:
				return false
		elif StringName(str(wanted)) != actual:
			return false
	if _dict_has(cond, "require_promoted_to_queen") and bool(_dict_get(cond, "require_promoted_to_queen")):
		if not (_dict_get(context, "promoted_to_queen") == true):
			return false
	if _dict_has(cond, "max_white_losses"):
		var losses: Variant = _dict_get(context, "white_losses")
		if losses == null:
			return false
		if int(losses) > int(_dict_get(cond, "max_white_losses")):
			return false
	return true


## Условия boss_defeated: max_total_pieces, min_pieces_of_type,
## min_queen_captured_count. Фильтр по ферзю не требует white_piece_counts;
## фильтры по фигурам без counts не выполняются (данных нет — проверить нельзя).
static func _boss_defeated_matches(cond: Dictionary, context: Dictionary) -> bool:
	if _dict_has(cond, "min_queen_captured_count"):
		var captured: Variant = _dict_get(context, "queen_captured_count")
		var have := 0 if captured == null else int(captured)
		if have < int(_dict_get(cond, "min_queen_captured_count")):
			return false
	var counts: Variant = _dict_get(context, "white_piece_counts")
	if _dict_has(cond, "max_total_pieces"):
		if not (counts is Dictionary) or not _dict_has(counts, "total"):
			return false
		if int(_dict_get(counts, "total")) > int(_dict_get(cond, "max_total_pieces")):
			return false
	if _dict_has(cond, "min_pieces_of_type"):
		var required: Variant = _dict_get(cond, "min_pieces_of_type")
		if not (required is Dictionary) or not (counts is Dictionary):
			return false
		for type_key in (required as Dictionary).keys():
			var amount := int((required as Dictionary)[type_key])
			var have: Variant = _dict_get(counts, str(type_key))
			if have == null or int(have) < amount:
				return false
	return true


## Чтение из словаря, где ключ мог быть записан String ИЛИ StringName.
static func _dict_get(dict: Dictionary, key: String) -> Variant:
	if dict.has(key):
		return dict[key]
	var as_name := StringName(key)
	if dict.has(as_name):
		return dict[as_name]
	return null


static func _dict_has(dict: Dictionary, key: String) -> bool:
	return dict.has(key) or dict.has(StringName(key))