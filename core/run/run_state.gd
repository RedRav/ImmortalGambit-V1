# core/run/run_state.gd
# Состояние забега (SPECIFICATION.md, 5.4, 10.1–10.5, 14.3): карта, состояние
# узлов, герои (xp/level/abilities), RunStats/EncounterStats, battle_snapshot,
# признак завершения. ЧИСТЫЙ КЛАСС: без autoload-ов/сцен; зависимости — только
# core/run + core/rules (MapGenerator/EncounterPicker/RunStats/EncounterStats/
# XpSystem). Сериализация: to_dict -> JSON-совместимый словарь (run.json);
# ключи — String, значения — JSON-типы.
#
# Модель переходов (10.4, «назад нельзя» — frontier):
# - узлы: unvisited -> available (дети завершённого узла) -> current (вход в
#   узел) -> visited (завершение боя);
# - enter_node demotes остальные available в unvisited (блокировка фронтира);
# - complete_node: current -> visited, visiting_path += id, дети -> available;
#   узел tier==boss -> finished, finish_result="won";
# - поражение (любая ничья, 4.3) -> mark_finished("lost") — вызывает EncounterRunner.
class_name RunState
extends RefCounted

## Версия формата run.json (14.3; несовпадение -> SaveService -> null).
const VERSION := 1
## Состояния узла карты.
const NODE_UNVISITED := "unvisited"
const NODE_AVAILABLE := "available"
const NODE_CURRENT := "current"
const NODE_VISITED := "visited"
## Результаты забега.
const RESULT_WON := "won"
const RESULT_LOST := "lost"

var version: int = VERSION
var seed_value: int = 0
var act: int = 1
## Карта {"nodes": [...]} — структурные данные + state узлов (14.3: map).
var map: Dictionary = {}
## Индекс узлов: node_id -> {id, floor, index, tier, encounter_id, state, next}.
var nodes: Dictionary = {}
## {node_id: encounter_id} — фиксируется при создании (7.4, 14.3).
var encounter_assignments: Dictionary = {}
## Текущий узел (String; "" — нет текущего; отклонение от prompt "-1": String).
var current_node_id: String = ""
var visited_path: Array[String] = []
## Герои (String hero_id -> {xp, level, abilities: Array[String]}) — 5.4.
var heroes: Dictionary = {}
var draft_counter: int = 0
var run_stats: RunStats = RunStats.new()
var encounter_stats: EncounterStats = EncounterStats.new()
## Снимок начала текущей стадии (14.3); формат — EncounterRunner.write_snapshot.
var battle_snapshot: Dictionary = {}
## Журнал открытий забега (run-scoped; M6C): подвиги/способности, полученные
## В ЭТОМ забеге (из уведомлений ProfileService). Служит RunResult («новые за
## забег») и бейджу «Новое!» черновиков (11.5: способность открыта подвигом
## в этом забеге). Сериализуется (старые сохранения: пустые списки).
var run_achievements: Array[StringName] = []
var run_abilities: Array[StringName] = []
var finished: bool = false
var finish_result: String = ""


## Записать открытия забега из уведомления ProfileService
## ({achievements: Array, abilities: Array}); дубликаты игнорируются.
func record_unlocks(notification: Dictionary) -> void:
	for id_variant in notification.get("achievements", []):
		var achievement := StringName(str(id_variant))
		if not run_achievements.has(achievement):
			run_achievements.append(achievement)
	for id_variant in notification.get("abilities", []):
		var ability := StringName(str(id_variant))
		if not run_abilities.has(ability):
			run_abilities.append(ability)


## Способность открыта подвигом В ЭТОМ забеге (бейдж «Новое!» черновика, 11.5).
func is_ability_new_in_run(ability_id: StringName) -> bool:
	return run_abilities.has(StringName(str(ability_id)))


## Новый забег: карта (MapGenerator) + назначения (EncounterPicker) + герои
## (5.4: все 6 героев, xp 0, level 1, abilities [] — способности выдаёт
## EncounterRunner.prepare_stage из профиля). Детерминированно от seed.
static func new_run(run_seed: int) -> RunState:
	var state := RunState.new()
	state.seed_value = run_seed
	state.act = 1
	state.map = MapGenerator.generate(run_seed)
	state.encounter_assignments = EncounterPicker.assign_encounters(run_seed, state.map)
	for node_data in state.map.get("nodes", []):
		var node: Dictionary = node_data
		var id := str(node["id"])
		var copy := node.duplicate(true)
		copy["next"] = _string_array(copy.get("next", []))
		copy["encounter_id"] = str(state.encounter_assignments.get(id, ""))
		copy["state"] = NODE_UNVISITED
		state.nodes[id] = copy
	var start_id := MapGenerator.node_id(0, 0)
	if state.nodes.has(start_id):
		(state.nodes[start_id] as Dictionary)["state"] = NODE_AVAILABLE
	for hero in XpSystem.HERO_ORDER:
		state.heroes[str(hero)] = {"xp": 0, "level": 1, "abilities": []}
	return state


