# tests/test_ui_smoke.gd
# Дымовые тесты M6A: все .tscn загружаются и инстанцируются; все UI-скрипты
# (ui/, presentation/, autoload/, scenes/) компилируются; все закавыченные
# литералы "UI_*" из UI-скриптов есть в ru.csv; Settings — дефолты +
# немедленная запись/round-trip (через set_path_for_tests); AssetCatalog —
# плейсхолдер для отсутствующего файла; Theme/AbilityText/XpBar. Группа: ui_smoke
# (фильтр --filter=ui_smoke или --filter=test_ui).
# Файлы: user://test_ui_settings.cfg (уборка в _teardown).
extends "res://tests/assertions.gd"

const SETTINGS_TEST_PATH := "user://test_ui_settings.cfg"
const UI_SCRIPT_DIRS := ["res://scenes", "res://ui", "res://presentation", "res://autoload"]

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
	for dir_path in ["res://scenes", "res://ui"]:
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