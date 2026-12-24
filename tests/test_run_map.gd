# tests/test_run_map.gd
# Тесты слоя забега: карта (SPECIFICATION.md, 10.1–10.3) и выбор встреч
# (7.3–7.4) на 1000 seeds. Группа: run (фильтр --filter=test_run).
# Инвариант «2–3 варианта следующего узла» — с документированным отклонением
# (см. docs/PROGRESS.md): этажи 0–1 — строго 2–3; этажи 2–3 (n>=m) — нижние
# границы хвостов degree 1: этаж 2 (4->4): >= 1 хвост, сумма >= 7;
# этаж 3 (4->3): >= 2 хвостов, сумма >= 6 (монотонность + входящие >= 1
# математически допускают хвосты).
extends "res://tests/assertions.gd"

const FLOOR_SIZES: Array[int] = [1, 3, 4, 4, 3, 1]


# ============================================================================
# Карта: 1000 seeds
# ============================================================================

func test_map_invariants_1000_seeds() -> void:
	for seed_value in range(1, 1001):
		var map := MapGenerator.generate(seed_value)
		var nodes: Array = map["nodes"]
		if not _check_structure(seed_value, nodes):
			return
		if not _check_edges(seed_value, nodes):
			return
		if not _check_reachability(seed_value, nodes):
			return
		# Детерминизм: тот же seed -> та же карта.
		var map2 := MapGenerator.generate(seed_value)
		assert_eq(str(map2), str(map), "seed %d: детерминизм карты" % seed_value)
		if get_failures().size() > 0:
			return


func _check_structure(seed_value: int, nodes: Array) -> bool:
	assert_eq(nodes.size(), 16, "seed %d: узлов %d != 16" % [seed_value, nodes.size()])
	if nodes.size() != 16:
		return false
	for f in 6:
		var count := 0
		for node in nodes:
			if int(node["floor"]) == f:
				count += 1
		assert_eq(count, FLOOR_SIZES[f], "seed %d: этаж %d узлов %d" % [seed_value, f, count])
	for node in nodes:
		var f := int(node["floor"])
		var idx := int(node["index"])
		var want_tier := "regular"
		if f == 5:
			want_tier = "boss"
		elif f == 3 and (idx == 1 or idx == 2):
			want_tier = "elite"
		assert_eq(str(node["tier"]), want_tier, "seed %d: tier узла %s" % [seed_value, node["id"]])
		assert_eq(str(node["id"]), MapGenerator.node_id(f, idx), "seed %d: id узла" % seed_value)
	return get_failures().is_empty()