## Доступные узлы (frontier): state == available; порядок (floor, index).
func get_available_nodes() -> Array[String]:
	var result: Array[String] = []
	var entries: Array = []
	for id in nodes.keys():
		var node: Dictionary = nodes[id]
		if str(node["state"]) == NODE_AVAILABLE:
			entries.append([int(node["floor"]) * 100 + int(node["index"]), str(id)])
	entries.sort_custom(func(a: Variant, b: Variant) -> bool:
		return int((a as Array)[0]) < int((b as Array)[0]))
	for entry in entries:
		result.append(str((entry as Array)[1]))
	return result


func is_node_available(node_id: String) -> bool:
	return nodes.has(node_id) and str((nodes[node_id] as Dictionary)["state"]) == NODE_AVAILABLE


func get_node(node_id: String) -> Dictionary:
	return nodes.get(node_id, {})


func get_current_node() -> Dictionary:
	if current_node_id == "":
		return {}
	return nodes.get(current_node_id, {})


## Войти в узел. Только из состояния «боя нет» (current == ""): модель
## frontier — вход возможен только между стадиями. Прочие available узлы
## блокируются (demote -> unvisited): «назад нельзя» (10.4).
func enter_node(node_id: String) -> bool:
	if finished:
		push_error("RunState.enter_node: забег завершён (%s)" % finish_result)
		return false
	if not nodes.has(node_id):
		push_error("RunState.enter_node: неизвестный узел '%s'" % node_id)
		return false
	if current_node_id != "":
		push_error("RunState.enter_node: уже в узле '%s' (завершите бой)" % current_node_id)
		return false
	if str((nodes[node_id] as Dictionary)["state"]) != NODE_AVAILABLE:
		push_error("RunState.enter_node: узел '%s' недоступен (state=%s)" % [node_id, str((nodes[node_id] as Dictionary)["state"])])
		return false
	(nodes[node_id] as Dictionary)["state"] = NODE_CURRENT
	current_node_id = node_id
	for id in nodes.keys():
		if id != node_id and str((nodes[id] as Dictionary)["state"]) == NODE_AVAILABLE:
			(nodes[id] as Dictionary)["state"] = NODE_UNVISITED
	return true


## Завершить узел (бой выигран): current -> visited, дети -> available.
## Boss-узел -> finished(won). Возвращает false при невалидном вызове.
func complete_node(node_id: String) -> bool:
	if current_node_id != node_id:
		push_error("RunState.complete_node: узел '%s' не текущий ('%s')" % [node_id, current_node_id])
		return false
	var node: Dictionary = nodes[node_id]
	node["state"] = NODE_VISITED
	visited_path.append(node_id)
	current_node_id = ""
	var current_floor := int(node["floor"])
	for next_id in node.get("next", []):
		var target: Dictionary = nodes.get(str(next_id), {})
		if target.is_empty():
			push_error("RunState.complete_node: ребёнок '%s' не найден" % str(next_id))
			continue
		if str(target["state"]) == NODE_UNVISITED:
			target["state"] = NODE_AVAILABLE
	# Бывшие siblings (тот же этаж или ниже) больше недостижимы — demote.
	for id in nodes.keys():
		var other: Dictionary = nodes[id]
		if str(other["state"]) == NODE_AVAILABLE and int(other["floor"]) <= current_floor:
			other["state"] = NODE_UNVISITED
	if str(node["tier"]) == "boss":
		finished = true
		finish_result = RESULT_WON
	return true


## Пометить забег завершённым ("won"/"lost"; 4.3: любая ничья = поражение).
func mark_finished(result: String) -> void:
	finished = true
	finish_result = result


func is_finished() -> bool:
	return finished


## Очистить снимок боя (после победы над встречей — 14.3).
func clear_battle_snapshot() -> void:
	battle_snapshot = {}


## JSON-совместимый словарь забега (14.3). run_stats дублируется на верхнем
## уровне (отклонение: переживает очистку снимка после итогов) и внутри
## battle_snapshot (как требует 14.3).
func to_dict() -> Dictionary:
	var nodes_out: Array = []
	for id in nodes.keys():
		var node: Dictionary = nodes[id]
		nodes_out.append({
			"id": str(node["id"]),
			"floor": int(node["floor"]),
			"index": int(node["index"]),
			"tier": str(node["tier"]),
			"state": str(node["state"]),
			"next": _string_array(node.get("next", [])),
		})
	var assignments_out: Dictionary = {}
	for id in encounter_assignments.keys():
		assignments_out[str(id)] = str(encounter_assignments[id])
	return {
		"version": VERSION,
		"seed": seed_value,
		"act": act,
		"map": {"nodes": nodes_out},
		"encounter_assignments": assignments_out,
		"visited_path": visited_path.duplicate(),
		"current_node_id": current_node_id,
		"heroes": _heroes_snapshot(heroes),
		"draft_counter": draft_counter,
		"run_stats": run_stats.to_dict(),
		"battle_snapshot": battle_snapshot.duplicate(true),
		"run_achievements": _string_name_array(run_achievements),
		"run_abilities": _string_name_array(run_abilities),
		"finished": finished,
		"finish_result": finish_result,
	}


