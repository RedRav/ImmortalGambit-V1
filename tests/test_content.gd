# tests/test_content.gd
# Тесты контента (SPECIFICATION.md, 14.1, 15.4; задача M3A): валидация
# реальных данных + битые данные (валидатор возвращает ошибки).
# Группа: content (фильтр --filter=test_content).
# Битые файлы — user://test_content_* (удаляются после теста).
extends "res://tests/assertions.gd"


## Node-экземпляры, созданные тестами (освобождаются в _teardown: Node не
## RefCounted — без free() утечка ObjectDB при выходе).
var _created: Array = []


## Новый экземпляр ContentDB вне дерева (без Variant-возврата member-доступ
## к non-Node полям был бы недоступен).
func _new_db() -> Variant:
	var script := load("res://autoload/ContentDB.gd")
	assert_not_null(script, "ContentDB.gd загружается")
	var db: Variant = script.new()
	_created.append(db)
	return db


## ContentDB с загруженными реальными данными (load_all обязан пройти).
func _real_db() -> Variant:
	var db = _new_db()
	assert_true(db.load_all(), "load_all() реальных данных (ошибки: %s)" % str(db.load_errors))
	return db


func _cleanup(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


## Хук раннера (после всех тестов файла): освободить Node-экземпляры.
func _teardown() -> void:
	for instance in _created:
		if is_instance_valid(instance):
			instance.free()
	_created.clear()


func _has_error_with(errors: Array, fragment: String) -> bool:
	for error in errors:
		if String(error).contains(fragment):
			return true
	return false


func _has_warning_with(warnings: Array, fragment: String) -> bool:
	for warning in warnings:
		if String(warning).contains(fragment):
			return true
	return false


## Найти запись встречи по id (для мутаций в тестах отклонений).
func _find_encounter(db: Variant, id: String) -> Dictionary:
	for entry in db.encounters:
		if str((entry as Dictionary).get("id", "")) == id:
			return entry
	return {}


## Первая фаза встречи (для мутаций enemy_upgrades/fen).
func _first_phase(encounter: Dictionary) -> Dictionary:
	var phases: Array = encounter.get("phases", [])
	return phases[0] if not phases.is_empty() else {}


## Реальные данные проходят валидацию без ошибок (основной чек validate_content).
func test_real_data_validates() -> void:
	var db = _real_db()
	var result = db.validate_all()
	var errors: Array = result["errors"]
	assert_true(errors.is_empty(), "валидация реальных данных: ошибки: %s" % str(errors))
	assert_eq(db.heroes.size(), 6, "6 героев")
	assert_eq(db.abilities.size(), 30, "30 способностей")
	assert_eq(db.achievements.size(), 11, "11 подвигов")
	assert_eq(db.encounters.size(), 11, "11 встреч (8 regular + 2 elite + 1 boss)")
	# M8: +UI_RESET_CONFIRM_WORD (слово подтверждения сброса — ключ вместо
	# русской строки в settings.gd, 16.5).
	assert_eq(db.localization.size(), 287, "287 ключей локализации (88 + 46 ENC_ + 153 UI_*)")
	# Контракт get_content() для core/:
	var content = db.get_content()
	assert_eq((content["abilities"] as Array).size(), 30, "контент.abilities — массив каталога")
	assert_eq((content["achievements"] as Array).size(), 11, "контент.achievements — массив каталога")
	assert_eq((content["heroes"] as Dictionary).size(), 6, "контент.heroes")
	assert_eq((content["encounters"] as Array).size(), 11, "контент.encounters — массив каталога встреч")


## Дубль ID подвига (Array-каталог допускает дубли — ловит валидатор).
func test_broken_duplicate_achievement_id() -> void:
	var db = _real_db()
	db.achievements.append(db.achievements[0].duplicate(true))
	var errors: Array = db.validate_all()["errors"]
	assert_true(_has_error_with(errors, "дубль id подвига"), "дубль ID подвига ловится: %s" % str(errors))


## Подвиг не награждает стартовую способность.
func test_broken_starter_ability_in_reward() -> void:
	var db = _real_db()
	db.achievements[0]["reward_abilities"] = [&"king_double_step"]
	var errors: Array = db.validate_all()["errors"]
	assert_true(_has_error_with(errors, "стартовую способность"), "награда стартовой способностью ловится: %s" % str(errors))


## Каждая открываемая способность покрыта ровно одним подвигом.
func test_broken_unlockable_not_covered() -> void:
	var db = _real_db()
	# pawn_bayonet перестаёт награждаться (заменяем на другую открываемую):
	db.achievements[0]["reward_abilities"] = [&"pawn_reform"]
	var errors: Array = db.validate_all()["errors"]
	assert_true(_has_error_with(errors, "pawn_bayonet"), "непокрытая открываемая способность ловится: %s" % str(errors))
	assert_true(_has_error_with(errors, "pawn_reform"), "двойная награда ловится: %s" % str(errors))


## enemy_allowed — по каноническому списку (12 false / 18 true).
func test_broken_enemy_allowed() -> void:
	var db = _real_db()
	db.abilities[&"king_double_step"]["enemy_allowed"] = false  # должна быть true
	db.abilities[&"rook_knight_bane"]["enemy_allowed"] = false  # должна быть true
	var errors: Array = db.validate_all()["errors"]
	assert_true(_has_error_with(errors, "king_double_step"), "enemy_allowed true->false ловится: %s" % str(errors))
	var db2 = _real_db()
	db2.abilities[&"pawn_veterans"]["enemy_allowed"] = true  # должна быть false
	var errors2: Array = db2.validate_all()["errors"]
	assert_true(_has_error_with(errors2, "pawn_veterans"), "enemy_allowed false->true ловится: %s" % str(errors2))


## Все ключи HERO_*/ABL_*/ACH_* из данных существуют в ru.csv.
func test_broken_missing_localization_key() -> void:
	var db = _real_db()
	db.localization.erase("ABL_KING_SWAP_NAME")
	var errors: Array = db.validate_all()["errors"]
	assert_true(_has_error_with(errors, "ABL_KING_SWAP_NAME"), "отсутствующий ключ локализации ловится: %s" % str(errors))


## ID из пула существуют; hero способности совпадает с героем пула.
func test_broken_unknown_hero_in_pool() -> void:
	var db = _real_db()
	db.heroes[&"king"]["ability_pool"][0] = &"queen_harvest"
	var errors: Array = db.validate_all()["errors"]
	assert_true(_has_error_with(errors, "queen_harvest"), "чужая способность в пуле ловится: %s" % str(errors))
	var db2 = _real_db()
	db2.heroes[&"king"]["ability_pool"][0] = &"nonexistent_ability"
	var errors2: Array = db2.validate_all()["errors"]
	assert_true(_has_error_with(errors2, "nonexistent_ability"), "несуществующий ID в пуле ловится: %s" % str(errors2))


## Дубль ID способности — фатальная ошибка загрузки (Store не допускает дублей).
func test_broken_duplicate_ability_id_via_file() -> void:
	var path := "user://test_content_dup_abilities.json"
	var json := JSON.new()
	assert_eq(json.parse(FileAccess.get_file_as_string("res://data/abilities.json")), OK, "abilities.json парсится")
	var entries: Array = json.data
	entries.append(entries[0])  # дубль king_double_step
	var file := FileAccess.open(path, FileAccess.WRITE)
	assert_not_null(file, "временный файл создаётся")
	file.store_string(JSON.stringify(entries, "  "))
	file.close()
	var db = _new_db()
	var loaded: bool = db.load_all("res://data/heroes.json", path)
	assert_false(loaded, "дубль ID способности — ошибка загрузки")
	assert_true(_has_error_with(db.load_errors, "дубль id способности"), "сообщение про дубль: %s" % str(db.load_errors))
	_cleanup(path)


## Неизвестное поле записи — ошибка валидатора (критичные места: схемы записей).
func test_broken_heroes_unknown_field() -> void:
	var path := "user://test_content_heroes_field.json"
	var json := JSON.new()
	assert_eq(json.parse(FileAccess.get_file_as_string("res://data/heroes.json")), OK, "heroes.json парсится")
	var data: Dictionary = json.data
	data["king"]["extra_field"] = 42
	var file := FileAccess.open(path, FileAccess.WRITE)
	assert_not_null(file, "временный файл создаётся")
	file.store_string(JSON.stringify(data, "  "))
	file.close()
	var db = _new_db()
	assert_true(db.load_all(path), "загрузка с неизвестным полем проходит")
	var errors: Array = db.validate_all()["errors"]
	assert_true(_has_error_with(errors, "extra_field"), "неизвестное поле ловится: %s" % str(errors))
	_cleanup(path)


## CSV с неверным заголовком — ошибка загрузки.
func test_broken_csv_header() -> void:
	var path := "user://test_content_bad_csv.csv"
	var file := FileAccess.open(path, FileAccess.WRITE)
	assert_not_null(file, "временный CSV создаётся")
	file.store_string("key,value\nHERO_KING_NAME=Король\n")
	file.close()
	var db = _new_db()
	var loaded: bool = db.load_all("res://data/heroes.json", "res://data/abilities.json", "res://data/achievements.json", path)
	assert_false(loaded, "CSV с неверным заголовком — ошибка")
	assert_true(_has_error_with(db.load_errors, "keys,ru"), "сообщение про заголовок: %s" % str(db.load_errors))
	_cleanup(path)


# ============================================================================
# Встречи (M3B, 7.3/9.1/14.1): отклонения битых данных
# ============================================================================


## Врагу запрещены XP-пассивки, queen_phoenix и king_last_stand (7.1).
func test_encounter_rejects_forbidden_ability() -> void:
	var db = _real_db()
	var court := _find_encounter(db, "act1_court_shadows")
	assert_false(court.is_empty(), "встреча act1_court_shadows существует")
	# queen_harvest (XP-пассивка) феррю d8 — запрещена врагу.
	_first_phase(court)["enemy_upgrades"] = [{"target": "d8", "ability": "queen_harvest"}]
	var errors: Array = db.validate_all()["errors"]
	assert_true(_has_error_with(errors, "queen_harvest"), "XP-пассивка врагу ловится: %s" % str(errors))
	assert_true(_has_error_with(errors, "enemy_allowed"), "сообщение про enemy_allowed")
	# queen_phoenix (триггер) — запрещена.
	var db2 = _real_db()
	_first_phase(_find_encounter(db2, "act1_court_shadows"))["enemy_upgrades"] = [{"target": "d8", "ability": "queen_phoenix"}]
	var errors2: Array = db2.validate_all()["errors"]
	assert_true(_has_error_with(errors2, "queen_phoenix"), "queen_phoenix врагу ловится: %s" % str(errors2))
	# king_last_stand (триггер) — запрещена (цель e8 — король).
	var db3 = _real_db()
	_first_phase(_find_encounter(db3, "act1_iron_king"))["enemy_upgrades"] = [{"target": "e8", "ability": "king_last_stand"}]
	var errors3: Array = db3.validate_all()["errors"]
	assert_true(_has_error_with(errors3, "king_last_stand"), "king_last_stand врагу ловится: %s" % str(errors3))


## Цель не найдена в FEN фазы (пустая клетка / неверный формат).
func test_encounter_rejects_missing_target() -> void:
	var db = _real_db()
	# a3 пуста в стартовой позиции.
	_first_phase(_find_encounter(db, "act1_pikemen"))["enemy_upgrades"] = [{"target": "a3", "ability": "pawn_bayonet"}]
	var errors: Array = db.validate_all()["errors"]
	assert_true(_has_error_with(errors, "не найдена в FEN"), "пустая клетка-цель ловится: %s" % str(errors))
	# Неверный формат клетки.
	var db2 = _real_db()
	_first_phase(_find_encounter(db2, "act1_pikemen"))["enemy_upgrades"] = [{"target": "z9", "ability": "pawn_bayonet"}]
	var errors2: Array = db2.validate_all()["errors"]
	assert_true(_has_error_with(errors2, "не найдена в FEN"), "клетка z9 ловится: %s" % str(errors2))


## Герой способности не соответствует типу цели.
func test_encounter_rejects_wrong_hero_for_target() -> void:
	var db = _real_db()
	# all_pawns (тип pawn), но rook_ram — герой rook.
	_first_phase(_find_encounter(db, "act1_pikemen"))["enemy_upgrades"] = [{"target": "all_pawns", "ability": "rook_ram"}]
	var errors: Array = db.validate_all()["errors"]
	assert_true(_has_error_with(errors, "не соответствует цели"), "несоответствие героя цели ловится: %s" % str(errors))


## Дубль способности у одной цели.
func test_encounter_rejects_duplicate_ability_for_target() -> void:
	var db = _real_db()
	_first_phase(_find_encounter(db, "act1_pikemen"))["enemy_upgrades"] = [
		{"target": "all_pawns", "ability": "pawn_bayonet"},
		{"target": "all_pawns", "ability": "pawn_bayonet"},
	]
	var errors: Array = db.validate_all()["errors"]
	assert_true(_has_error_with(errors, "дубль способности"), "дубль у цели ловится: %s" % str(errors))


## Битый FEN (не 8 горизонталей / неверная сторона хода).
func test_encounter_rejects_broken_fen() -> void:
	var db = _real_db()
	_first_phase(_find_encounter(db, "act1_pikemen"))["fen"] = "rnbqkbnr/pppppppp/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
	var errors: Array = db.validate_all()["errors"]
	assert_true(_has_error_with(errors, "некорректный FEN"), "FEN из 7 горизонталей ловится: %s" % str(errors))
	var db2 = _real_db()
	_first_phase(_find_encounter(db2, "act1_pikemen"))["fen"] = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR x KQkq - 0 1"
	var errors2: Array = db2.validate_all()["errors"]
	assert_true(_has_error_with(errors2, "некорректный FEN"), "FEN со стороной 'x' ловится: %s" % str(errors2))


## Отсутствующий ENC_-ключ локализации.
func test_encounter_rejects_missing_localization_key() -> void:
	var db = _real_db()
	db.localization.erase("ENC_MILITIA_NAME")
	var errors: Array = db.validate_all()["errors"]
	assert_true(_has_error_with(errors, "ENC_MILITIA_NAME"), "отсутствующий ENC_-ключ ловится: %s" % str(errors))


## У босса должно быть ровно 2 фазы.
func test_encounter_rejects_boss_phase_count() -> void:
	var db = _real_db()
	var boss := _find_encounter(db, "act1_iron_king")
	boss["phases"] = [boss["phases"][0]]  # оставляем одну фазу
	var errors: Array = db.validate_all()["errors"]
	assert_true(_has_error_with(errors, "ровно 2 фазы"), "1 фаза у босса ловится: %s" % str(errors))


## Неверный xp_bonus (elite != 2, regular/boss != 0).
func test_encounter_rejects_wrong_xp_bonus() -> void:
	var db = _real_db()
	_find_encounter(db, "act1_iron_towers")["xp_bonus"] = 0  # elite должен иметь 2
	var errors: Array = db.validate_all()["errors"]
	assert_true(_has_error_with(errors, "xp_bonus"), "xp_bonus elite=0 ловится: %s" % str(errors))
	var db2 = _real_db()
	_find_encounter(db2, "act1_pikemen")["xp_bonus"] = 2  # regular должен иметь 0
	var errors2: Array = db2.validate_all()["errors"]
	assert_true(_has_error_with(errors2, "xp_bonus"), "xp_bonus regular=2 ловится: %s" % str(errors2))


## Состав встреч: ровно 11, все канонические присутствуют.
func test_encounter_rejects_missing_encounter() -> void:
	var db = _real_db()
	var idx := -1
	for i in db.encounters.size():
		if str((db.encounters[i] as Dictionary).get("id", "")) == "act1_militia":
			idx = i
			break
	assert_true(idx >= 0, "act1_militia найдена")
	if idx >= 0:
		db.encounters.remove_at(idx)
	var errors: Array = db.validate_all()["errors"]
	assert_true(_has_error_with(errors, "ожидается 11 встреч"), "нехватка встречи ловится (счёт): %s" % str(errors))
	assert_true(_has_error_with(errors, "отсутствует встреча 'act1_militia'"), "нехватка встречи ловится (id)")


## Битый JSON-файл встречи — ошибка загрузки (фатальная).
func test_encounter_broken_json_file() -> void:
	var dir_path := "user://test_content_enc"
	DirAccess.make_dir_recursive_absolute(dir_path)
	var broken := FileAccess.open(dir_path + "/broken.json", FileAccess.WRITE)
	assert_not_null(broken, "временный файл создаётся")
	broken.store_string("{ not valid json ")
	broken.close()
	var db = _new_db()
	var loaded: bool = db.load_all("res://data/heroes.json", "res://data/abilities.json", "res://data/achievements.json", "res://localization/ru.csv", dir_path)
	assert_false(loaded, "битый JSON встречи — ошибка загрузки")
	assert_true(_has_error_with(db.load_errors, "ошибка JSON"), "сообщение про JSON: %s" % str(db.load_errors))
	DirAccess.remove_absolute(dir_path + "/broken.json")
	DirAccess.remove_absolute(dir_path)