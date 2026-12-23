# autoload/ContentDB.gd
# ContentDB — загрузка и валидация данных из data/ и localization/
# (SPECIFICATION.md, 14.1): heroes.json, abilities.json, achievements.json,
# localization/ru.csv. Встречи (data/encounters/act1_*.json) добавит M3B.
#
# Разделение ответственности:
# - load_all(): читает файлы, нормализует запись (id -> StringName, скаляры ->
#   str/bool/int; неизвестные ключи записей СОХРАНЯЮТСЯ для проверки валидатором);
#   фатальные проблемы (нет файла/сломанный JSON/дубль id) -> load_errors.
# - validate_all(): декларативные проверки на загруженных данных
#   ({\"errors\": Array[String], \"warnings\": Array[String]}); кросс-проверка
#   способностей с реестром AbilitySystem (наличие обработчика + kind/scope/
#   enemy_allowed/hero).
# - get_content(): контент-контракт для core/ (Profile/AchievementEngine):
#   {\"heroes\": Dictionary, \"abilities\": Array (порядок каталога), \"achievements\": Array}.
#
# Ошибки — понятные сообщения в лог (файл + поле); «на экран» — M6.
extends Node

const HEROES_PATH := "res://data/heroes.json"
const ABILITIES_PATH := "res://data/abilities.json"
const ACHIEVEMENTS_PATH := "res://data/achievements.json"
const LOCALIZATION_PATH := "res://localization/ru.csv"

## Канонические наборы MVP (6.7/6.8/14.1; ID стабильны и не зависят от текста).
const HERO_IDS := [&"king", &"queen", &"rook", &"bishop", &"knight", &"pawn"]
const HERO_COUNT := 6
const ABILITY_COUNT := 30
const ACHIEVEMENT_COUNT := 11
const XP_THRESHOLDS := [0, 6, 16, 30]
const ALLOWED_KINDS := [&"active", &"passive", &"trigger"]
const ALLOWED_SCOPES := [&"per_piece", &"per_side", &"none"]
const ALLOWED_EVENTS := [&"white_capture", &"encounter_won", &"boss_defeated"]
const ALLOWED_TIERS := [&"regular", &"elite", &"boss"]
const ALLOWED_PIECE_TYPES := [&"king", &"queen", &"rook", &"bishop", &"knight", &"pawn"]
const ICON_PREFIX := "res://assets/ui/abilities/"
## Способности с enemy_allowed = false (ровно 12): XP-пассивки (10) +
## «Феникс» + «Последний рубеж» (6.7, раздел 6 примечаний; остальным 18 — true).
const ENEMY_FORBIDDEN := [
	&"king_royal_decree", &"queen_harvest", &"queen_inspiration", &"rook_siege",
	&"bishop_duelist", &"bishop_blessing", &"knight_raider", &"knight_banner",
	&"pawn_veterans", &"pawn_phalanx", &"queen_phoenix", &"king_last_stand"]

## Загруженные данные (нормализованные; публичные — тесты мутируют их для
## проверки валидатора на битых данных).
var heroes: Dictionary = {}             # StringName id -> запись героя
var abilities: Dictionary = {}          # StringName id -> запись способности
var ability_order: Array = []           # порядок каталога (abilities.json)
var achievements: Array = []            # каталог подвигов (achievements.json)
var localization: Dictionary = {}       # String ключ -> String (ru)
var load_errors: Array[String] = []
var load_warnings: Array[String] = []
var _loaded := false


func _ready() -> void:
	load_all()


## Загрузка всех файлов; при фатальных ошибках load_errors непустой и
## возвращаемое значение false (загрузка «прерывается»: validate_all вернёт
## эти ошибки). Пути переопределяются в тестах (битые файлы в user://).
func load_all(
	heroes_path: String = HEROES_PATH,
	abilities_path: String = ABILITIES_PATH,
	achievements_path: String = ACHIEVEMENTS_PATH,
	localization_path: String = LOCALIZATION_PATH) -> bool:
	load_errors.clear()
	load_warnings.clear()
	_loaded = false
	heroes = {}
	abilities = {}
	ability_order = []
	achievements = []
	localization = {}
	_load_heroes(heroes_path)
	_load_abilities(abilities_path)
	_load_achievements(achievements_path)
	_load_localization(localization_path)
	if not load_errors.is_empty():
		for message in load_errors:
			push_error("[ContentDB] " + message)
		for warning in load_warnings:
			push_warning("[ContentDB] " + warning)
		return false
	_loaded = true
	return true