## Собрать состояние из словаря (to_dict). Version НЕ проверяется — это делает
## SaveService (сообщение о несовместимой версии -> null). Ключи heroes/
## assignments — String; encounter_stats восстанавливается из battle_snapshot.
static func from_dict(data: Dictionary) -> RunState:
	var state := RunState.new()
	state.version = int(data.get("version", 0))
	state.seed_value = int(data.get("seed", 0))
	state.act = int(data.get("act", 1))
	state.map = data.get("map", {})
	if not (state.map is Dictionary):
		state.map = {}
	for node_data in (state.map as Dictionary).get("nodes", []):
		if not (node_data is Dictionary):
			continue
		var node: Dictionary = node_data
		var id := str(node.get("id", ""))
		var copy := node.duplicate(true)
		copy["next"] = _string_array(copy.get("next", []))
		if not copy.has("state"):
			copy["state"] = NODE_UNVISITED
		state.nodes[id] = copy
	var assignments_in: Variant = data.get("encounter_assignments", {})
	if assignments_in is Dictionary:
		for id in (assignments_in as Dictionary).keys():
			state.encounter_assignments[str(id)] = str((assignments_in as Dictionary)[id])
	for id in state.nodes.keys():
		(state.nodes[id] as Dictionary)["encounter_id"] = str(state.encounter_assignments.get(id, ""))
	state.current_node_id = str(data.get("current_node_id", ""))
	state.visited_path = _string_array(data.get("visited_path", []))
	var heroes_in: Variant = data.get("heroes", {})
	if heroes_in is Dictionary:
		for hero_key in (heroes_in as Dictionary).keys():
			var hero_data: Dictionary = (heroes_in as Dictionary)[hero_key]
			state.heroes[str(hero_key)] = {
				"xp": int(hero_data.get("xp", 0)),
				"level": int(hero_data.get("level", 1)),
				"abilities": _string_array(hero_data.get("abilities", [])),
			}
	state.draft_counter = int(data.get("draft_counter", 0))
	# Журнал открытий (M6C): старые сохранения без ключей -> пустые списки.
	for id in _string_array(data.get("run_achievements", [])):
		state.run_achievements.append(StringName(id))
	for id in _string_array(data.get("run_abilities", [])):
		state.run_abilities.append(StringName(id))
	var rs: Variant = data.get("run_stats", {})
	if rs is Dictionary:
		state.run_stats.from_dict(rs)
	var snap: Variant = data.get("battle_snapshot", {})
	if snap is Dictionary:
		state.battle_snapshot = snap
		var es: Variant = (snap as Dictionary).get("encounter_stats", {})
		if es is Dictionary:
			state.encounter_stats.from_dict(es)
	state.finished = bool(data.get("finished", false))
	state.finish_result = str(data.get("finish_result", ""))
	return state


## Глубокая копия (для тестов отката/симулятора).
func clone() -> RunState:
	var copy := RunState.new()
	copy.version = version
	copy.seed_value = seed_value
	copy.act = act
	copy.map = map.duplicate(true)
	for id in nodes.keys():
		copy.nodes[id] = (nodes[id] as Dictionary).duplicate(true)
	copy.encounter_assignments = encounter_assignments.duplicate(true)
	copy.current_node_id = current_node_id
	copy.visited_path = visited_path.duplicate()
	copy.heroes = _heroes_snapshot(heroes)
	copy.draft_counter = draft_counter
	copy.run_stats = run_stats.clone()
	copy.encounter_stats = encounter_stats.clone()
	copy.battle_snapshot = battle_snapshot.duplicate(true)
	copy.run_achievements = run_achievements.duplicate()
	copy.run_abilities = run_abilities.duplicate()
	copy.finished = finished
	copy.finish_result = finish_result
	return copy


# ============================================================================
# Внутреннее
# ============================================================================

## Герои -> JSON-безопасная глубокая копия (String-ключи, Array[String]).
static func _heroes_snapshot(heroes: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for key in heroes.keys():
		var data: Dictionary = heroes[key]
		result[str(key)] = {
			"xp": int(data.get("xp", 0)),
			"level": int(data.get("level", 1)),
			"abilities": _string_array(data.get("abilities", [])),
		}
	return result


static func _string_array(source: Variant) -> Array[String]:
	var result: Array[String] = []
	if source is Array:
		for item in (source as Array):
			result.append(str(item))
	return result


## Array[StringName] -> Array[String] (JSON-безопасная сериализация).
static func _string_name_array(source: Array[StringName]) -> Array[String]:
	var result: Array[String] = []
	for item in source:
		result.append(str(item))
	return result