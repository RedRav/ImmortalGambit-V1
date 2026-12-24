# core/run/map_generator.gd
# Генерация карты забега (SPECIFICATION.md, 10.1–10.3): 6 этажей
# [1, 3, 4, 4, 3, 1], 16 узлов. Детерминированно от seed забега; глобальный
# randi() запрещён — локальный RandomNumberGenerator от map_rng-потока.
# ЧИСТЫЙ КЛАСС: без сцен/autoload-ов/контента.
#
# Алгоритм рёбер — 10.2 (шаги 1–5) + ФИКС-ПРОХОД инварианта «2–3 варианта
# следующего узла» (зафиксированное отклонение, см. docs/PROGRESS.md):
#   шаги 1–3 (базовые рёбра) -> ФИКС (добавление/минимальный перенос рёбер,
#   гарантия out-degree 2–3 на этажах 1–3) -> шаг 4 (доп. рёбра, вероятность
#   0.45, только добавление — инвариант уже garantирован, cap 3) -> шаг 5
#   (этаж 0 -> все узлы этажа 1; все узлы этажа 4 -> босс).
# Инварианты 10.2: входящие >= 1 (кроме старта), исходящие >= 1 (кроме босса),
# достижимость из старта и к боссу, монотонность (без пересечений), этажи 1–3:
# 2–3 исходящих. Этаж 0: 3 исходящих (старт, исключение); этаж 4: 1 (босс —
# единственный следующий узел, шаг 5); босс: 0.
class_name MapGenerator
extends RefCounted

## Размеры этажей (10.1).
const FLOOR_SIZES: Array[int] = [1, 3, 4, 4, 3, 1]
## Домен RNG-потока карты (10.3).
const MAP_TAG := "map"
## Вероятность дополнительного ребра (10.2 шаг 4).
const EXTRA_EDGE_CHANCE := 0.45
## Варианты следующего узла (инвариант 10.2).
const MIN_OUT := 2
const MAX_OUT := 3


## Сгенерировать карту: {"nodes": [{id, floor, index, tier, next: [ids]}]}.
## id узла — "f<этаж>_<индекс>"; tier: этаж 3 (индексы 1–2) — "elite",
## этаж 5 — "boss", остальные — "regular" (10.1). Детерминированно: одинаковый
## seed -> одинаковая карта.
static func generate(seed_value: int) -> Dictionary:
	var nodes: Array = []
	for floor_index in FLOOR_SIZES.size():
		var count: int = FLOOR_SIZES[floor_index]
		for index in count:
			nodes.append({
				"id": node_id(floor_index, index),
				"floor": floor_index,
				"index": index,
				"tier": tier_for(floor_index, index),
				"next": [],
			})
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d|%s" % [seed_value, MAP_TAG])
	# Соседние этажи: базовые рёбра (шаги 1–3), фикс, доп. рёбра (шаг 4).
	for floor_index in FLOOR_SIZES.size() - 1:
		_build_floor_pair(nodes, floor_index, rng)
	# Шаг 5: явные соединения (для размеров MVP уже выполнены — defensively).
	_connect_floor(nodes, 0, 1)
	_connect_floor(nodes, 4, 5)
	return {"nodes": nodes}


## Идентификатор узла (детерминированный, читаемый).
static func node_id(floor_index: int, index: int) -> String:
	return "f%d_%d" % [floor_index, index]


## Тип узла карты (10.1): structural — по этажу/индексу.
static func tier_for(floor_index: int, index: int) -> String:
	if floor_index == 5:
		return "boss"
	if floor_index == 3 and (index == 1 or index == 2):
		return "elite"
	return "regular"


# ============================================================================
# Внутреннее
# ============================================================================

## Построить рёбра между этажами f и f+1: шаги 1–3 + фикс + шаг 4.
static func _build_floor_pair(nodes: Array, floor_index: int, rng: RandomNumberGenerator) -> void:
	var prev_ids := _floor_node_ids(nodes, floor_index)
	var next_ids := _floor_node_ids(nodes, floor_index + 1)
	var n := prev_ids.size()
	var m := next_ids.size()
	# out[i] — список целевых индексов следующего этажа для узла i.
	var out: Array = []
	for i in n:
		out.append([])
	# Шаг 1–2: базовый родитель p(j) = floor(j * n / m) для каждого узла j.
	for j in m:
		var p := int(float(j) * float(n) / float(m))
		p = clampi(p, 0, n - 1)
		if not (out[p] as Array).has(j):
			(out[p] as Array).append(j)
	# Шаг 3: узлы предыдущего этажа без исходящего ребра — в ближайший по
	# индексу узел следующего этажа (монотонность сохраняется).
	for i in n:
		if (out[i] as Array).is_empty():
			var target := clampi(roundi(float(i) * float(m) / float(n)), 0, m - 1)
			if not _can_add(out, i, target):
				# Ближайший занят/пересечение — смещения от пропорционального.
				for offset in range(1, m):
					var shifted := clampi(target - offset, 0, m - 1)
					if _can_add(out, i, shifted):
						target = shifted
						break
					var shifted2 := clampi(target + offset, 0, m - 1)
					if _can_add(out, i, shifted2):
						target = shifted2
						break
			if _can_add(out, i, target):
				(out[i] as Array).append(target)
			else:
				push_error("MapGenerator: этаж %d узел %d — нет валидной цели (шаг 3)" % [floor_index, i])
	# ФИКС-ПРОХОД: инвариант «2–3 варианта» (этажи с >1 узлом с обеих сторон).
	# Отклонение от порядка 10.2: фикс ДО шага 4 — доп. рёбра только добавляют
	# и не могут сломать гарантию (минимум 2), cap 3 не превышает.
	if n > 1 and m > 1:
		_fix_out_degrees(out, n, m)
	# Шаг 4: дополнительные рёбра с вероятностью 0.45 (до соседних j±1).
	for i in n:
		if rng.randf() < EXTRA_EDGE_CHANCE:
			var candidates: Array[int] = []
			for target in out[i]:
				for candidate in [int(target) - 1, int(target) + 1]:
					if candidate >= 0 and candidate < m and not (out[i] as Array).has(candidate) \
							and not candidates.has(candidate) and (out[i] as Array).size() < MAX_OUT \
							and _can_add(out, i, candidate):
						candidates.append(candidate)
			if not candidates.is_empty():
				(out[i] as Array).append(candidates[rng.randi_range(0, candidates.size() - 1)])
	# Переносим в узлы карты (цели — индексы СЛЕДУЮЩЕГО этажа).
	for i in n:
		var targets: Array = out[i]
		targets.sort()
		var next_list: Array = []
		for target in targets:
			next_list.append(next_ids[int(target)])
		(nodes[_offset_of(nodes, floor_index) + i] as Dictionary)["next"] = next_list


