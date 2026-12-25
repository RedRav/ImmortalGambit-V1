# tests/test_ui_smoke.gd
# Дымовые тесты M6A + чистые функции presentation-слоя M6B: все .tscn
# загружаются и инстанцируются; все UI-скрипты (ui/, presentation/,
# autoload/, scenes/, tools/) компилируются; все закавыченные литералы
# "UI_*" из UI-скриптов есть в ru.csv; Settings — дефолты + немедленная
# запись/round-trip (через set_path_for_tests); AssetCatalog — плейсхолдер
# для отсутствующего файла + контракт piece_texture (M6B); Theme/AbilityText/
# XpBar; координаты доски/hit-test, группировка превращения (11.4), формулы
# наклона (12.4), ASCII-карты фигур и приоритет маркеров (11.3/11.6).
# Группа: ui_smoke (фильтр --filter=ui_smoke или --filter=test_ui).
# Файлы: user://test_ui_settings.cfg (уборка в _teardown).
extends "res://tests/assertions.gd"

const SETTINGS_TEST_PATH := "user://test_ui_settings.cfg"
const UI_SCRIPT_DIRS := ["res://scenes", "res://ui", "res://presentation", "res://autoload", "res://tools"]

## Node-экземпляры, созданные тестами (освобождаются в _teardown).
var _created: Array = []


func _teardown() -> void:
	Settings.set_path_for_tests(Settings.SETTINGS_PATH)
	Settings.reload_from_disk()
	var dir := DirAccess.open("user://")
	if dir != null:
		dir.remove(SETTINGS_TEST_PATH.get_file())
	for item in _created:
		if is_instance_valid(item):
			item.free()
	_created.clear()


# ============================================================================
# Сцены и скрипты
# ============================================================================

func test_all_scenes_load() -> void:
	for dir_path in ["res://scenes", "res://ui", "res://tools"]:
		for path in _list_files(dir_path, ".tscn"):
			var scene: PackedScene = ResourceLoader.load(path, "PackedScene")
			assert_not_null(scene, "сцена загружается: %s" % path)
			if scene != null:
				var instance: Node = scene.instantiate()
				assert_not_null(instance, "сцена инстанцируется: %s" % path)
				if instance != null:
					_created.append(instance)


func test_all_scripts_compile() -> void:
	for dir_path in UI_SCRIPT_DIRS:
		for path in _list_files(dir_path, ".gd"):
			var script := load(path)
			assert_true(script is GDScript, "скрипт компилируется: %s" % path)


# ============================================================================
# Локализация: статические UI-*ключи из скриптов -> ru.csv
# ============================================================================

func test_ui_keys_present_in_ru() -> void:
	var keys := _ru_csv_keys()
	assert_true(not keys.is_empty(), "в ru.csv есть ключи")
	var regex := RegEx.create_from_string("\"(UI_[A-Za-z0-9_]+)\"")
	var referenced: Array[String] = []
	for dir_path in UI_SCRIPT_DIRS:
		for path in _list_files(dir_path, ".gd"):
			var file := FileAccess.open(path, FileAccess.READ)
			if file == null:
				continue
			var text := file.get_as_text()
			file.close()
			for found in regex.search_all(text):
				var key := found.get_string(1)
				if not referenced.has(key):
					referenced.append(key)
	assert_true(not referenced.is_empty(), "UI-скрипты запрашивают UI-* ключи")
	for key in referenced:
		assert_true(keys.has(key), "в ru.csv есть ключ '%s' (используется в UI-скрипте)" % key)


# ============================================================================
# Settings: дефолты, немедленная запись, clamp, round-trip
# ============================================================================

