# core/run/encounter_picker.gd
# Назначение встреч по этажам (SPECIFICATION.md, 7.3–7.4). ЧИСТЫЙ КЛАСС: без
# контента/autoload-ов/сцен — пулы захардкожены по 7.3 (детерминированно и
# тестируемо; ContentDB не нужен). Детерминизм: encounter_rng = hash(seed,
# "encounter"); обход узлов — по возрастанию index; назначение фиксируется при
# создании забега и сохраняется в run.json (encounter_assignments).
#
# Алгоритм (7.4):
# - этаж 0: act1_militia (обучающий бой);
# - этажи 1–2: ОБЩИЙ отложенный мешок regular-пула (4 шаблона). Мешок
#   исчерпывается -> перетасовка БЕЗ встреч, уже взятых НА ТЕКУЩЕМ этаже
#   (инвариант «внутри этажа без повторов»); между этажами повтор возможен
#   только после исчерпания пула. act1_militia — filler (защитная ветка; при
#   текущих размерах пулов не срабатывает);
# - этаж 3: узлы tier==elite -> перестановка elite-пула (2 на 2 узла),
#   остальные -> перестановка veteran-пула (2 из 3); внутри этажа без повторов;
# - этаж 4: приоритет — оставшиеся неиспользованные veteran-шаблоны (на этаже 3
#   израсходовано 2 из 3), затем regular-пул (перестановка), затем militia
#   (filler); внутри этажа без повторов (очередь длиннее числа узлов);
# - этаж 5: act1_iron_king.
class_name EncounterPicker
extends RefCounted

## Домен RNG-потока встреч.
const ENCOUNTER_TAG := "encounter"
## Фиксированные встречи (7.4).
const ENC_MILITIA := "act1_militia"
const ENC_BOSS := "act1_iron_king"
## Пулы Act I (7.3).
const POOL_REGULAR: Array[String] = ["act1_pikemen", "act1_raiders", "act1_archers", "act1_siege_crew"]
const POOL_VETERAN: Array[String] = ["act1_guards", "act1_pikewall", "act1_shadow_court"]
const POOL_ELITE: Array[String] = ["act1_iron_towers", "act1_court_shadows"]


## Назначения {node_id: encounter_id} для всей карты (10.1). Map — результат
## MapGenerator.generate (nodes: id/floor/index/tier). Детерминированно от seed.
static func assign_encounters(seed_value: int, map: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d|%s" % [seed_value, ENCOUNTER_TAG])
	var by_floor := _group_by_floor(map.get("nodes", []))
	var assignments: Dictionary = {}
	# Общий мешок этажей 1–2 (7.4).
	var bag: Array[String] = []
	var veterans_used: Dictionary = {}
	for floor_index in 6:
		var floor_nodes: Array = by_floor.get(floor_index, [])
		var used_this_floor: Dictionary = {}
		match floor_index:
			0:
				for node in floor_nodes:
					assignments[str(node["id"])] = ENC_MILITIA
			1, 2:
				for node in floor_nodes:
					if bag.is_empty():
						var fresh: Array[String] = []
						for id in POOL_REGULAR:
							if not used_this_floor.has(id):
								fresh.append(id)
						if fresh.is_empty():
							bag.append(ENC_MILITIA)  # filler — защитная ветка.
						else:
							bag = _shuffled(rng, fresh)
					var enc: String = bag.pop_back()
					assignments[str(node["id"])] = enc
					used_this_floor[enc] = true
			3:
				var elite_bag := _shuffled(rng, POOL_ELITE)
				var veteran_bag := _shuffled(rng, POOL_VETERAN)
				for node in floor_nodes:
					var enc3: String
					if str(node["tier"]) == "elite":
						enc3 = elite_bag.pop_back()
					else:
						enc3 = veteran_bag.pop_back()
						veterans_used[enc3] = true
					assignments[str(node["id"])] = enc3
			4:
				var remaining: Array[String] = []
				for id in POOL_VETERAN:
					if not veterans_used.has(id):
						remaining.append(id)
				var queue := _shuffled(rng, remaining)
				queue.append_array(_shuffled(rng, POOL_REGULAR))
				queue.append(ENC_MILITIA)  # filler — защитная ветка.
				for node in floor_nodes:
					assignments[str(node["id"])] = queue.pop_front()
			5:
				for node in floor_nodes:
					assignments[str(node["id"])] = ENC_BOSS
	return assignments


# ============================================================================
# Внутреннее
# ============================================================================

## Сгруппировать узлы по этажам; внутри этажа — сортировка по index.
static func _group_by_floor(nodes: Array) -> Dictionary:
	var result: Dictionary = {}
	for node in nodes:
		var f := int(node["floor"])
		if not result.has(f):
			result[f] = []
		(result[f] as Array).append(node)
	for f in result.keys():
		(result[f] as Array).sort_custom(func(a: Variant, b: Variant) -> bool:
			return int((a as Dictionary)["index"]) < int((b as Dictionary)["index"]))
	return result


## Перестановка Fisher–Yates (локальный rng — без глобального randi()).
static func _shuffled(rng: RandomNumberGenerator, source: Array) -> Array[String]:
	var result: Array[String] = []
	for id in source:
		result.append(str(id))
	for i in range(result.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: String = result[i]
		result[i] = result[j]
		result[j] = tmp
	return result