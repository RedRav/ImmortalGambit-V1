# tests/test_meta.gd
# Тесты мета-прогресса (SPECIFICATION.md, 5.5, 6.8, 13.8, 15.4; задача M3A):
# Profile (18/0, порядок пула, round-trip), AchievementEngine (по парному
# позитивному/негативному на каждый из 11 подвигов + границы + идемпотентность
# + чистота), ProfileService (сразу запись на диск, FIFO-уведомления,
# повреждённый файл, reset, ошибка записи, новый забег, бейдж «Новое» —
# открытые, но не просмотренные способности), RunStats/EncounterStats
# (инкременты, round-trip, clone, reset).
# Группа: meta (фильтр --filter=test_meta).
# Все файлы — user://test_meta_*; реальный profile.json/run.json НЕ затрагиваются.
extends "res://tests/assertions.gd"


var _content: Dictionary = {}
## Node-экземпляры, созданные тестами (освобождаются в _teardown: Node не
## RefCounted — без free() утечка ObjectDB при выходе).
var _created: Array = []


# ============================================================================
# Хелперы
# ============================================================================

## Реальный контент (загружается один раз на файл теста).
func _real_content() -> Dictionary:
	if _content.is_empty():
		var db: Variant = load("res://autoload/ContentDB.gd").new()
		_created.append(db)
		assert_true(db.load_all(), "load_all() реальных данных: %s" % str(db.load_errors))
		_content = db.get_content()
	return _content


## Новый ProfileService с тестовым путём/контентом (bootstrap явный —
## _ready вне дерева не вызывается).
func _new_service(profile_path: String) -> Variant:
	var service: Variant = load("res://autoload/ProfileService.gd").new()
	_created.append(service)
	service.set_profile_path_for_tests(profile_path)
	service.set_content_for_tests(_real_content())
	service.bootstrap()
	return service


## Хук раннера (после всех тестов файла): освободить Node-экземпляры и
## временные файлы.
func _teardown() -> void:
	for instance in _created:
		if is_instance_valid(instance):
			instance.free()
	_created.clear()
	_sweep_test_files()


## Удалить все временные файлы user://test_meta_* (включая .tmp и corrupt).
func _sweep_test_files() -> void:
	var dir := DirAccess.open("user://")
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not dir.current_is_dir() and entry.begins_with("test_meta_"):
			dir.remove(entry)
		entry = dir.get_next()
	dir.list_dir_end()