func test_settings_defaults_and_roundtrip() -> void:
	Settings.set_path_for_tests(SETTINGS_TEST_PATH)
	Settings.reload_from_disk()  # файла нет -> значения по умолчанию
	assert_eq(int(Settings.get_setting(Settings.KEY_MASTER_VOLUME)), 80, "master по умолчанию 80")
	assert_eq(int(Settings.get_setting(Settings.KEY_MUSIC_VOLUME)), 60, "music по умолчанию 60")
	assert_eq(int(Settings.get_setting(Settings.KEY_SFX_VOLUME)), 80, "sfx по умолчанию 80")
	assert_eq(int(Settings.get_setting(Settings.KEY_UI_VOLUME)), 70, "ui по умолчанию 70")
	assert_true(bool(Settings.get_setting(Settings.KEY_SHOW_COORDINATES)), "координаты включены по умолчанию")
	# немедленная запись (14.3) + сигнал.
	var emitted := [0]
	var handler := func(_key: String, _value: Variant): emitted[0] += 1
	Settings.settings_changed.connect(handler)
	Settings.set_setting(Settings.KEY_MASTER_VOLUME, 55)
	assert_true(FileAccess.file_exists(SETTINGS_TEST_PATH), "файл написан сразу")
	assert_eq(int(Settings.get_setting(Settings.KEY_MASTER_VOLUME)), 55, "значение установлено")
	assert_eq(emitted[0], 1, "settings_changed излучён")
	# Clamp и нормализация.
	Settings.set_setting(Settings.KEY_MASTER_VOLUME, 150)
	assert_eq(int(Settings.get_setting(Settings.KEY_MASTER_VOLUME)), 100, "громкость ограничена 100")
	Settings.set_setting(Settings.KEY_LANGUAGE, "en")
	assert_eq(str(Settings.get_setting(Settings.KEY_LANGUAGE)), "ru", "язык только ru")
	# Round-trip: перечитывание с диска.
	Settings.reload_from_disk()
	assert_eq(int(Settings.get_setting(Settings.KEY_MASTER_VOLUME)), 100, "значение переживает перечитывание")
	Settings.settings_changed.disconnect(handler)


# ============================================================================
# AssetCatalog: плейсхолдер без падения
# ============================================================================

func test_asset_catalog_placeholder() -> void:
	var texture := AssetCatalog.texture_for("res://assets/ui/abilities/__missing__.png", Color.RED)
	assert_not_null(texture, "плейсхолдер для отсутствующего файла")
	if texture != null:
		assert_eq(texture.get_size(), Vector2(AssetCatalog.PLACEHOLDER_SIZE, AssetCatalog.PLACEHOLDER_SIZE), "плейсхолдер 32x32")
	var same := AssetCatalog.texture_for("res://assets/ui/abilities/__missing__.png", Color.RED)
	assert_true(same == texture, "плейсхолдер кэшируется")


# ============================================================================
# Тема, описания, XP-полоса
# ============================================================================

func test_theme_built() -> void:
	var theme := UiTheme.build_theme()
	assert_not_null(theme, "тема собрана")
	if theme != null:
		assert_true(theme.default_font_size >= 16, "основной текст >= 16 px")
		assert_not_null(theme.default_font, "шрифт по умолчанию установлен")
	assert_not_null(UiTheme.title_font(), "шрифт заголовков")
	assert_not_null(UiTheme.body_font(), "шрифт основного текста")


func test_ability_text_format() -> void:
	# В --script режиме _ready автозагрузок выполняется ПОСЛЕ _initialize
	# раннера — регистрируем локализацию явно (в игре это делает Settings._ready).
	Settings.ensure_localization()
	var text := AbilityText.format_description("ABL_KING_ROYAL_DECREE_DESC", {"king_bonus": 2, "other_bonus": 1})
	assert_false(text.contains("{"), "плейсхолдеров не осталось")
	assert_true(text.contains("+2 XP"), "king_bonus подставлен")
	assert_true(text.contains("+1 XP"), "other_bonus подставлен")
	# Неизвестный параметр -> плейсхолдер остаётся + push_warning (без падения).
	var partial := AbilityText.format_description("ABL_KING_ROYAL_DECREE_DESC", {})
	assert_true(partial.contains("{king_bonus}"), "неизвестный параметр виден как плейсхолдер")


func test_xp_bar_setup() -> void:
	var bar := XpBar.new()
	_created.append(bar)
	bar.setup(3, 6)
	assert_eq(bar.value, 3.0, "значение XP")
	assert_eq(int(bar.max_value), 6, "порог XP")
	assert_eq(bar.label_text(), "3/6", "текст полосы")
	bar.setup(10, 6)
	assert_eq(bar.value, 6.0, "значение ограничено порогом")


# ============================================================================
# M6B: чистые функции presentation-слоя
# ============================================================================

