# core/meta/profile.gd
# Профиль мета-прогресса: чистая модель (SPECIFICATION.md, 5.5, 13.8).
# Не знает о файлах, autoload-ах и сценах; сериализация — to_dict/from_dict.
# Открытые способности НЕ хранятся: вычисляются из unlocked_by_default и
# наград выполненных подвигов (13.8) — исключён рассинхрон «подвиг выполнен,
# а способность не открыта». Фильтрация неизвестных ID подвигов — на стороне
# ProfileService (профиль не знает каталог).
class_name Profile
extends RefCounted

const CURRENT_VERSION := 1
## Ключи сводной статистики профиля (13.8).
const STAT_KEYS := ["runs_started", "runs_finished", "runs_won", "bosses_defeated", "elites_defeated", "total_captures", "total_promotions"]

var version: int = CURRENT_VERSION
var completed_achievements: Array[StringName] = []
var stats: Dictionary = {}


func _init() -> void:
	for key in STAT_KEYS:
		stats[key] = 0


## Профиль по умолчанию: 0 подвигов, нулевая статистика (18 открытых
## способностей вычисляются из контента, а не хранятся).
static func create_default() -> Profile:
	return Profile.new()


func is_achievement_completed(id: StringName) -> bool:
	return completed_achievements.has(id)


func complete_achievement(id: StringName) -> void:
	if id != StringName("") and not completed_achievements.has(id):
		completed_achievements.append(id)


func to_dict() -> Dictionary:
	var completed: Array = []
	for id in completed_achievements:
		completed.append(String(id))
	return {
		"version": version,
		"completed_achievements": completed,
		"stats": stats.duplicate(true),
	}


## Загрузка из словаря (13.8): дубли и пустые ID отбрасываются с
## предупреждением; неизвестные ключи статистики игнорируются; отсутствующие
## известные подвиги не добавляются. Версия принимается как есть (решение о
## миграции — ProfileService). Неизвестные ID подвигов фильтрует ProfileService
## по каталогу контента.
func from_dict(data: Dictionary) -> void:
	version = int(data.get("version", CURRENT_VERSION))
	completed_achievements.clear()
	var raw_completed: Variant = data.get("completed_achievements", [])
	if raw_completed is Array:
		for item in raw_completed:
			var id := StringName(str(item))
			if id == StringName("") or completed_achievements.has(id):
				push_warning("Profile: пропущен дубль/пустой ID подвига в данных: %s" % str(item))
				continue
			completed_achievements.append(id)
	stats.clear()
	for key in STAT_KEYS:
		stats[key] = 0
	var raw_stats: Variant = data.get("stats", {})
	if raw_stats is Dictionary:
		for key in STAT_KEYS:
			if raw_stats.has(key):
				stats[key] = int(raw_stats[key])


## Открытые способности: стартовые (unlocked_by_default=true) ∪ награды
## выполненных подвигов; порядок каталога (content["abilities"]), без дублей.
## content — контракт ContentDB.get_content().
func get_unlocked_abilities(content: Dictionary) -> Array[StringName]:
	var result: Array[StringName] = []
	var rewarded: Dictionary = {}
	var catalog_achievements: Variant = content.get("achievements", [])
	if catalog_achievements is Array:
		for entry in catalog_achievements:
			if not (entry is Dictionary):
				continue
			var achievement: Dictionary = entry
			var achievement_id := StringName(str(achievement.get("id", "")))
			if not completed_achievements.has(achievement_id):
				continue
			var rewards: Variant = achievement.get("reward_abilities", [])
			if rewards is Array:
				for reward in rewards:
					rewarded[StringName(str(reward))] = true
	var catalog: Variant = content.get("abilities", [])
	if catalog is Array:
		for entry in catalog:
			if not (entry is Dictionary):
				continue
			var ability: Dictionary = entry
			var ability_id := StringName(str(ability.get("id", "")))
			if ability_id == StringName("") or result.has(ability_id):
				continue
			if bool(ability.get("unlocked_by_default", false)) or rewarded.has(ability_id):
				result.append(ability_id)
	return result


## Открытые способности героя в порядке его ability_pool (13.8).
func get_unlocked_for_hero(hero_id: StringName, content: Dictionary) -> Array[StringName]:
	var result: Array[StringName] = []
	var heroes: Variant = content.get("heroes", {})
	if not (heroes is Dictionary):
		return result
	var hero: Variant = heroes.get(StringName(str(hero_id)), null)
	if not (hero is Dictionary):
		return result
	var pool: Variant = hero.get("ability_pool", [])
	if not (pool is Array):
		return result
	var unlocked := get_unlocked_abilities(content)
	for ability_id in pool:
		var id := StringName(str(ability_id))
		if unlocked.has(id):
			result.append(id)
	return result