func _cleanup_file(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


func _capture_context() -> Dictionary:
	return {"capturing_hero": &"pawn", "captured_type": &"pawn", "target_square": 27}


func _win_context(encounter_id: String, tier: String, white_losses: int, promoted_to_queen: bool) -> Dictionary:
	return {
		"encounter_id": encounter_id,
		"tier": tier,
		"white_losses": white_losses,
		"promoted_to_queen": promoted_to_queen,
	}


## white_piece_counts для боссовых условий (total = сумма; 13.8).
func _piece_counts(king: int, queen: int, rook: int, bishop: int, knight: int, pawn: int) -> Dictionary:
	return {
		"king": king,
		"queen": queen,
		"rook": rook,
		"bishop": bishop,
		"knight": knight,
		"pawn": pawn,
		"total": king + queen + rook + bishop + knight + pawn,
	}


## encounter_won-победа над боссом с вложенным boss-полем (путь 13.8).
func _boss_win_context(encounter_id: String, counts: Dictionary, queen_captured_count: int) -> Dictionary:
	return {
		"encounter_id": encounter_id,
		"tier": "boss",
		"white_losses": 0,
		"promoted_to_queen": false,
		"boss": {
			"white_piece_counts": counts,
			"queen_captured_count": queen_captured_count,
		},
	}


## Боссовое событие boss_defeated (контекст верхним уровнем).
func _boss_event_context(counts: Dictionary, queen_captured_count: int) -> Dictionary:
	return {
		"encounter_id": "act1_iron_king",
		"tier": "boss",
		"white_piece_counts": counts,
		"queen_captured_count": queen_captured_count,
	}


func _has_id(ids: Array, id: StringName) -> bool:
	for item in ids:
		if StringName(str(item)) == id:
			return true
	return false


# ============================================================================
# Profile
# ============================================================================

## Новый профиль: 18 открытых (по 3 на героя), 0 подвигов.
func test_new_profile_18_unlocked_0_achievements() -> void:
	var profile := Profile.create_default()
	assert_eq(profile.completed_achievements.size(), 0, "новый профиль: 0 подвигов")
	var content := _real_content()
	assert_eq(profile.get_unlocked_abilities(content).size(), 18, "новый профиль: 18 открытых способностей")
	for hero_id in [&"king", &"queen", &"rook", &"bishop", &"knight", &"pawn"]:
		assert_eq(profile.get_unlocked_for_hero(hero_id, content).size(), 3, "герой %s: 3 открытых" % hero_id)


## get_unlocked_for_hero — в порядке ability_pool; после подвигов награды
## появляются в пульном порядке.
func test_unlocked_for_hero_pool_order() -> void:
	var profile := Profile.create_default()
	var content := _real_content()
	assert_eq(profile.get_unlocked_for_hero(&"king", content),
		[&"king_double_step", &"king_knight_escort", &"king_royal_decree"], "порядок пуля короля (стартовые)")
	profile.complete_achievement(&"ach_elite_first")  # king_swap
	profile.complete_achievement(&"ach_king_edge")    # king_last_stand
	assert_eq(profile.get_unlocked_for_hero(&"king", content),
		[&"king_double_step", &"king_knight_escort", &"king_royal_decree", &"king_swap", &"king_last_stand"],
		"открытые в порядке пула после подвигов")
	assert_eq(profile.get_unlocked_abilities(content).size(), 20, "18 + 2 награды")


## Round-trip to_dict -> JSON -> from_dict без потерь.
func test_profile_round_trip() -> void:
	var profile := Profile.create_default()
	profile.complete_achievement(&"ach_first_capture")
	profile.complete_achievement(&"ach_elite_shadows")
	profile.mark_ability_new(&"pawn_bayonet")
	profile.stats["runs_started"] = 3
	profile.stats["total_captures"] = 47
	var json := JSON.new()
	assert_eq(json.parse(JSON.stringify(profile.to_dict())), OK, "profile round-trip: JSON парсится")
	var restored := Profile.new()
	restored.from_dict(json.data)
	assert_eq(restored.version, profile.version, "версия")
	assert_eq(restored.completed_achievements, profile.completed_achievements, "подвиги")
	assert_eq(restored.new_abilities, profile.new_abilities, "new_abilities")
	assert_eq(restored.stats["runs_started"], 3, "stats.runs_started")
	assert_eq(restored.stats["total_captures"], 47, "stats.total_captures")
	assert_eq(restored.get_unlocked_abilities(_real_content()).size(), 21, "открытые после round-trip (18+3: pawn_bayonet + queen_mirror_swap + knight_circus)")


## Открытые способности не хранятся отдельным списком (только вычисляются);
## new_abilities — счётчик «новизны» бейджа, а не список открытых.
func test_unlocked_not_stored_separately() -> void:
	var profile := Profile.create_default()
	profile.complete_achievement(&"ach_first_capture")
	var dict := profile.to_dict()
	assert_false(dict.has("unlocked_abilities"), "в to_dict нет списка открытых способностей")
	assert_false(dict.has("unlocked"), "в to_dict нет ключа unlocked")
	assert_eq(dict.keys().size(), 4, "version/completed_achievements/stats/new_abilities")
	assert_eq((dict["new_abilities"] as Array).size(), 0, "new_abilities пуст (заполняет ProfileService, не модель)")


## Неизвестные ключи статистики игнорируются; дубли подвигов отбрасываются.
func test_profile_from_dict_lenient() -> void:
	var profile := Profile.new()
	profile.from_dict({
		"version": 1,
		"completed_achievements": ["ach_first_capture", "ach_first_capture"],
		"stats": {"runs_started": 2, "future_field": 99},
	})
	assert_eq(profile.stats["runs_started"], 2, "известный ключ статистики")
	assert_false(profile.stats.has("future_field"), "неизвестный ключ статистики игнорируется")
	assert_eq(profile.completed_achievements, [&"ach_first_capture"], "дубль подвига отброшен")


# ============================================================================
# AchievementEngine — по парному тесту на каждый из 11 подвигов
# ============================================================================

func test_ach_first_capture() -> void:
	var content := _real_content()
	var fired := AchievementEngine.evaluate(Profile.create_default(), &"white_capture", _capture_context(), content)
	assert_eq(fired, [&"ach_first_capture"], "первое взятие -> ach_first_capture")
	# Повторный вызов после выполнения — пусто (идемпотентность):
	var profile := Profile.create_default()
	profile.complete_achievement(&"ach_first_capture")
	var again := AchievementEngine.evaluate(profile, &"white_capture", _capture_context(), content)
	assert_eq(again.size(), 0, "повторное взятие после выполнения — пусто")
	# Другое событие — не срабатывает:
	var other := AchievementEngine.evaluate(Profile.create_default(), &"encounter_won",
		_win_context("act1_pikemen", "regular", 1, false), content)
	assert_false(_has_id(other, &"ach_first_capture"), "encounter_won не триггерит ach_first_capture")


func test_ach_pawn_queen() -> void:
	var content := _real_content()
	# Позитив: превращение в ферзя + победа:
	var won := AchievementEngine.evaluate(Profile.create_default(), &"encounter_won",
		_win_context("act1_pikemen", "regular", 2, true), content)
	assert_true(_has_id(won, &"ach_pawn_queen"), "превращение в ферзя + победа -> ach_pawn_queen")
	# Негатив: победа без превращения в ферзя:
	var no_promo := AchievementEngine.evaluate(Profile.create_default(), &"encounter_won",
		_win_context("act1_pikemen", "regular", 0, false), content)
	assert_false(_has_id(no_promo, &"ach_pawn_queen"), "победа без превращения в ферзя — нет")
	# Негатив: превращение без победы (проигранная встреча — события encounter_won нет):
	var lost := AchievementEngine.evaluate(Profile.create_default(), &"white_capture", _capture_context(), content)
	assert_false(_has_id(lost, &"ach_pawn_queen"), "превращение без победы — нет")


func test_ach_flawless() -> void:
	var content := _real_content()
	# Позитив: regular и elite с 0 потерь:
	var regular := AchievementEngine.evaluate(Profile.create_default(), &"encounter_won",
		_win_context("act1_pikemen", "regular", 0, false), content)
	assert_true(_has_id(regular, &"ach_flawless"), "regular + 0 потерь -> ach_flawless")
	var elite := AchievementEngine.evaluate(Profile.create_default(), &"encounter_won",
		_win_context("act1_iron_towers", "elite", 0, false), content)
	assert_true(_has_id(elite, &"ach_flawless"), "elite + 0 потерь -> ach_flawless")
	# Негатив: 1 потеря (накопительный счётчик за все стадии встречи):
	var losses := AchievementEngine.evaluate(Profile.create_default(), &"encounter_won",
		_win_context("act1_pikemen", "regular", 1, false), content)
	assert_false(_has_id(losses, &"ach_flawless"), "1 потеря — нет")
	# Негатив: победа над боссом с 0 потерь — нет (только regular/elite):
	var boss := AchievementEngine.evaluate(Profile.create_default(), &"encounter_won",
		_win_context("act1_iron_king", "boss", 0, false), content)
	assert_false(_has_id(boss, &"ach_flawless"), "босс + 0 потерь — нет")


func test_ach_elite_first() -> void:
	var content := _real_content()
	# Позитив: любая элита:
	var elite := AchievementEngine.evaluate(Profile.create_default(), &"encounter_won",
		_win_context("act1_court_shadows", "elite", 0, false), content)
	assert_true(_has_id(elite, &"ach_elite_first"), "любая элита -> ach_elite_first")
	# Негатив: обычная встреча и босс:
	var regular := AchievementEngine.evaluate(Profile.create_default(), &"encounter_won",
		_win_context("act1_pikemen", "regular", 0, false), content)
	assert_false(_has_id(regular, &"ach_elite_first"), "обычная встреча — нет")
	var boss := AchievementEngine.evaluate(Profile.create_default(), &"encounter_won",
		_win_context("act1_iron_king", "boss", 0, false), content)
	assert_false(_has_id(boss, &"ach_elite_first"), "босс — нет")


func test_ach_elite_towers() -> void:
	var content := _real_content()
	# Позитив: act1_iron_towers (elite):
	var towers := AchievementEngine.evaluate(Profile.create_default(), &"encounter_won",
		_win_context("act1_iron_towers", "elite", 0, false), content)
	assert_true(_has_id(towers, &"ach_elite_towers"), "act1_iron_towers -> ach_elite_towers")
	# Негатив: другая элита:
	var shadows := AchievementEngine.evaluate(Profile.create_default(), &"encounter_won",
		_win_context("act1_court_shadows", "elite", 0, false), content)
	assert_false(_has_id(shadows, &"ach_elite_towers"), "act1_court_shadows — нет")
	# Негатив: тот же ID, но tier не elite (фильтр tier):
	var regular := AchievementEngine.evaluate(Profile.create_default(), &"encounter_won",
		_win_context("act1_iron_towers", "regular", 0, false), content)
	assert_false(_has_id(regular, &"ach_elite_towers"), "act1_iron_towers + regular — нет")


func test_ach_elite_shadows() -> void:
	var content := _real_content()
	# Позитив: act1_court_shadows:
	var shadows := AchievementEngine.evaluate(Profile.create_default(), &"encounter_won",
		_win_context("act1_court_shadows", "elite", 0, false), content)
	assert_true(_has_id(shadows, &"ach_elite_shadows"), "act1_court_shadows -> ach_elite_shadows")
	# Негатив: другая элита:
	var towers := AchievementEngine.evaluate(Profile.create_default(), &"encounter_won",
		_win_context("act1_iron_towers", "elite", 0, false), content)
	assert_false(_has_id(towers, &"ach_elite_shadows"), "act1_iron_towers — нет")
	# «Обе способности одной транзакцией» — test_service_elite_shadows_two_abilities.


func test_ach_king_edge() -> void:
	var content := _real_content()
	# Позитив: total == 3 (граница, включая короля):
	var edge := AchievementEngine.evaluate(Profile.create_default(), &"boss_defeated",
		_boss_event_context(_piece_counts(1, 0, 0, 1, 1, 0), 0), content)
	assert_true(_has_id(edge, &"ach_king_edge"), "total=3 -> ach_king_edge")
	# Негатив: total == 4:
	var over := AchievementEngine.evaluate(Profile.create_default(), &"boss_defeated",
		_boss_event_context(_piece_counts(1, 0, 1, 1, 1, 0), 0), content)
	assert_false(_has_id(over, &"ach_king_edge"), "total=4 — нет")
	# Тот же позитив через encounter_won(tier=boss) с вложенным boss-полем:
	var via_win := AchievementEngine.evaluate(Profile.create_default(), &"encounter_won",
		_boss_win_context("act1_iron_king", _piece_counts(1, 0, 0, 1, 1, 0), 0), content)
	assert_true(_has_id(via_win, &"ach_king_edge"), "total=3 через encounter_won(boss) — тоже срабатывает")


func test_ach_queen_fallen() -> void:
	var content := _real_content()
	# Позитив: queen_captured_count >= 1 (счётчик забегa; «Феникс» считается):
	var fallen := AchievementEngine.evaluate(Profile.create_default(), &"boss_defeated",
		_boss_event_context(_piece_counts(1, 1, 0, 0, 0, 5), 1), content)
	assert_true(_has_id(fallen, &"ach_queen_fallen"), "qcc=1 -> ach_queen_fallen")
	# Негатив: 0:
	var intact := AchievementEngine.evaluate(Profile.create_default(), &"boss_defeated",
		_boss_event_context(_piece_counts(1, 1, 0, 0, 0, 5), 0), content)
	assert_false(_has_id(intact, &"ach_queen_fallen"), "qcc=0 — нет")


func test_ach_two_bishops() -> void:
	var content := _real_content()
	# Позитив: bishop >= 2:
	var two := AchievementEngine.evaluate(Profile.create_default(), &"boss_defeated",
		_boss_event_context(_piece_counts(1, 0, 0, 2, 0, 4), 0), content)
	assert_true(_has_id(two, &"ach_two_bishops"), "bishop=2 -> ach_two_bishops")
	# Негатив: bishop == 1:
	var one := AchievementEngine.evaluate(Profile.create_default(), &"boss_defeated",
		_boss_event_context(_piece_counts(1, 0, 0, 1, 0, 5), 0), content)
	assert_false(_has_id(one, &"ach_two_bishops"), "bishop=1 — нет")
	# Превращённая пешка считается слоном (bishop=2 при pawn=3 — превращённые
	# НЕ считаются пешками; на уровне контекста):
	var promoted := AchievementEngine.evaluate(Profile.create_default(), &"boss_defeated",
		_boss_event_context(_piece_counts(1, 0, 0, 2, 0, 3), 0), content)
	assert_true(_has_id(promoted, &"ach_two_bishops"), "bishop=2 (вкл. превращённого) -> ach_two_bishops")


func test_ach_faithful_pawns() -> void:
	var content := _real_content()
	# Позитив: pawn >= 5:
	var five := AchievementEngine.evaluate(Profile.create_default(), &"boss_defeated",
		_boss_event_context(_piece_counts(1, 0, 0, 0, 0, 5), 0), content)
	assert_true(_has_id(five, &"ach_faithful_pawns"), "pawn=5 -> ach_faithful_pawns")
	# Негатив: pawn == 4 (один слон — превращённая пешка; превращённые не пешки):
	var four := AchievementEngine.evaluate(Profile.create_default(), &"boss_defeated",
		_boss_event_context(_piece_counts(1, 0, 0, 1, 0, 4), 0), content)
	assert_false(_has_id(four, &"ach_faithful_pawns"), "pawn=4 (1 слон — превращённая пешка) — нет")


func test_ach_two_knights() -> void:
	var content := _real_content()
	# Позитив: knight >= 2 (превращённые считаются):
	var two := AchievementEngine.evaluate(Profile.create_default(), &"boss_defeated",
		_boss_event_context(_piece_counts(1, 0, 0, 0, 2, 4), 0), content)
	assert_true(_has_id(two, &"ach_two_knights"), "knight=2 -> ach_two_knights")
	# Негатив: knight == 1:
	var one := AchievementEngine.evaluate(Profile.create_default(), &"boss_defeated",
		_boss_event_context(_piece_counts(1, 0, 0, 0, 1, 5), 0), content)
	assert_false(_has_id(one, &"ach_two_knights"), "knight=1 — нет")


## Идемпотентность + чистота evaluate; боссовые условия без white_piece_counts.
func test_engine_idempotent_and_pure() -> void:
	var content := _real_content()
	var profile := Profile.create_default()
	var first := AchievementEngine.evaluate(profile, &"white_capture", _capture_context(), content)
	assert_eq(first, [&"ach_first_capture"], "первый вызов — подвиг выполнен")
	assert_eq(profile.completed_achievements.size(), 0, "evaluate НЕ изменяет профиль (чистая функция)")
	profile.complete_achievement(&"ach_first_capture")
	var second := AchievementEngine.evaluate(profile, &"white_capture", _capture_context(), content)
	assert_eq(second.size(), 0, "повторный вызов — пусто (идемпотентность)")
	# Без white_piece_counts: king_edge не проверяется, queen_fallen (только qcc) — да:
	var no_counts := AchievementEngine.evaluate(Profile.create_default(), &"boss_defeated",
		{"encounter_id": "act1_iron_king", "tier": "boss", "queen_captured_count": 1}, content)
	assert_true(_has_id(no_counts, &"ach_queen_fallen"), "queen_fallen без counts — срабатывает")
	assert_false(_has_id(no_counts, &"ach_king_edge"), "king_edge без counts — не срабатывает")


# ============================================================================
# ProfileService
# ============================================================================

## Профиль по умолчанию: 18/0; bootstrap файл не пишет.
func test_service_bootstrap_creates_default() -> void:
	_sweep_test_files()
	var path := "user://test_meta_default.json"
	var service = _new_service(path)
	assert_eq(service.get_completed_achievements().size(), 0, "профиль по умолчанию: 0 подвигов")
	assert_eq(service.get_unlocked_abilities().size(), 18, "профиль по умолчанию: 18 открытых")
	assert_false(FileAccess.file_exists(path), "bootstrap НЕ пишет файл (запись — при открытии)")
	_cleanup_file(path)


## evaluate_event открывает способность и СРАЗУ пишет файл (до конца забега).
func test_service_evaluate_writes_file_immediately() -> void:
	_sweep_test_files()
	var path := "user://test_meta_instant.json"
	var service = _new_service(path)
	var result: Dictionary = service.evaluate_event(&"white_capture", _capture_context())
	assert_eq(result["new_achievements"], [&"ach_first_capture"], "evaluate_event возвращает подвиг")
	assert_eq(result["new_abilities"], [&"pawn_bayonet"], "evaluate_event возвращает способность")
	assert_true(FileAccess.file_exists(path), "profile.json записан сразу после evaluate_event")
	var json := JSON.new()
	assert_eq(json.parse(FileAccess.get_file_as_string(path)), OK, "файл профиля — валидный JSON")
	assert_true((json.data["completed_achievements"] as Array).has("ach_first_capture"), "подвиг в файле на диске")
	# Уведомления FIFO и drain:
	var notifications = service.drain_unlock_notifications()
	assert_eq(notifications.size(), 1, "одно уведомление")
	assert_eq(notifications[0]["achievements"], [&"ach_first_capture"], "уведомление: подвиг")
	assert_eq(notifications[0]["abilities"], [&"pawn_bayonet"], "уведомление: способность")
	assert_eq(service.drain_unlock_notifications().size(), 0, "drain опустошает очередь")
	# Идемпотентность: повторное событие — пусто:
	var again: Dictionary = service.evaluate_event(&"white_capture", _capture_context())
	assert_eq(again["new_achievements"].size(), 0, "повторное событие — пусто")
	assert_eq(service.get_unlocked_abilities().size(), 19, "pawn_bayonet открыт (18+1)")
	assert_true(service.is_ability_unlocked(&"pawn_bayonet"), "is_ability_unlocked")
	_cleanup_file(path)


## Бейдж «Новое» (11.8, решение «до просмотра»): evaluate_event помечает
## выданные способности новыми; mark_ability_seen снимает бейдж (запись в
## файл + сигнал ability_seen один раз); повторная отметка — no-op.
func test_service_new_ability_badge_lifecycle() -> void:
	_sweep_test_files()
	var path := "user://test_meta_badge.json"
	var service = _new_service(path)
	assert_eq(service.get_new_abilities().size(), 0, "профиль по умолчанию: бейджей «Новое» нет")
	assert_false(service.is_ability_new(&"pawn_bayonet"), "закрытая способность — не новая")
	assert_false(service.is_ability_new(&"king_royal_decree"), "стартовая способность — не новая")
	var emitted: Array = [0]
	service.ability_seen.connect(func(_ability: StringName): emitted[0] += 1)
	service.evaluate_event(&"white_capture", _capture_context())
	assert_true(service.is_ability_new(&"pawn_bayonet"), "после подвигов — бейдж «Новое»")
	assert_eq(service.get_new_abilities(), [&"pawn_bayonet"], "список «Новых»")
	assert_false(service.is_ability_new(&"king_royal_decree"), "стартовая — всё ещё не «Новая»")
	var json := JSON.new()
	assert_eq(json.parse(FileAccess.get_file_as_string(path)), OK, "профиль — валидный JSON")
	assert_true((json.data["new_abilities"] as Array).has("pawn_bayonet"), "«Новое» записано в файл сразу")
	service.mark_ability_seen(&"pawn_bayonet")
	assert_false(service.is_ability_new(&"pawn_bayonet"), "mark_ability_seen — бейдж снят")
	assert_eq(emitted[0], 1, "сигнал ability_seen — один раз")
	service.mark_ability_seen(&"pawn_bayonet")
	assert_eq(emitted[0], 1, "повторная отметка — без сигнала")
	assert_true(service.is_ability_unlocked(&"pawn_bayonet"), "способность осталась открытой")
	assert_eq(json.parse(FileAccess.get_file_as_string(path)), OK, "файл после снятия бейджа")
	assert_false((json.data["new_abilities"] as Array).has("pawn_bayonet"), "снятие бейджа записано в файл")
	_cleanup_file(path)


## Список «Новых» переживает перезагрузку профиля (бейдж живёт до просмотра,
## а не до перезапуска) и очищается reset_profile().
func test_service_new_abilities_persist_and_reset() -> void:
	_sweep_test_files()
	var path := "user://test_meta_badge_persist.json"
	var service = _new_service(path)
	service.evaluate_event(&"white_capture", _capture_context())
	service.evaluate_event(&"encounter_won", _win_context("act1_iron_towers", "elite", 0, false))
	assert_eq(service.get_new_abilities().size(), 4, "«Новых» 4: pawn_bayonet + 3 награды элиты")
	var reloaded = _new_service(path)
	assert_eq(reloaded.get_new_abilities(), service.get_new_abilities(), "список переживает перезагрузку")
	assert_true(reloaded.is_ability_new(&"pawn_bayonet"), "pawn_bayonet «Новая» после перезагрузки")
	reloaded.reset_profile()
	assert_eq(reloaded.get_new_abilities().size(), 0, "reset_profile очищает бейджи")
	_cleanup_file(path)


## Profile: new_abilities — round-trip и терпимое чтение (дубли/пустой ID/
## отсутствующий ключ — старый файл без миграции).
func test_profile_new_abilities_round_trip_lenient() -> void:
	var profile := Profile.create_default()
	profile.mark_ability_new(&"pawn_bayonet")
	profile.mark_ability_new(&"pawn_bayonet")
	assert_eq(profile.new_abilities, [&"pawn_bayonet"], "повторная mark_ability_new игнорируется")
	profile.mark_ability_new(StringName(""))
	assert_eq(profile.new_abilities.size(), 1, "пустой ID игнорируется")
	var json := JSON.new()
	assert_eq(json.parse(JSON.stringify(profile.to_dict())), OK, "JSON парсится")
	var restored := Profile.new()
	restored.from_dict(json.data)
	assert_eq(restored.new_abilities, profile.new_abilities, "round-trip без потерь")
	assert_true(restored.mark_ability_seen(&"pawn_bayonet"), "mark_ability_seen — true (был в списке)")
	assert_false(restored.mark_ability_seen(&"pawn_bayonet"), "mark_ability_seen — false (уже нет)")
	var legacy := Profile.new()
	legacy.from_dict({"version": 1, "completed_achievements": [], "stats": {}})
	assert_eq(legacy.new_abilities.size(), 0, "старый файл без ключа — пустой список")
	var broken := Profile.new()
	broken.from_dict({"version": 1, "new_abilities": ["pawn_bayonet", "pawn_bayonet", ""]})
	assert_eq(broken.new_abilities, [&"pawn_bayonet"], "дубли/пустой ID в данных отброшены")


## Уведомления строго FIFO; несколько подвигов — в порядке каталога.
func test_service_fifo_notifications() -> void:
	_sweep_test_files()
	var path := "user://test_meta_fifo.json"
	var service = _new_service(path)
	service.evaluate_event(&"white_capture", _capture_context())
	service.evaluate_event(&"encounter_won", _win_context("act1_iron_towers", "elite", 0, false))
	var notifications = service.drain_unlock_notifications()
	assert_eq(notifications.size(), 2, "два уведомления")
	assert_eq(notifications[0]["achievements"], [&"ach_first_capture"], "FIFO: первое — взятие")
	assert_eq(notifications[1]["achievements"], [&"ach_flawless", &"ach_elite_first", &"ach_elite_towers"],
		"FIFO: второе — три подвига в порядке каталога")
	assert_eq(notifications[1]["abilities"], [&"king_swap", &"rook_ghost_step", &"rook_bastion"],
		"награды в порядке каталога")
	_cleanup_file(path)


## elite_shadows открывает ДВЕ способности одной транзакцией (одно уведомление).
func test_service_elite_shadows_two_abilities_one_transaction() -> void:
	_sweep_test_files()
	var path := "user://test_meta_shadows.json"
	var service = _new_service(path)
	var result: Dictionary = service.evaluate_event(&"encounter_won",
		_win_context("act1_court_shadows", "elite", 3, false))
	assert_eq(result["new_achievements"], [&"ach_elite_first", &"ach_elite_shadows"],
		"элита: два подвига в порядке каталога")
	assert_eq(result["new_abilities"], [&"king_swap", &"queen_mirror_swap", &"knight_circus"],
		"три способности одной транзакцией")
	var notifications = service.drain_unlock_notifications()
	assert_eq(notifications.size(), 1, "одно уведомление на транзакцию")
	assert_eq((notifications[0]["abilities"] as Array).size(), 3, "три карточки в одном уведомлении")
	_cleanup_file(path)


## Повреждённый файл переименовывается в profile.corrupt.<timestamp>.json.
func test_service_corrupt_file() -> void:
	_sweep_test_files()
	var path := "user://test_meta_corrupt.json"
	var file := FileAccess.open(path, FileAccess.WRITE)
	assert_not_null(file, "временный файл создаётся")
	file.store_string("{ сломанный json !!!")
	file.close()
	var service = _new_service(path)
	assert_eq(service.get_completed_achievements().size(), 0, "после повреждения — профиль по умолчанию")
	assert_eq(service.get_unlocked_abilities().size(), 18, "18 открытых после повреждения")
	assert_false(FileAccess.file_exists(path), "повреждённый файл переименован")
	var dir := DirAccess.open("user://")
	dir.list_dir_begin()
	var found := false
	var entry := dir.get_next()
	while entry != "":
		if entry.begins_with("test_meta_corrupt.corrupt."):
			found = true
		entry = dir.get_next()
	dir.list_dir_end()
	assert_true(found, "profile.corrupt.<timestamp>.json существует")
	_cleanup_file(path)


## reset_profile(): 18/0, запись на диск, run.json НЕ трогается.
func test_service_reset_profile() -> void:
	_sweep_test_files()
	var path := "user://test_meta_reset.json"
	var run_path := "user://test_meta_run.json"
	var service = _new_service(path)
	service.evaluate_event(&"white_capture", _capture_context())
	assert_eq(service.get_completed_achievements().size(), 1, "подвиг до сброса")
	var run_file := FileAccess.open(run_path, FileAccess.WRITE)
	assert_not_null(run_file, "run.json создаётся")
	run_file.store_string("{\"version\": 1, \"seed\": 42}")
	run_file.close()
	service.reset_profile()
	assert_eq(service.get_completed_achievements().size(), 0, "сброс: 0 подвигов")
	assert_eq(service.get_unlocked_abilities().size(), 18, "сброс: 18 открытых")
	var json := JSON.new()
	assert_eq(json.parse(FileAccess.get_file_as_string(path)), OK, "профиль после сброса — валидный JSON")
	assert_eq((json.data["completed_achievements"] as Array).size(), 0, "сброс записан на диск")
	assert_eq(FileAccess.get_file_as_string(run_path), "{\"version\": 1, \"seed\": 42}", "run.json не тронут сбросом")
	assert_eq(service.drain_unlock_notifications().size(), 0, "сброс очищает очередь уведомлений")
	_cleanup_file(path)
	_cleanup_file(run_path)


## Ошибка записи (каталог не существует) не роняет игру: save_failed + память.
func test_service_write_error_does_not_crash() -> void:
	_sweep_test_files()
	var path := "user://test_meta_missing_dir/profile.json"
	var service = _new_service(path)
	var failed := [false]
	service.save_failed.connect(func(message: String) -> void: failed[0] = true)
	var result: Dictionary = service.evaluate_event(&"white_capture", _capture_context())
	assert_eq(result["new_achievements"], [&"ach_first_capture"], "подвиг открыт в памяти")
	assert_true(failed[0], "сигнал save_failed испущен")
	assert_true(service.is_achievement_completed(&"ach_first_capture"), "подвиг остаётся в памяти")
	assert_eq(service.get_unlocked_abilities().size(), 19, "19 открытых в памяти до конца сессии")
	assert_false(FileAccess.file_exists(path), "файл не создан (запись не удалась)")


## Новый забег (перезапись run.json) не сбрасывает профиль.
func test_service_new_run_does_not_reset_profile() -> void:
	_sweep_test_files()
	var path := "user://test_meta_newrun.json"
	var run_path := "user://test_meta_run2.json"
	var service = _new_service(path)
	service.evaluate_event(&"white_capture", _capture_context())
	var run_file := FileAccess.open(run_path, FileAccess.WRITE)
	run_file.store_string("{\"version\": 1, \"seed\": 1}")
	run_file.close()
	run_file = FileAccess.open(run_path, FileAccess.WRITE)
	run_file.store_string("{\"version\": 1, \"seed\": 2}")
	run_file.close()
	assert_true(service.is_achievement_completed(&"ach_first_capture"), "подвиг пережил новый забег")
	assert_eq(service.get_unlocked_abilities().size(), 19, "открытые способности не сбросились")
	var json := JSON.new()
	assert_eq(json.parse(FileAccess.get_file_as_string(path)), OK, "профиль на диске цел")
	assert_true((json.data["completed_achievements"] as Array).has("ach_first_capture"), "подвиг в файле")
	_cleanup_file(path)
	_cleanup_file(run_path)


## «Перезапуск игры»: новый экземпляр с тем же файлом — подвиг загружен,
## повторное событие ничего не меняет.
func test_service_idempotent_reload() -> void:
	_sweep_test_files()
	var path := "user://test_meta_reload.json"
	var service = _new_service(path)
	service.evaluate_event(&"white_capture", _capture_context())
	service.drain_unlock_notifications()
	var reloaded = _new_service(path)
	assert_true(reloaded.is_achievement_completed(&"ach_first_capture"), "подвиг загружен из файла")
	assert_true(reloaded.is_ability_unlocked(&"pawn_bayonet"), "способность вычислена из подвигов")
	var again: Dictionary = reloaded.evaluate_event(&"white_capture", _capture_context())
	assert_eq(again["new_achievements"].size(), 0, "повторное событие после загрузки — пусто")
	assert_eq(reloaded.drain_unlock_notifications().size(), 0, "уведомлений нет")
	_cleanup_file(path)


## Неизвестные ID подвигов в файле — игнор с предупреждением (13.8/14.3).
func test_service_unknown_achievement_ids_ignored() -> void:
	_sweep_test_files()
	var path := "user://test_meta_unknown.json"
	var file := FileAccess.open(path, FileAccess.WRITE)
	assert_not_null(file, "временный файл создаётся")
	file.store_string("{\"version\": 1, \"completed_achievements\": [\"ach_first_capture\", \"ach_nonexistent\"], \"stats\": {}}")
	file.close()
	var service = _new_service(path)
	assert_eq(service.get_completed_achievements(), [&"ach_first_capture"], "неизвестный ID подвига проигнорирован")
	assert_eq(service.get_unlocked_abilities().size(), 19, "18 + pawn_bayonet (известный подвиг)")
	_cleanup_file(path)


# ============================================================================
# RunStats / EncounterStats
# ============================================================================

func test_run_stats_increments_and_round_trip() -> void:
	var stats := RunStats.new()
	stats.on_white_capture(&"pawn", &"pawn")
	stats.on_white_capture(&"queen", &"rook")
	stats.on_white_capture(&"knight", &"queen")
	stats.on_promotion()
	assert_eq(stats.total_captures, 3, "total_captures")
	assert_eq(stats.queen_captured_count, 1, "queen_captured_count (взятый ферзь)")
	assert_eq(int(stats.captures_by_hero[&"pawn"]), 1, "captures_by_hero: pawn")
	assert_eq(int(stats.captures_by_hero[&"queen"]), 1, "captures_by_hero: queen")
	assert_eq(int(stats.captures_by_hero[&"knight"]), 1, "captures_by_hero: knight")
	assert_eq(stats.promotions_total, 1, "promotions_total")
	# round-trip to_dict -> from_dict:
	var restored := RunStats.new()
	restored.from_dict(stats.to_dict())
	assert_eq(restored.total_captures, 3, "round-trip: total_captures")
	assert_eq(restored.queen_captured_count, 1, "round-trip: queen_captured_count")
	assert_eq(int(restored.captures_by_hero[&"knight"]), 1, "round-trip: captures_by_hero")
	# clone не разделяет данные:
	var clone := stats.clone()
	clone.on_white_capture(&"pawn", &"pawn")
	assert_eq(stats.total_captures, 3, "clone не влияет на оригинал")
	assert_eq(clone.total_captures, 4, "clone независим")
	# reset при новом забеге:
	stats.reset()
	assert_eq(stats.total_captures, 0, "reset обнуляет total_captures")
	assert_eq(stats.queen_captured_count, 0, "reset обнуляет queen_captured_count")


func test_encounter_stats_increments_and_reset() -> void:
	var stats := EncounterStats.new()
	stats.reset_for_encounter(&"act1_pikemen")
	assert_eq(stats.encounter_id, &"act1_pikemen", "encounter_id")
	stats.on_white_loss()
	stats.on_white_loss()
	stats.on_promotion_to_queen()
	assert_eq(stats.white_losses, 2, "white_losses")
	assert_true(stats.promoted_to_queen, "promoted_to_queen")
	# round-trip:
	var restored := EncounterStats.new()
	restored.from_dict(stats.to_dict())
	assert_eq(restored.encounter_id, &"act1_pikemen", "round-trip: encounter_id")
	assert_eq(restored.white_losses, 2, "round-trip: white_losses")
	assert_true(restored.promoted_to_queen, "round-trip: promoted_to_queen")
	# сброс при входе в новый узел:
	restored.reset_for_encounter(&"act1_court_shadows")
	assert_eq(restored.white_losses, 0, "reset: white_losses")
	assert_false(restored.promoted_to_queen, "reset: promoted_to_queen")
	assert_eq(restored.encounter_id, &"act1_court_shadows", "reset: новый encounter_id")