func test_board_view_square_coordinates() -> void:
	# 11.3: a1 = индекс 0 слева-снизу; экран y вниз, (0, 0) = a8.
	assert_eq(BoardView.square_to_pos(0), Vector2(0, 560), "a1 — низ-лево (0, 560)")
	assert_eq(BoardView.square_to_pos(63), Vector2(560, 0), "h8 — верх-право (560, 0)")
	assert_eq(BoardView.square_to_pos(-1), Vector2(-BoardView.CELL, -BoardView.CELL), "вне доски -> (-CELL, -CELL)")
	assert_eq(BoardView.square_to_pos(64), Vector2(-BoardView.CELL, -BoardView.CELL), "вне доски -> (-CELL, -CELL)")
	assert_eq(BoardView.square_to_rect(0), Rect2(0, 560, 80, 80), "прямоугольник клетки a1")
	# Round-trip: центр каждой клетки -> тот же индекс (все 64).
	for square in 64:
		var center: Vector2 = BoardView.square_to_pos(square) + Vector2(BoardView.CELL * 0.5, BoardView.CELL * 0.5)
		assert_eq(BoardView.pos_to_square(center), square, "round-trip центра -> индекс %d" % square)
	# Пиксельный hit-test: вне доски -> -1; угловые клетки.
	assert_eq(BoardView.pos_to_square(Vector2(-1, 0)), -1, "x < 0 -> -1")
	assert_eq(BoardView.pos_to_square(Vector2(0, -1)), -1, "y < 0 -> -1")
	assert_eq(BoardView.pos_to_square(Vector2(BoardView.BOARD_PX, 0)), -1, "x >= 640 -> -1")
	assert_eq(BoardView.pos_to_square(Vector2(0, BoardView.BOARD_PX)), -1, "y >= 640 -> -1")
	assert_eq(BoardView.pos_to_square(Vector2(636, 4)), 63, "hit-test h8")
	assert_eq(BoardView.pos_to_square(Vector2(4, 636)), 0, "hit-test a1")


func test_board_view_marker_priority() -> void:
	# 11.3/11.6: форма маркера != цвет; приоритет swap > special > capture > normal.
	assert_true(BoardView.marker_rank(&"swap") > BoardView.marker_rank(&"special"), "swap > special")
	assert_true(BoardView.marker_rank(&"special") > BoardView.marker_rank(&"capture"), "special > capture")
	assert_true(BoardView.marker_rank(&"capture") > BoardView.marker_rank(&"normal"), "capture > normal")
	var swap_move := Move.new()
	swap_move.flags = {"swap": true}
	assert_eq(BoardView.marker_kind(swap_move), &"swap", "флаг swap -> маркер swap")
	var special_move := Move.new()
	special_move.ability_id = &"king_royal_decree"
	assert_eq(BoardView.marker_kind(special_move), &"special", "способность -> маркер special")
	var capture_move := Move.new()
	capture_move.flags = {"capture": true}
	assert_eq(BoardView.marker_kind(capture_move), &"capture", "флаг capture -> маркер capture")
	assert_eq(BoardView.marker_kind(Move.new()), &"normal", "без флагов -> обычный маркер")


func test_board_input_promotion_grouping() -> void:
	# Превращение (11.4): группировка ходов на клетку + фиксированный порядок Q/R/B/N.
	# e7 = 38, e8 = 46 (0 = a1;promotion — вперемешку, порядок задаёт promotion_options).
	var moves: Array = []
	for promotion in [&"knight", &"queen", &"rook", &"bishop"]:
		var move := Move.new()
		move.from = 38
		move.to = 46
		move.promotion = promotion
		moves.append(move)
	var other := Move.new()
	other.to = 0
	moves.append(other)
	var on_target := BoardInputController.moves_to_square(moves, 46)
	assert_eq(on_target.size(), 4, "4 хода на e8")
	assert_true(BoardInputController.needs_promotion_choice(on_target), ">= 2 ходов с promotion — нужен выбор")
	assert_eq(BoardInputController.promotion_options(on_target), [&"queen", &"rook", &"bishop", &"knight"], "порядок Q/R/B/N")
	# Один ход без promotion и одиночный ход — выбор не нужен.
	var mixed: Array = on_target.duplicate()
	(mixed[0] as Move).promotion = &""
	assert_false(BoardInputController.needs_promotion_choice(mixed), "ход без promotion — выбор не нужен")
	assert_eq(BoardInputController.promotion_options(mixed), [&"queen", &"rook", &"bishop"], "пропавший вариант исключён")
	assert_false(BoardInputController.needs_promotion_choice([on_target[0]]), "одиночный ход — выбор не нужен")