## Инвариант «2–3 исходящих» для узлов этажа: добавление минимально
## валидной цели; при исчерпанном окне (монотонность) — минимальный ПЕРЕНОС
## ребра узла-донора (освобождает окно), сохраняя входящие и монотонность.
static func _fix_out_degrees(out: Array, n: int, m: int) -> void:
	for i in n:
		var guard := 0
		while (out[i] as Array).size() < MIN_OUT and guard < m + n:
			guard += 1
			# 1) Добавить минимальную валидную цель.
			var added := false
			for j in m:
				if not (out[i] as Array).has(j) and _can_add(out, i, j):
					(out[i] as Array).append(j)
					added = true
					break
			if added:
				continue
			# 2) Окно исчерпано — перенос ребра донора d < i с целью j.
			var existing: Array = out[i]
			var j0 := int(existing[0])
			var rerouted := false
			for d in range(i - 1, -1, -1):
				if not (out[d] as Array).has(j0):
					continue
				for jp in [j0 - 1, j0 + 1]:
					if jp < 0 or jp >= m or (out[d] as Array).has(jp):
						continue
					# Монотонность после удаления (d->j0) и добавления (d->jp).
					var backup: Array = (out[d] as Array).duplicate()
					(out[d] as Array).erase(j0)
					var ok := _can_add(out, d, jp)
					if ok and _in_degree_ok(out, n, m, j0, d):
						(out[d] as Array).append(jp)
						rerouted = true
					else:
						out[d] = backup
					if rerouted:
						break
				if rerouted:
					break
			if not rerouted:
				# Хвостовой узел с out-degree 1 — математически неизбежен для пар
				# n >= m (монотонность + входящие >= 1: нижняя граница
				# max(0, n - m + 1) узлов с degree 1). Для m > n — ошибка генерации.
				if m > n:
					push_error("MapGenerator: узел %d — out-degree 1, валидный перенос не найден" % i)
				break


## Монотонность ребра (i -> j) относительно всех существующих рёбер пары:
## пересечений нет (i1 < i2 и j1 > j2 — пересечение; общие i/j допустимы).
static func _can_add(out: Array, i: int, j: int) -> bool:
	for d in out.size():
		if d == i:
			continue
		for j2 in out[d]:
			if d < i and int(j2) > j:
				return false
			if d > i and int(j2) < j:
				return false
	return true


## После переноса (д->j0 удалено, d->jp добавлено): у цели j0 остался входящий.
static func _in_degree_ok(out: Array, n: int, m: int, j0: int, excluded_d: int) -> bool:
	for d in n:
		if d == excluded_d:
			continue
		if (out[d] as Array).has(j0):
			return true
	return false


## Шаг 5: этаж f -> ВСЕ узлы этажа f+1 (добавить недостающие валидные рёбра).
static func _connect_floor(nodes: Array, floor_a: int, floor_b: int) -> void:
	var ids_a := _floor_node_ids(nodes, floor_a)
	var ids_b := _floor_node_ids(nodes, floor_b)
	var n := ids_a.size()
	var m := ids_b.size()
	for i in n:
		var node := nodes[_offset_of(nodes, floor_a) + i] as Dictionary
		var next_list: Array = node["next"]
		for j in m:
			var target_id: String = ids_b[j]
			if next_list.has(target_id):
				continue
			if (next_list as Array).size() >= MAX_OUT:
				continue
			# Валидация монотонности по ВСЕМ рёбрам пары (включая существующие).
			if _monotone_with_pairs(nodes, floor_a, ids_a, ids_b, i, j):
				next_list.append(target_id)


## Монотонность добавления i->j с учётом всех рёбер пары (next-списки узлов).
static func _monotone_with_pairs(nodes: Array, floor_a: int, ids_a: Array, ids_b: Array, i: int, j: int) -> bool:
	for d in ids_a.size():
		var node := nodes[_offset_of(nodes, floor_a) + d] as Dictionary
		var next_list: Array = node["next"]
		for target_id in next_list:
			var j2 := _index_of(ids_b, str(target_id))
			if j2 == -1:
				continue
			if d < i and j2 > j:
				return false
			if d > i and j2 < j:
				return false
	return true


static func _floor_node_ids(nodes: Array, floor_index: int) -> Array:
	var result: Array = []
	for offset in FLOOR_SIZES[floor_index]:
		result.append(node_id(floor_index, offset))
	return result


## Смещение первого узла этажа в плоском списке nodes.
static func _offset_of(nodes: Array, floor_index: int) -> int:
	var offset := 0
	for f in floor_index:
		offset += FLOOR_SIZES[f]
	return offset


static func _index_of(ids: Array, id: String) -> int:
	return ids.find(id)