## Валидация загруженных данных. Возвращает {"errors": Array[String],
## "warnings": Array[String]}. Если загрузка прервалась — ошибки = load_errors.
func validate_all() -> Dictionary:
	var errors: Array[String] = []
	var warnings: Array[String] = []
	if not _loaded:
		for message in load_errors:
			errors.append(message)
		for warning in load_warnings:
			warnings.append(warning)
		return {"errors": errors, "warnings": warnings}
	for warning in load_warnings:
		warnings.append(warning)
	_validate_heroes(errors, warnings)
	_validate_abilities(errors, warnings)
	_validate_achievements(errors, warnings)
	_validate_localization(errors, warnings)
	return {"errors": errors, "warnings": warnings}


## Контент-контракт для core/meta и core/run (без зависимостей от core/rules):
## abilities — массив в порядке каталога; achievements — массив каталога.
func get_content() -> Dictionary:
	var ordered_abilities: Array = []
	for id in ability_order:
		if abilities.has(id):
			ordered_abilities.append(abilities[id])
	return {
		"heroes": heroes,
		"abilities": ordered_abilities,
		"achievements": achievements,
	}


# ============================================================================
# Загрузка
# ============================================================================

func _load_heroes(path: String) -> void:
	var data: Variant = _parse_json(path)
	if data == null:
		return
	if not (data is Dictionary):
		_err("%s: корень heroes.json должен быть объектом" % path)
		return
	var source: Dictionary = data
	for hero_key in source.keys():
		var hero_id := StringName(str(hero_key))
		var entry: Variant = source[hero_key]
		if not (entry is Dictionary):
			_err("%s: запись героя '%s' должна быть объектом" % [path, hero_key])
			continue
		var raw: Dictionary = entry
		if not (raw.get("ability_pool", null) is Array):
			_warn("%s: герой '%s': ability_pool должен быть массивом" % [path, hero_key])
		if not (raw.get("xp_thresholds", null) is Array):
			_warn("%s: герой '%s': xp_thresholds должен быть массивом" % [path, hero_key])
		var record: Dictionary = raw.duplicate(true)
		record["name_key"] = str(raw.get("name_key", ""))
		record["xp_thresholds"] = raw.get("xp_thresholds", [])
		record["ability_pool"] = _to_stringname_array(raw.get("ability_pool", []))
		heroes[hero_id] = record


func _load_abilities(path: String) -> void:
	var data: Variant = _parse_json(path)
	if data == null:
		return
	if not (data is Array):
		_err("%s: корень abilities.json должен быть массивом" % path)
		return
	var source: Array = data
	for entry in source:
		if not (entry is Dictionary):
			_err("%s: запись способности должна быть объектом" % path)
			continue
		var raw: Dictionary = entry
		var id := StringName(str(raw.get("id", "")))
		if id == StringName(""):
			_err("%s: запись способности без id" % path)
			continue
		if abilities.has(id):
			_err("%s: дубль id способности '%s'" % [path, id])
			continue
		if not (raw.get("params", null) is Dictionary):
			_warn("%s: способность '%s': params должен быть объектом" % [path, id])
		if not (raw.get("enemy_allowed", null) is bool):
			_warn("%s: способность '%s': enemy_allowed должен быть true/false" % [path, id])
		if not (raw.get("unlocked_by_default", null) is bool):
			_warn("%s: способность '%s': unlocked_by_default должен быть true/false" % [path, id])
		var record: Dictionary = raw.duplicate(true)
		record["id"] = id
		record["hero"] = StringName(str(raw.get("hero", "")))
		record["name_key"] = str(raw.get("name_key", ""))
		record["desc_key"] = str(raw.get("desc_key", ""))
		record["kind"] = StringName(str(raw.get("kind", "")))
		record["icon"] = str(raw.get("icon", ""))
		record["enemy_allowed"] = bool(raw.get("enemy_allowed", false))
		record["usage_scope"] = StringName(str(raw.get("usage_scope", "")))
		record["unlocked_by_default"] = bool(raw.get("unlocked_by_default", false))
		record["params"] = raw.get("params", {})
		abilities[id] = record
		if not ability_order.has(id):
			ability_order.append(id)