func test_drag_lean_formulas() -> void:
	# 12.4: экспоненциальное сглаживание + clamp смещения/наклона; reduce_motion -> 0.
	var smoothed := DragLean.smooth_velocity(Vector2.ZERO, Vector2(1000, 0), DragLean.SMOOTH_TAU)
	assert_true(abs(smoothed.x - 1000.0 * (1.0 - exp(-1.0))) < 0.001, "сглаживание по формуле 12.4")
	var offset := DragLean.offset_for(Vector2(100, 0))
	assert_true(abs(offset.x - 3.5) < 0.000001 and offset.y == 0.0, "offset = v * 0.035")
	assert_eq(DragLean.offset_for(Vector2(100000, -100000)), Vector2(8, -8), "offset ограничен ±8")
	var rotation := DragLean.rotation_for(Vector2(100, 0))
	assert_true(abs(rotation - 0.035) < 0.000001, "rotation = v.x * 0.00035")
	assert_eq(DragLean.rotation_for(Vector2(1000000, 0)), 0.10, "rotation ограничен 0.10")
	assert_eq(DragLean.rotation_for(Vector2(-1000000, 0)), -0.10, "rotation ограничен -0.10")
	var normal := DragLean.frame_values(Vector2(100, 50), false)
	assert_eq(normal["offset"], DragLean.offset_for(Vector2(100, 50)), "frame_values — обычный режим")
	assert_eq(normal["rotation"], DragLean.rotation_for(Vector2(100, 50)), "frame_values — обычный режим")
	var reduced := DragLean.frame_values(Vector2(100, 50), true)
	assert_eq(reduced["offset"], Vector2.ZERO, "reduce_motion — offset 0 (11.6)")
	assert_eq(reduced["rotation"], 0.0, "reduce_motion — rotation 0 (11.6)")


func test_piece_art_maps() -> void:
	# ASCII-карты 20×20: размеры, алфавит .MSA, зеркальная симметрия половин.
	for type in [&"king", &"queen", &"rook", &"bishop", &"pawn"]:
		var map := PieceArt.pixel_map(type)
		assert_eq(map.size(), 20, "%s: 20 строк" % type)
		for row in map:
			var text: String = row
			assert_eq(text.length(), 20, "%s: 20 символов в строке" % type)
			for ch in text:
				assert_true(".MSA".contains(ch), "%s: алфавит .MSA" % type)
			var half: String = text.substr(0, 10)
			var mirrored := ""
			for i in range(9, -1, -1):
				mirrored += half[i]
			assert_eq(text.substr(10, 10), mirrored, "%s: зеркальная симметрия" % type)
	var knight_map := PieceArt.pixel_map(&"knight")
	assert_eq(knight_map.size(), 20, "knight: 20 строк")
	for row in knight_map:
		assert_eq((row as String).length(), 20, "knight: 20 символов в строке")
	# Неизвестный тип — пустая карта (push_warning, без падения).
	for row in PieceArt.pixel_map(&"dragon"):
		assert_eq(row, ".".repeat(20), "неизвестный тип: пустая карта")


func test_piece_art_image_and_catalog() -> void:
	# Изображение 40×40 (блоки 2×2) + контракт AssetCatalog (12.2; M7 — замена файла).
	for white in [true, false]:
		var image := PieceArt.build_image(&"king", white)
		assert_eq(image.get_size(), Vector2i(40, 40), "изображение 40×40")
		var painted := 0
		for y in 40:
			for x in 40:
				if image.get_pixel(x, y).a > 0.0:
					painted += 1
		assert_true(painted > 100, "у короля есть тело (закрашено пикселей: %d)" % painted)
	assert_eq(AssetCatalog.piece_path(&"knight", true), "res://assets/pieces/w_knight.png", "путь белого коня")
	assert_eq(AssetCatalog.piece_path(&"pawn", false), "res://assets/pieces/b_pawn.png", "путь чёрной пешки")
	for type in [&"king", &"queen", &"rook", &"bishop", &"knight", &"pawn"]:
		var texture := AssetCatalog.piece_texture(type, true)
		assert_not_null(texture, "piece_texture не null: %s" % type)
		if texture != null:
			assert_eq(texture.get_size(), Vector2(40, 40), "piece_texture 40×40: %s" % type)