func _check_edges(seed_value: int, nodes: Array) -> bool:
	# Входящие >= 1 (кроме старта); исходящие >= 1 (кроме босса); профили
	# исходящих по этажам; монотонность (без пересечений).
	var in_deg: Dictionary = {}
	for node in nodes:
		in_deg[str(node["id"])] = 0
	for node in nodes:
		for next_id in node["next"]:
			in_deg[str(next_id)] = int(in_deg[str(next_id)]) + 1
	var tails := {2: 0, 3: 0}
	for node in nodes:
		var f := int(node["floor"])
		var id := str(node["id"])
		var out_deg := (node["next"] as Array).size()
		if f == 2 and out_deg == 1:
			tails[2] = int(tails[2]) + 1
		if f == 3 and out_deg == 1:
			tails[3] = int(tails[3]) + 1
		if f > 0:
			assert_true(int(in_deg[id]) >= 1, "seed %d: узел %s входящих 0" % [seed_value, id])
		if f < 5:
			assert_true(out_deg >= 1, "seed %d: узел %s исходящих 0" % [seed_value, id])
		match f:
			0:
				assert_eq(out_deg, 3, "seed %d: старт исходящих %d" % [seed_value, out_deg])
			1:
				assert_true(out_deg >= 2 and out_deg <= 3, "seed %d: узел %s исходящих %d" % [seed_value, id, out_deg])
			2, 3:
				assert_true(out_deg >= 1 and out_deg <= 3, "seed %d: узел %s исходящих %d" % [seed_value, id, out_deg])
			4:
				assert_eq(out_deg, 1, "seed %d: узел %s (перед боссом) исходящих %d" % [seed_value, id, out_deg])
			5:
				assert_eq(out_deg, 0, "seed %d: босс исходящих %d" % [seed_value, out_deg])
	# Суммы рёбер этажей 2–3 (нижние границы n+m-1).
	var sum2 := 0
	var sum3 := 0
	for node in nodes:
		if int(node["floor"]) == 2:
			sum2 += (node["next"] as Array).size()
		elif int(node["floor"]) == 3:
			sum3 += (node["next"] as Array).size()
	assert_true(int(tails[2]) >= 1, "seed %d: этаж 2 хвостов %d < 1" % [seed_value, tails[2]])
	assert_true(sum2 >= 7, "seed %d: этаж 2 сумма %d < 7" % [seed_value, sum2])
	assert_true(int(tails[3]) >= 2, "seed %d: этаж 3 хвостов %d < 2" % [seed_value, tails[3]])
	assert_true(sum3 >= 6, "seed %d: этаж 3 сумма %d < 6" % [seed_value, sum3])
	# Монотонность: пересечения рёбер внутри пары этажей.
	for f in 5:
		var edges: Array = []
		for node in nodes:
			if int(node["floor"]) != f:
				continue
			for next_id in node["next"]:
				edges.append([int(node["index"]), _index_of_floor(nodes, f + 1, str(next_id))])
		for a in edges.size():
			for b in range(a + 1, edges.size()):
				var i1 := int(edges[a][0])
				var j1 := int(edges[a][1])
				var i2 := int(edges[b][0])
				var j2 := int(edges[b][1])
				assert_false((i1 < i2 and j1 > j2) or (i1 > i2 and j1 < j2),
					"seed %d: этаж %d пересечение (%d,%d)-(%d,%d)" % [seed_value, f, i1, j1, i2, j2])
	return get_failures().is_empty()


func _check_reachability(seed_value: int, nodes: Array) -> bool:
	var adj: Dictionary = {}
	for node in nodes:
		adj[str(node["id"])] = node["next"]
	var reach_start := _reach(adj, "f0_0", true)
	assert_eq(reach_start.size(), 16, "seed %d: из старта достижимо %d" % [seed_value, reach_start.size()])
	var reach_boss := _reach(adj, "f5_0", false)
	assert_eq(reach_boss.size(), 16, "seed %d: к боссу достижимо %d" % [seed_value, reach_boss.size()])
	return get_failures().is_empty()


# ============================================================================
# Выбор встреч: 1000 seeds
# ============================================================================