func _load_achievements(path: String) -> void:
	var data: Variant = _parse_json(path)
	if data == null:
		return
	if not (data is Array):
		_err("%s: корень achievements.json должен быть массивом" % path)
		return
	var source: Array = data
	for entry in source:
		if not (entry is Dictionary):
			_err("%s: запись подвига должна быть объектом" % path)
			continue
		var raw: Dictionary = entry
		var id := StringName(str(raw.get("id", "")))
		if id == StringName(""):
			_err("%s: запись подвига без id" % path)
			continue
		if not (raw.get("condition", null) is Dictionary):
			_err("%s: подвиг '%s': condition должен быть объектом" % [path, id])
			continue
		if not (raw.get("reward_abilities", null) is Array):
			_warn("%s: подвиг '%s': reward_abilities должен быть массивом" % [path, id])
		var record: Dictionary = raw.duplicate(true)
		record["id"] = id
		record["name_key"] = str(raw.get("name_key", ""))
		record["desc_key"] = str(raw.get("desc_key", ""))
		record["event"] = StringName(str(raw.get("event", "")))
		record["reward_abilities"] = _to_stringname_array(raw.get("reward_abilities", []))
		record["condition"] = _normalize_condition(raw["condition"])
		achievements.append(record)


func _load_localization(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		_err("не удалось открыть %s (код %d)" % [path, FileAccess.get_open_error()])
		return
	var text := file.get_as_text()
	file.close()
	if text.begins_with("\ufeff"):
		text = text.substr(1)
	var lines := text.split("\n")
	if lines.is_empty():
		_err("%s: файл пуст" % path)
		return
	var header := _csv_split_line(lines[0])
	if header.size() < 2 or header[0] != "keys" or header[1] != "ru":
		_err("%s: заголовок должен быть 'keys,ru' (получено '%s')" % [path, lines[0]])
		return
	for index in range(1, lines.size()):
		var line: String = lines[index]
		if line.ends_with("\r"):
			line = line.substr(0, line.length() - 1)
		if line.strip_edges().is_empty():
			continue
		var fields := _csv_split_line(line)
		var key := fields[0] if fields.size() > 0 else ""
		if key.is_empty():
			_err("%s: строка %d: пустой ключ" % [path, index + 1])
			continue
		if localization.has(key):
			_err("%s: дубль ключа '%s' (строка %d)" % [path, key, index + 1])
			continue
		var value := ""
		for field_index in range(1, fields.size()):
			if field_index > 1:
				value += ","
			value += fields[field_index]
		if value.is_empty():
			_err("%s: ключ '%s': пустое значение (строка %d)" % [path, key, index + 1])
			continue
		localization[key] = value


## JSON-файл: парсинг с понятной ошибкой (строка/сообщение); BOM снимается.
func _parse_json(path: String) -> Variant:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		_err("не удалось открыть %s (код %d)" % [path, FileAccess.get_open_error()])
		return null
	var text := file.get_as_text()
	file.close()
	if text.begins_with("\ufeff"):
		text = text.substr(1)
	var json := JSON.new()
	var parse_error := json.parse(text)
	if parse_error != OK:
		_err("%s: ошибка JSON на строке %d: %s" % [path, json.get_error_line(), json.get_error_message()])
		return null
	return json.data


## Нормализация условия подвига: известные поля приводятся к типам,
## неизвестные ключи сохраняются (их отловит валидатор по типу условия).
func _normalize_condition(raw: Dictionary) -> Dictionary:
	var condition: Dictionary = raw.duplicate(true)
	if condition.has("type"):
		condition["type"] = StringName(str(condition["type"]))
	if condition.has("encounter_id"):
		condition["encounter_id"] = str(condition["encounter_id"])
	if condition.has("tier") and condition["tier"] is Array:
		var tiers: Array = []
		for tier in condition["tier"]:
			tiers.append(str(tier))
		condition["tier"] = tiers
	elif condition.has("tier"):
		condition["tier"] = str(condition["tier"])
	if condition.has("require_promoted_to_queen"):
		condition["require_promoted_to_queen"] = bool(condition["require_promoted_to_queen"])
	if condition.has("max_white_losses"):
		condition["max_white_losses"] = int(condition["max_white_losses"])
	if condition.has("max_total_pieces"):
		condition["max_total_pieces"] = int(condition["max_total_pieces"])
	if condition.has("min_queen_captured_count"):
		condition["min_queen_captured_count"] = int(condition["min_queen_captured_count"])
	if condition.has("min_pieces_of_type") and condition["min_pieces_of_type"] is Dictionary:
		var counts: Dictionary = {}
		for type_key in condition["min_pieces_of_type"].keys():
			counts[StringName(str(type_key))] = int(condition["min_pieces_of_type"][type_key])
		condition["min_pieces_of_type"] = counts
	return condition


func _to_stringname_array(raw: Variant) -> Array:
	var result: Array = []
	if raw is Array:
		for item in raw:
			result.append(StringName(str(item)))
	return result


## CSV-строка (RFC4180-подобный): учёт кавычек и ""-экранирования.
func _csv_split_line(line: String) -> PackedStringArray:
	var result := PackedStringArray()
	var current := ""
	var in_quotes := false
	var index := 0
	while index < line.length():
		var character := line[index]
		if in_quotes:
			if character == "\"":
				if index + 1 < line.length() and line[index + 1] == "\"":
					current += "\""
					index += 1
				else:
					in_quotes = false
			else:
				current += character
		else:
			if character == "\"":
				in_quotes = true
			elif character == ",":
				result.append(current)
				current = ""
			else:
				current += character
		index += 1
	result.append(current)
	return result


func _err(message: String) -> void:
	load_errors.append(message)


func _warn(message: String) -> void:
	load_warnings.append(message)


# ============================================================================
# Валидация (14.1; чек-лист M3A §2)
# ============================================================================

func _validate_heroes(errors: Array[String], warnings: Array[String]) -> void:
	for hero_id in HERO_IDS:
		if not heroes.has(hero_id):
			errors.append("heroes.json: отсутствует герой '%s'" % hero_id)
	for hero_key in heroes.keys():
		if not HERO_IDS.has(StringName(str(hero_key))):
			errors.append("heroes.json: неизвестный герой '%s' (ожидаются: %s)" % [hero_key, str(HERO_IDS)])
	var pooled: Dictionary = {}  # ability_id -> true (биекция пулы <-> каталог)
	for hero_id in HERO_IDS:
		if not heroes.has(hero_id):
			continue
		var record: Dictionary = heroes[hero_id]
		_check_unknown_fields("heroes.json", "герой '%s'" % hero_id, record,
			["name_key", "xp_thresholds", "ability_pool"], errors)
		var name_key := String(record.get("name_key", ""))
		if name_key.is_empty():
			errors.append("heroes.json: герой '%s': пустой name_key" % hero_id)
		var thresholds: Variant = record.get("xp_thresholds", null)
		if not (thresholds is Array) or (thresholds as Array).size() != XP_THRESHOLDS.size():
			errors.append("heroes.json: герой '%s': xp_thresholds — массив из %d чисел" % [hero_id, XP_THRESHOLDS.size()])
		else:
			var mismatch := false
			for index in XP_THRESHOLDS.size():
				if int((thresholds as Array)[index]) != int(XP_THRESHOLDS[index]):
					mismatch = true
			if mismatch:
				errors.append("heroes.json: герой '%s': xp_thresholds должны быть %s (получено %s)" % [hero_id, str(XP_THRESHOLDS), str(thresholds)])
		var pool: Variant = record.get("ability_pool", null)
		if not (pool is Array):
			errors.append("heroes.json: герой '%s': ability_pool должен быть массивом" % hero_id)
			continue
		var pool_array: Array = pool
		if pool_array.size() != 5:
			errors.append("heroes.json: герой '%s': ability_pool — 5 способностей (получено %d)" % [hero_id, pool_array.size()])
		var unlocked_count := 0
		var first_unlockable_index := -1
		var seen_in_pool: Dictionary = {}
		for index in pool_array.size():
			var ability_id := StringName(str(pool_array[index]))
			if seen_in_pool.has(ability_id):
				errors.append("heroes.json: герой '%s': дубль способности '%s' в пуле" % [hero_id, ability_id])
			seen_in_pool[ability_id] = true
			if not abilities.has(ability_id):
				errors.append("heroes.json: герой '%s': способность '%s' отсутствует в abilities.json" % [hero_id, ability_id])
				continue
			var ability: Dictionary = abilities[ability_id]
			var ability_hero := StringName(str(ability.get("hero", &"")))
			if ability_hero != hero_id:
				errors.append("heroes.json: герой '%s': способность '%s' принадлежит герою '%s'" % [hero_id, ability_id, ability_hero])
			if bool(ability.get("unlocked_by_default", false)):
				unlocked_count += 1
			elif first_unlockable_index == -1:
				first_unlockable_index = index
			if pooled.has(ability_id):
				errors.append("abilities.json: способность '%s' входит в пулы нескольких героев" % ability_id)
			pooled[ability_id] = true
		if unlocked_count != 3:
			errors.append("heroes.json: герой '%s': ровно 3 стартовые способности (получено %d)" % [hero_id, unlocked_count])
		if first_unlockable_index != -1 and first_unlockable_index != 3:
			errors.append("heroes.json: герой '%s': ability_pool — сначала 3 стартовые, затем 2 открываемые (первая открываемая на позиции %d)" % [hero_id, first_unlockable_index])
	for ability_id in abilities.keys():
		if not pooled.has(ability_id):
			errors.append("abilities.json: способность '%s' не входит ни в один ability_pool" % ability_id)


func _validate_abilities(errors: Array[String], warnings: Array[String]) -> void:
	if abilities.size() != ABILITY_COUNT:
		errors.append("abilities.json: ожидается %d способностей (получено %d)" % [ABILITY_COUNT, abilities.size()])
	if ability_order.size() != abilities.size():
		errors.append("abilities.json: порядок каталога (%d) не совпадает с числом способностей (%d)" % [ability_order.size(), abilities.size()])
	var ordered_seen: Dictionary = {}
	for id in ability_order:
		var key := StringName(str(id))
		if ordered_seen.has(key):
			errors.append("abilities.json: дубль id '%s' в порядке каталога" % key)
		ordered_seen[key] = true
		if not abilities.has(key):
			errors.append("abilities.json: каталог ссылается на отсутствующую способность '%s'" % key)
	for id in abilities.keys():
		if not ordered_seen.has(id):
			errors.append("abilities.json: способность '%s' отсутствует в порядке каталога" % id)
	for id in abilities.keys():
		var record: Dictionary = abilities[id]
		_check_unknown_fields("abilities.json", "способность '%s'" % id, record,
			["id", "hero", "name_key", "desc_key", "kind", "icon", "enemy_allowed",
				"usage_scope", "unlocked_by_default", "params"], errors)
		var hero := StringName(str(record.get("hero", &"")))
		if not HERO_IDS.has(hero):
			errors.append("abilities.json: '%s': неизвестный герой '%s'" % [id, hero])
		var kind := StringName(str(record.get("kind", &"")))
		if not ALLOWED_KINDS.has(kind):
			errors.append("abilities.json: '%s': kind '%s' (допустимы active/passive/trigger)" % [id, kind])
		var scope := StringName(str(record.get("usage_scope", &"")))
		if not ALLOWED_SCOPES.has(scope):
			errors.append("abilities.json: '%s': usage_scope '%s' (допустимы per_piece/per_side/none)" % [id, scope])
		var expected_icon := ICON_PREFIX + String(id) + ".png"
		if String(record.get("icon", "")) != expected_icon:
			errors.append("abilities.json: '%s': icon '%s' (ожидался '%s')" % [id, record.get("icon", ""), expected_icon])
		var expected_enemy := not ENEMY_FORBIDDEN.has(id)
		if bool(record.get("enemy_allowed", false)) != expected_enemy:
			errors.append("abilities.json: '%s': enemy_allowed=%s (ожидалось %s)" % [id, record.get("enemy_allowed", false), expected_enemy])
		if not (record.get("params", null) is Dictionary):
			errors.append("abilities.json: '%s': params должен быть объектом" % id)
		if String(record.get("name_key", "")).is_empty():
			errors.append("abilities.json: '%s': пустой name_key" % id)
		if String(record.get("desc_key", "")).is_empty():
			errors.append("abilities.json: '%s': пустой desc_key" % id)
		# Кросс-проверка с реестром AbilitySystem (наличие обработчика + мета).
		var meta := AbilitySystem.get_ability_meta(id)
		if meta.is_empty():
			errors.append("abilities.json: '%s': нет обработчика в AbilitySystem" % id)
		else:
			var meta_hero := StringName(str(meta.get("hero", &"")))
			if meta_hero != hero:
				errors.append("abilities.json: '%s': hero '%s' не совпадает с AbilitySystem '%s'" % [id, hero, meta_hero])
			var meta_kind := StringName(str(meta.get("kind", &"")))
			if meta_kind != kind:
				errors.append("abilities.json: '%s': kind '%s' не совпадает с AbilitySystem '%s'" % [id, kind, meta_kind])
			var meta_scope := StringName(str(meta.get("scope", &"none")))
			if meta_scope != scope:
				errors.append("abilities.json: '%s': usage_scope '%s' не совпадает с AbilitySystem '%s'" % [id, scope, meta_scope])
			if bool(meta.get("enemy_allowed", false)) != expected_enemy:
				errors.append("abilities.json: '%s': enemy_allowed не совпадает с AbilitySystem" % id)
	# Обратная проверка: все обработчики реестра есть в данных.
	for registered_id in AbilitySystem.ability_ids():
		if not abilities.has(registered_id):
			errors.append("AbilitySystem: способность '%s' зарегистрирована, но отсутствует в abilities.json" % registered_id)


func _validate_achievements(errors: Array[String], warnings: Array[String]) -> void:
	if achievements.size() != ACHIEVEMENT_COUNT:
		errors.append("achievements.json: ожидается %d подвигов (получено %d)" % [ACHIEVEMENT_COUNT, achievements.size()])
	var seen_ids: Dictionary = {}
	var reward_counts: Dictionary = {}  # ability_id -> число подвигов, наградивших её
	for entry in achievements:
		if not (entry is Dictionary):
			errors.append("achievements.json: запись подвига должна быть объектом")
			continue
		var record: Dictionary = entry
		var id := StringName(str(record.get("id", "")))
		if id == StringName(""):
			errors.append("achievements.json: запись подвига без id")
			continue
		if seen_ids.has(id):
			errors.append("achievements.json: дубль id подвига '%s'" % id)
			continue
		seen_ids[id] = true
		_check_unknown_fields("achievements.json", "подвиг '%s'" % id, record,
			["id", "name_key", "desc_key", "event", "reward_abilities", "condition"], errors)
		if String(record.get("name_key", "")).is_empty():
			errors.append("achievements.json: '%s': пустой name_key" % id)
		if String(record.get("desc_key", "")).is_empty():
			errors.append("achievements.json: '%s': пустой desc_key" % id)
		var event := StringName(str(record.get("event", &"")))
		if not ALLOWED_EVENTS.has(event):
			errors.append("achievements.json: '%s': event '%s' (допустимы white_capture/encounter_won/boss_defeated)" % [id, event])
		var rewards: Variant = record.get("reward_abilities", null)
		if not (rewards is Array):
			errors.append("achievements.json: '%s': reward_abilities должен быть массивом" % id)
			rewards = []
		for reward in rewards:
			var reward_id := StringName(str(reward))
			if not abilities.has(reward_id):
				errors.append("achievements.json: '%s': награда '%s' отсутствует в abilities.json" % [id, reward_id])
				continue
			if bool(abilities[reward_id].get("unlocked_by_default", false)):
				errors.append("achievements.json: '%s': награждает стартовую способность '%s' (награждаются только unlocked_by_default=false)" % [id, reward_id])
			reward_counts[reward_id] = int(reward_counts.get(reward_id, 0)) + 1
		var condition: Variant = record.get("condition", null)
		if not (condition is Dictionary):
			errors.append("achievements.json: '%s': condition должен быть объектом" % id)
			continue
		var condition_type := StringName(str((condition as Dictionary).get("type", &"")))
		# Каноническое соответствие (14.1): white_capture ↔ capture_any.
		var event_matches: bool = condition_type == event or (event == &"white_capture" and condition_type == &"capture_any")
		if not event_matches:
			errors.append("achievements.json: '%s': event '%s' не совпадает с condition.type '%s'" % [id, event, condition_type])
		_validate_condition(id, condition_type, condition as Dictionary, errors)
	# Каждая открываемая способность награждена РОВНО одним подвигом; всего 12 наград.
	var total_rewards := 0
	for reward_id in reward_counts.keys():
		var count := int(reward_counts[reward_id])
		total_rewards += count
		if count != 1:
			errors.append("achievements.json: способность '%s' награждена %d раз (ожидался ровно 1)" % [reward_id, count])
	if total_rewards != 12:
		errors.append("achievements.json: всего наград %d (ожидалось 12)" % total_rewards)
	for ability_id in abilities.keys():
		if not bool(abilities[ability_id].get("unlocked_by_default", false)) and not reward_counts.has(ability_id):
			errors.append("achievements.json: открываемая способность '%s' не покрыта ни одним подвигом" % ability_id)


func _validate_condition(id: StringName, condition_type: StringName, condition: Dictionary, errors: Array[String]) -> void:
	match condition_type:
		&"capture_any":
			_check_unknown_fields("achievements.json", "подвиг '%s'.condition" % id, condition, ["type"], errors)
		&"encounter_won":
			_check_unknown_fields("achievements.json", "подвиг '%s'.condition" % id, condition,
				["type", "encounter_id", "tier", "require_promoted_to_queen", "max_white_losses"], errors)
			if condition.has("encounter_id") and String(condition["encounter_id"]).is_empty():
				errors.append("achievements.json: '%s': condition.encounter_id пуст (существование встречи проверит M3B)" % id)
			if condition.has("tier"):
				var tier: Variant = condition["tier"]
				if tier is Array:
					if (tier as Array).is_empty():
						errors.append("achievements.json: '%s': condition.tier пуст" % id)
					for tier_item in tier:
						if not ALLOWED_TIERS.has(StringName(str(tier_item))):
							errors.append("achievements.json: '%s': condition.tier '%s' (допустимы regular/elite/boss)" % [id, tier_item])
				elif not ALLOWED_TIERS.has(StringName(str(tier))):
					errors.append("achievements.json: '%s': condition.tier '%s' (допустимы regular/elite/boss)" % [id, tier])
			if condition.has("require_promoted_to_queen") and not (condition["require_promoted_to_queen"] is bool):
				errors.append("achievements.json: '%s': condition.require_promoted_to_queen — bool" % id)
			if condition.has("max_white_losses"):
				var losses: Variant = condition["max_white_losses"]
				if not (losses is int) or int(losses) < 0:
					errors.append("achievements.json: '%s': condition.max_white_losses — целое >= 0" % id)
		&"boss_defeated":
			_check_unknown_fields("achievements.json", "подвиг '%s'.condition" % id, condition,
				["type", "max_total_pieces", "min_pieces_of_type", "min_queen_captured_count"], errors)
			if condition.has("max_total_pieces"):
				var max_total: Variant = condition["max_total_pieces"]
				if not (max_total is int) or int(max_total) < 1:
					errors.append("achievements.json: '%s': condition.max_total_pieces — целое >= 1" % id)
			if condition.has("min_queen_captured_count"):
				var min_queen: Variant = condition["min_queen_captured_count"]
				if not (min_queen is int) or int(min_queen) < 0:
					errors.append("achievements.json: '%s': condition.min_queen_captured_count — целое >= 0" % id)
			if condition.has("min_pieces_of_type"):
				var types: Variant = condition["min_pieces_of_type"]
				if not (types is Dictionary):
					errors.append("achievements.json: '%s': condition.min_pieces_of_type — объект" % id)
				else:
					for type_key in (types as Dictionary).keys():
						if not ALLOWED_PIECE_TYPES.has(StringName(str(type_key))):
							errors.append("achievements.json: '%s': min_pieces_of_type — неизвестный тип '%s'" % [id, type_key])
						var amount: Variant = (types as Dictionary)[type_key]
						if not (amount is int) or int(amount) < 1:
							errors.append("achievements.json: '%s': min_pieces_of_type['%s'] — целое >= 1" % [id, type_key])
		_:
			errors.append("achievements.json: '%s': неизвестный condition.type '%s'" % [id, condition_type])


func _validate_localization(errors: Array[String], warnings: Array[String]) -> void:
	var referenced: Dictionary = {}  # ключ -> контекст (для ошибок и «лишних»)
	for hero_id in heroes.keys():
		var record: Dictionary = heroes[hero_id]
		var name_key := String(record.get("name_key", ""))
		var expected := "HERO_" + String(hero_id).to_upper() + "_NAME"
		if name_key != expected:
			errors.append("heroes.json: герой '%s': name_key '%s' (ожидался '%s')" % [hero_id, name_key, expected])
		if not name_key.is_empty():
			referenced[name_key] = "герой '%s'" % hero_id
	for ability_id in abilities.keys():
		var record: Dictionary = abilities[ability_id]
		var upper_id := String(ability_id).to_upper()
		var expected_name := "ABL_" + upper_id + "_NAME"
		var expected_desc := "ABL_" + upper_id + "_DESC"
		if String(record.get("name_key", "")) != expected_name:
			errors.append("abilities.json: '%s': name_key '%s' (ожидался '%s')" % [ability_id, record.get("name_key", ""), expected_name])
		if String(record.get("desc_key", "")) != expected_desc:
			errors.append("abilities.json: '%s': desc_key '%s' (ожидался '%s')" % [ability_id, record.get("desc_key", ""), expected_desc])
		if not String(record.get("name_key", "")).is_empty():
			referenced[String(record.get("name_key", ""))] = "способность '%s'" % ability_id
		if not String(record.get("desc_key", "")).is_empty():
			referenced[String(record.get("desc_key", ""))] = "способность '%s'" % ability_id
	for entry in achievements:
		if not (entry is Dictionary):
			continue
		var achievement_id := StringName(str((entry as Dictionary).get("id", "")))
		if achievement_id == StringName(""):
			continue
		# ID подвигов уже имеют префикс "ach_": ACH_<ID без префикса>_NAME.
		var upper_id := String(achievement_id).trim_prefix("ach_").to_upper()
		var record: Dictionary = entry
		if String(record.get("name_key", "")) != "ACH_" + upper_id + "_NAME":
			errors.append("achievements.json: '%s': name_key '%s' (ожидался 'ACH_%s_NAME')" % [achievement_id, record.get("name_key", ""), upper_id])
		if String(record.get("desc_key", "")) != "ACH_" + upper_id + "_DESC":
			errors.append("achievements.json: '%s': desc_key '%s' (ожидался 'ACH_%s_DESC')" % [achievement_id, record.get("desc_key", ""), upper_id])
		if not String(record.get("name_key", "")).is_empty():
			referenced[String(record.get("name_key", ""))] = "подвиг '%s'" % achievement_id
		if not String(record.get("desc_key", "")).is_empty():
			referenced[String(record.get("desc_key", ""))] = "подвиг '%s'" % achievement_id
	for key in referenced.keys():
		if not localization.has(key):
			errors.append("ru.csv: отсутствует ключ '%s' (нужен: %s)" % [key, referenced[key]])
	# Лишние ключи — предупреждение (UI_*-ключи появятся в M6).
	for key in localization.keys():
		if not referenced.has(key):
			warnings.append("ru.csv: лишний ключ '%s' (не используется данными; UI-ключи будут в M6)" % key)


## Неизвестные поля записи (критичные места: запись героя/способности/подвига).
func _check_unknown_fields(file: String, context: String, record: Dictionary, allowed: Array, errors: Array[String]) -> void:
	for key in record.keys():
		var key_string := str(key)
		if not allowed.has(key_string):
			errors.append("%s: %s: неизвестное поле '%s'" % [file, context, key_string])