func test_board_input_promotion_overlay_open() -> void:
	# Регрессия M6B: _open_promotion клал moves.duplicate() (Array) в
	# типизированное поле Array[Move] — runtime-ошибка «Array -> Array[Move]»
	# на первом же превращении (клик-клик И drag). Теперь assign() сохраняет тип.
	Settings.ensure_localization()
	var moves: Array = []
	for promotion in [&"queen", &"rook", &"bishop", &"knight"]:
		var move := Move.new()
		move.from = 38
		move.to = 46
		move.promotion = promotion
		moves.append(move)
	var controller := BoardInputController.new()
	_created.append(controller)
	controller._open_promotion(moves)
	assert_eq(controller._promotion_moves.size(), 4, "4 хода превращения в оверлее")
	assert_true(controller._promotion_overlay.visible, "оверлей показан")
	controller._on_promotion_pressed(&"knight")
	assert_eq(controller._promotion_moves.size(), 0, "выбор закрывает оверлей и чистит список")
	assert_false(controller._promotion_overlay.visible, "оверлей скрыт после выбора")


# ============================================================================
# M6C: BattleController (чистые функции) + оверлеи (конструкция)
# ============================================================================

## Контекст подвига "encounter_won" (13.8): обычный/босс. Чистая статическая
## функция контроллера — реплика EncounterRunner.finish_stage.
func test_battle_controller_encounter_context() -> void:
	var run := RunState.new_run(11)
	run.encounter_stats.reset_for_encounter(&"act1_militia")
	run.encounter_stats.on_white_loss()
	run.encounter_stats.on_promotion_to_queen()
	run.run_stats.queen_captured_count = 1
	var stage := GameState.from_standard()
	var regular := {"id": "act1_militia", "tier": "regular"}
	var ctx_regular: Dictionary = BattleController.build_encounter_context(run, regular, stage)
	assert_eq(str(ctx_regular.get("encounter_id", "")), "act1_militia", "ctx: encounter_id")
	assert_eq(str(ctx_regular.get("tier", "")), "regular", "ctx: tier")
	assert_eq(int(ctx_regular.get("white_losses", -1)), 1, "ctx: white_losses")
	assert_true(bool(ctx_regular.get("promoted_to_queen", false)), "ctx: promoted_to_queen")
	assert_false(ctx_regular.has("boss"), "ctx: у не-босса НЕТ boss-полей")
	var boss := {"id": "act1_iron_king", "tier": "boss"}
	var ctx_boss: Dictionary = BattleController.build_encounter_context(run, boss, stage)
	assert_true(ctx_boss.has("boss"), "ctx: у босса есть boss-поля")
	var boss_ctx: Dictionary = ctx_boss.get("boss", {})
	var counts: Dictionary = boss_ctx.get("white_piece_counts", {})
	# Стандартная позиция: 16 белых фигур (total).
	assert_eq(int(counts.get("total", 0)), 16, "boss ctx: white_piece_counts полной позиции")
	assert_eq(int(boss_ctx.get("queen_captured_count", -1)), 1, "boss ctx: queen_captured_count")


## DraftOverlay (11.5): карточки в момент показа, счётчик, бейдж «Новое!».
func test_draft_overlay_builds() -> void:
	Settings.ensure_localization()
	# --script режим: _ready автозагрузок ПОСЛЕ раннера — контент вручную.
	assert_true(ContentDB.load_all(), "ContentDB.load_all: %s" % str(ContentDB.load_errors))
	var overlay := DraftOverlay.new()
	_created.append(overlay)
	var payload := {
		"hero": &"king", "level": 2,
		"cards": [&"king_double_step", &"king_swap"],
		"new_ids": [&"king_swap"],
		"index": 1, "total": 2,
	}
	overlay.setup(payload)
	assert_true(overlay.visible, "оверлей показан")
	assert_eq(overlay._cards.size(), 2, "2 карточки")
	assert_eq(overlay.get_card_ids(), [&"king_double_step", &"king_swap"], "ID карточек в порядке пула")
	assert_true(overlay._title_label.text.contains("2"), "заголовок: уровень героя")
	assert_true(overlay._counter_label.visible, "счётчик виден при total>1")
	assert_true(overlay._counter_label.text.contains("1"), "счётчик: «Черновик 1 из 2»")
	# Выбор: карточка -> draft_picked (сигнал).
	var picked: Array = []
	overlay.draft_picked.connect(func(id: StringName): picked.append(id))
	overlay._pick(overlay._cards[1])
	assert_eq(picked, [&"king_swap"], "выбор карточки -> draft_picked")