func test_picker_rules_1000_seeds() -> void:
	for seed_value in range(1, 1001):
		var map := MapGenerator.generate(seed_value)
		var assignments := EncounterPicker.assign_encounters(seed_value, map)
		var by_floor := _floor_map(map, assignments)
		# Этаж 0 — militia; этаж 5 — босс.
		assert_eq(by_floor[0].size(), 1, "seed %d: этаж 0 size" % seed_value)
		assert_eq(str(by_floor[0][0]), "act1_militia", "seed %d: этаж 0 не militia" % seed_value)
		assert_eq(str(by_floor[5][0]), "act1_iron_king", "seed %d: этаж 5 не босс" % seed_value)
		# Этажи 1–2: regular-пул; внутри этажа без повторов; этаж 1 — 3 разных,
		# этаж 2 — ВСЕ 4 regular (повтор между этажами только после исчерпания).
		var floor1: Array = by_floor[1]
		var floor2: Array = by_floor[2]
		assert_eq(floor1.size(), 3, "seed %d: этаж 1 size" % seed_value)
		assert_eq(_distinct(floor1).size(), 3, "seed %d: этаж 1 повторы" % seed_value)
		for enc in floor1:
			assert_true(EncounterPicker.POOL_REGULAR.has(str(enc)), "seed %d: этаж 1 вне пула: %s" % [seed_value, enc])
		assert_eq(floor2.size(), 4, "seed %d: этаж 2 size" % seed_value)
		assert_eq(_distinct(floor2).size(), 4, "seed %d: этаж 2 повторы" % seed_value)
		for enc in floor2:
			assert_true(EncounterPicker.POOL_REGULAR.has(str(enc)), "seed %d: этаж 2 вне пула: %s" % [seed_value, enc])
		# Этаж 3: узлы 1–2 — оба элитных шаблона; узлы 0, 3 — разные veteran.
		var floor3: Array = by_floor[3]
		var elites := [str(floor3[1]), str(floor3[2])]
		elites.sort()
		var elite_want := ["act1_court_shadows", "act1_iron_towers"]
		assert_eq(str(elites), str(elite_want), "seed %d: этаж 3 элиты %s" % [seed_value, str(elites)])
		var vets := [str(floor3[0]), str(floor3[3])]
		vets.sort()
		assert_eq(_distinct(vets).size(), 2, "seed %d: этаж 3 veteran повторы" % seed_value)
		for enc in vets:
			assert_true(EncounterPicker.POOL_VETERAN.has(enc), "seed %d: этаж 3 вне пула: %s" % [seed_value, enc])
		# Этаж 4: f4_0 — оставшийся veteran (неиспользованный на этаже 3);
		# f4_1/f4_2 — разные regular.
		var floor4: Array = by_floor[4]
		var unused_vet := ""
		for id in EncounterPicker.POOL_VETERAN:
			if not vets.has(str(id)):
				unused_vet = str(id)
		assert_eq(str(floor4[0]), unused_vet, "seed %d: этаж 4 приоритет veteran" % seed_value)
		assert_false(str(floor4[1]) == str(floor4[2]), "seed %d: этаж 4 повторы regular" % seed_value)
		for enc in [str(floor4[1]), str(floor4[2])]:
			assert_true(EncounterPicker.POOL_REGULAR.has(enc), "seed %d: этаж 4 вне пула: %s" % [seed_value, enc])
		# Детерминизм.
		var assignments2 := EncounterPicker.assign_encounters(seed_value, map)
		assert_eq(str(assignments2), str(assignments), "seed %d: детерминизм picker" % seed_value)
		if not get_failures().is_empty():
			return


# ============================================================================
# Хелперы
# ============================================================================

## Встречи по этажам В ПОРЯДКЕ УЗЛОВ (index) — позиционные проверки этажей
## 3–4 зависят от порядка узлов, а не от алфавита ID.
func _floor_map(map: Dictionary, assignments: Dictionary) -> Array:
	var result: Array = []
	for f in 6:
		result.append([])
	for node in map["nodes"]:
		var f := int(node["floor"])
		(result[f] as Array).append(str(assignments[str(node["id"])]))
	return result


func _distinct(source: Array) -> Array:
	var result: Array = []
	for item in source:
		if not result.has(item):
			result.append(item)
	return result


func _index_of_floor(nodes: Array, floor_index: int, id: String) -> int:
	for node in nodes:
		if str(node["id"]) == id and int(node["floor"]) == floor_index:
			return int(node["index"])
	return -1


func _reach(adj: Dictionary, start: String, forward: bool) -> Dictionary:
	var graph: Dictionary = {}
	for key in adj.keys():
		graph[key] = adj[key]
	if not forward:
		graph = {}
		for key in adj.keys():
			for next_id in adj[key]:
				if not graph.has(str(next_id)):
					graph[str(next_id)] = []
				(graph[str(next_id)] as Array).append(key)
	var seen: Dictionary = {}
	var stack := [start]
	while not stack.is_empty():
		var current := str(stack.pop_back())
		if seen.has(current):
			continue
		seen[current] = true
		for target in (graph.get(current, []) as Array):
			if not seen.has(str(target)):
				stack.append(str(target))
	return seen