## UnlockOverlay (11.7): подвиг + способности, кнопка «Продолжить» -> closed.
func test_unlock_overlay_builds() -> void:
	Settings.ensure_localization()
	assert_true(ContentDB.load_all(), "ContentDB.load_all: %s" % str(ContentDB.load_errors))
	var overlay := UnlockOverlay.new()
	_created.append(overlay)
	var closed_count: Array[int] = [0]
	overlay.closed.connect(func(): closed_count[0] += 1)
	overlay.setup({"achievements": ["ach_first_capture"], "abilities": ["pawn_bayonet"]})
	assert_true(overlay.visible, "оверлей показан")
	assert_true(overlay._content_box.get_child_count() > 2, "содержимое: заголовок+подвиг+карточки+кнопка")
	overlay._on_continue_pressed()
	assert_false(overlay.visible, "кнопка закрывает оверлей")
	assert_eq(closed_count[0], 1, "сигнал closed")


## PauseMenu: 4 кнопки + подтверждение выхода (скрыто до запроса).
func test_pause_menu_builds() -> void:
	Settings.ensure_localization()
	var menu := PauseMenu.new()
	_created.append(menu)
	menu.open()
	assert_true(menu.visible, "меню открыт")
	var exit_count: Array[int] = [0]
	menu.exit_requested.connect(func(): exit_count[0] += 1)
	menu._on_exit_pressed()
	assert_true(menu._confirm_overlay.visible, "«Выйти в меню» -> подтверждение")
	menu._on_exit_confirmed()
	assert_false(menu._confirm_overlay.visible, "подтверждение скрыто")
	assert_eq(exit_count[0], 1, "exit_requested после подтверждения")


## BattleResult: XP-строки + «Продолжить».
func test_battle_result_builds() -> void:
	Settings.ensure_localization()
	assert_true(ContentDB.load_all(), "ContentDB.load_all: %s" % str(ContentDB.load_errors))
	var overlay := BattleResult.new()
	_created.append(overlay)
	var run := RunState.new()
	run.run_stats.total_captures = 5
	var payload := {
		"outcome": "won",
		"xp_events": [{"type": GameEvents.XP_GAINED, "hero": "king", "amount": 4, "level": 2}],
		"unlocks": [{"achievements": ["ach_flawless"], "abilities": ["rook_bastion"]}],
	}
	overlay.setup(payload, run)
	assert_true(overlay.visible, "итоги показаны")
	var texts: Array[String] = []
	for child in overlay._content_box.get_children():
		if child is Label:
			texts.append((child as Label).text)
		elif child is VBoxContainer:
			for sub in (child as VBoxContainer).get_children():
				if sub is Label:
					texts.append((sub as Label).text)
	var joined := " | ".join(texts)
	assert_true(joined.contains("XP"), "XP-строка героев")
	assert_true(joined.contains("Без потерь"), "новый подвиг (ach_flawless)")
	assert_true(joined.contains("5"), "взято за забег: 5")


# ============================================================================
# Вспомогательные
# ============================================================================

## Рекурсивный список файлов каталога по расширению (ПОЛНЫЕ пути).
func _list_files(dir_path: String, extension: String) -> PackedStringArray:
	var result := PackedStringArray()
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return result
	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		var full_path := dir_path + "/" + file_name
		if dir.current_is_dir():
			result.append_array(_list_files(full_path, extension))
		elif file_name.ends_with(extension):
			result.append(full_path)
		file_name = dir.get_next()
	dir.list_dir_end()
	return result


## Ключи localization/ru.csv (парсинг напрямую, без TranslationServer).
func _ru_csv_keys() -> Array[String]:
	var result: Array[String] = []
	var file := FileAccess.open("res://localization/ru.csv", FileAccess.READ)
	if file == null:
		return result
	var lines := file.get_as_text().split("\n")
	file.close()
	for index in range(1, lines.size()):
		var line: String = lines[index]
		if line.ends_with("\r"):
			line = line.substr(0, line.length() - 1)
		if line.strip_edges().is_empty():
			continue
		var comma := line.find(",")
		if comma > 0:
			result.append(line.substr(0, comma))
	return result