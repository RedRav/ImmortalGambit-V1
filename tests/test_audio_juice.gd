# tests/test_audio_juice.gd
# Тесты M7 (SPECIFICATION.md, 12.2/12.5/12.6): наличие обязательных SFX/
# музыки/визуальных ассетов (или корректный fallback), устойчивость
# AudioService.play_sfx (неизвестный id/отсутствующий файл), применение
# громкостей Settings к шинам, лимитер Master, загрузка сцен, чистые формулы
# Juice (reduce_motion x0.5, лимит 64 частиц).
# Группа: audio_juice (фильтр --filter=audio_juice).
# Все файлы — user://test_audio_juice.cfg; реальный settings.cfg НЕ затрагивается.
extends "res://tests/assertions.gd"

## Обязательные SFX (12.5): базы + семьи с вариантами _1.._3.
const REQUIRED_SFX := [
	"ui_click", "ui_hover", "ui_back",
	"pickup", "drop", "capture",
	"capture_heavy", "invalid", "check", "checkmate",
	"special_move", "swap", "promote", "level_up", "card_pick",
	"achievement_unlock", "victory", "defeat", "boss_intro", "boss_phase",
]

## Обязательная музыка (12.5): меню, карта, бой, босс.
const REQUIRED_MUSIC := ["menu", "map", "battle", "boss"]

## 9-slice UI-текстуры (12.2).
const REQUIRED_UI_TEXTURES := [
	"panel", "card", "row",
	"button_normal", "button_hover", "button_pressed", "button_disabled", "button_focus",
	"frame", "seal", "tab", "tab_active", "locked",
	"xp_bar_bg", "xp_bar_fill",
]


# ============================================================================
# SFX и музыка (12.5)
# ============================================================================

func test_sfx_assets_exist() -> void:
	for sfx_id in REQUIRED_SFX:
		assert_true(AudioService.has_sfx(sfx_id), "SFX '%s' доступен (файл или варианты)" % sfx_id)
	# Семьи pickup/drop/capture: по 3 файла (12.5: «по 3 вариации»).
	for family in ["pickup", "drop", "capture"]:
		for suffix in ["1", "2", "3"]:
			var path := "res://assets/audio/sfx/%s_%s.wav" % [family, suffix]
			assert_true(FileAccess.file_exists(path), "SFX-файл '%s' существует" % path)


func test_music_assets_exist() -> void:
	for track in REQUIRED_MUSIC:
		var path := "res://assets/audio/music/%s.wav" % track
		assert_true(FileAccess.file_exists(path), "музыка '%s' существует" % track)


func test_play_sfx_robustness() -> void:
	# Неизвестный id и отсутствующий файл — без падения (fallback-тон).
	AudioService.play_sfx("nonexistent_sfx_xyz")
	AudioService.play_sfx("")
	AudioService.play_sfx("ui_click", 0.1, -3.0)
	assert_true(AudioService.voice_count() <= 16, "пул голосов <= 16 (12.5/12.6)")
	# Серия быстрых ходов: 30 вызовов — активных не больше 16 (старые крадутся).
	for i in 30:
		AudioService.play_sfx("capture" if i % 2 == 0 else "drop")
	assert_true(AudioService.voice_count() <= 16, "пул не растёт при серии (<= 16)")
	assert_true(AudioService.active_voice_count() <= 16, "активных голосов <= 16")


func test_volumes_apply_to_buses() -> void:
	# Шины должны существовать (создаёт AudioService; в --script _ready не
	# выполнялся — вызываем явно).
	AudioService._ensure_buses()
	Settings.set_path_for_tests("user://test_audio_juice.cfg")
	Settings.reload_from_disk()
	Settings.set_setting(Settings.KEY_SFX_VOLUME, 50)
	var sfx_db := AudioServer.get_bus_volume_db(AudioServer.get_bus_index("SFX"))
	assert_eq(snappedf(sfx_db, 0.01), snappedf(linear_to_db(0.5), 0.01), "SFX 50% -> linear_to_db(0.5)")
	Settings.set_setting(Settings.KEY_SFX_VOLUME, 0)
	assert_true(AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")), "SFX 0% -> mute")
	Settings.set_setting(Settings.KEY_MUSIC_VOLUME, 60)
	var music_db := AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music"))
	assert_eq(snappedf(music_db, 0.01), snappedf(linear_to_db(0.6), 0.01), "Music 60% -> linear_to_db(0.6)")
	Settings.set_setting(Settings.KEY_UI_VOLUME, 70)
	var ui_db := AudioServer.get_bus_volume_db(AudioServer.get_bus_index("UI"))
	assert_eq(snappedf(ui_db, 0.01), snappedf(linear_to_db(0.7), 0.01), "UI 70% -> linear_to_db(0.7)")
	# Восстановить дефолты (следующие тесты могут зависеть от настроек).
	Settings.set_setting(Settings.KEY_SFX_VOLUME, 80)
	Settings.set_setting(Settings.KEY_MUSIC_VOLUME, 60)
	Settings.set_setting(Settings.KEY_UI_VOLUME, 70)


func test_master_limiter_present() -> void:
	# Лимитер Master: пики <= -1 dBFS (12.5) — серия быстрых ходов не клиппит.
	AudioService._ensure_buses()
	var master := AudioServer.get_bus_index("Master")
	assert_true(master >= 0, "шина Master существует")
	assert_true(AudioServer.get_bus_effect_count(master) >= 1, "на Master стоит эффект (лимитер)")
	var found := false
	for i in AudioServer.get_bus_effect_count(master):
		var effect := AudioServer.get_bus_effect(master, i)
		if effect is AudioEffectLimiter:
			found = true
			assert_true((effect as AudioEffectLimiter).ceiling_db <= -1.0, "лимитер Master <= -1 dBFS")
	assert_true(found, "на Master стоит AudioEffectLimiter")


func test_music_play_and_switch() -> void:
	AudioService.play_music("menu")
	assert_eq(AudioService.current_music(), "menu", "тема меню установлена")
	AudioService.play_music("menu")  # повтор — no-op (не падает).
	assert_eq(AudioService.current_music(), "menu", "повтор той же темы — no-op")
	AudioService.play_music("nonexistent_track")
	assert_eq(AudioService.current_music(), "nonexistent_track", "нет файла — тема запомнена, тишина (без падения)")
	AudioService.play_music("battle")


# ============================================================================
# Визуальные ассеты (12.2)
# ============================================================================

func test_visual_assets_exist() -> void:
	var piece_types := ["king", "queen", "rook", "bishop", "knight", "pawn"]
	for type in piece_types:
		for prefix in ["w", "b"]:
			var path := "res://assets/pieces/%s_%s.png" % [prefix, type]
			assert_true(FileAccess.file_exists(path), "фигура '%s' существует" % path)
	for light in ["light", "dark"]:
		assert_true(FileAccess.file_exists("res://assets/board/tile_%s.png" % light), "тайл '%s' существует" % light)
	for kind in ["active", "passive", "trigger"]:
		assert_true(FileAccess.file_exists("res://assets/ui/kinds/%s.png" % kind), "иконка типа '%s' существует" % kind)
	for name in REQUIRED_UI_TEXTURES:
		assert_true(FileAccess.file_exists("res://assets/ui/textures/%s.png" % name), "UI-текстура '%s' существует" % name)
	assert_true(FileAccess.file_exists("res://assets/map/background.png"), "фон карты существует")
	for state in ["unvisited", "available", "current", "visited"]:
		assert_true(FileAccess.file_exists("res://assets/map/node_%s.png" % state), "узел '%s' существует" % state)
	for particle in ["dust", "spark", "flash", "vignette"]:
		assert_true(FileAccess.file_exists("res://assets/particles/%s.png" % particle), "частица '%s' существует" % particle)


func test_asset_catalog_textures() -> void:
	# Файл-first: все texture-хелперы отдают Texture2D (файлы сгенерированы).
	var piece_types := ["king", "queen", "rook", "bishop", "knight", "pawn"]
	for type: StringName in piece_types:
		assert_true(AssetCatalog.piece_texture(StringName(type), true) is Texture2D, "текстура фигуры '%s' (белые)" % str(type))
		assert_true(AssetCatalog.piece_texture(StringName(type), false) is Texture2D, "текстура фигуры '%s' (чёрные)" % str(type))
	assert_true(AssetCatalog.board_tile_texture(true) is Texture2D, "тайл светлой клетки")
	assert_true(AssetCatalog.board_tile_texture(false) is Texture2D, "тайл тёмной клетки")
	assert_true(AssetCatalog.map_background_texture() is Texture2D, "фон карты")
	for state in ["unvisited", "available", "current", "visited"]:
		assert_true(AssetCatalog.map_node_texture(state) is Texture2D, "узел '%s'" % state)
	assert_true(AssetCatalog.particle_texture("dust") is Texture2D, "частица dust")
	assert_true(AssetCatalog.particle_texture("spark") is Texture2D, "частица spark")
	assert_true(AssetCatalog.flash_texture() is Texture2D, "вспышка")
	assert_true(AssetCatalog.vignette_texture() is Texture2D, "виньетка")
	assert_true(AssetCatalog.ui_texture("panel") is Texture2D, "UI-текстура panel")
	# Иконки способностей из abilities.json: файл существует для каждой.
	var records: Array = _load_abilities()
	assert_true(not records.is_empty(), "abilities.json непуст")
	for record_variant in records:
		var record: Dictionary = record_variant
		var icon := str(record.get("icon", ""))
		assert_true(FileAccess.file_exists(icon), "иконка способности '%s' существует" % icon)


func test_scenes_load() -> void:
	# Сцены/скрипты загружаются (M7 не сломал загрузку экранов).
	for scene_name in ["boot", "main_menu", "map", "battle", "run_result", "arsenal", "settings", "help"]:
		var path: String = str(App.SCENE_PATHS.get(scene_name, ""))
		assert_true(not path.is_empty(), "путь сцены '%s' зарегистрирован" % scene_name)
		var packed := load(path)
		assert_true(packed is PackedScene, "сцена '%s' загружается" % scene_name)


# ============================================================================
# Juice (12.3/12.6): чистые формулы и лимиты
# ============================================================================

func test_juice_reduced_count() -> void:
	# reduce_motion: частицы x0.5 (11.6), округление вверх.
	assert_eq(Juice.reduced_count(10, false), 10, "без reduce_motion — без изменения")
	assert_eq(Juice.reduced_count(10, true), 5, "reduce_motion — x0.5")
	assert_eq(Juice.reduced_count(1, true), 1, "reduce_motion — округление вверх (1)")
	assert_eq(Juice.reduced_count(0, true), 0, "reduce_motion — 0")


func test_juice_particle_cap() -> void:
	var juice := Juice.new()
	# Лимит 64 активных (12.6): 100 частиц -> не более 64.
	juice.burst(Vector2(320, 320), "dust", 100, Color.WHITE)
	assert_eq(juice.particle_count(), 64, "лимит частиц 64 (12.6)")
	juice.burst_colors(Vector2(320, 320), "debris", 50, [Color.RED, Color.GREEN])
	assert_eq(juice.particle_count(), 64, "лимит частиц после burst_colors")
	# Вне дерева (тесты) burst не падает (queue_redraw под guard).
	assert_true(juice.particle_count() > 0, "частицы созданы вне дерева")
	juice.free()


func _load_abilities() -> Array:
	var file := FileAccess.open("res://data/abilities.json", FileAccess.READ)
	if file == null:
		return []
	var text := file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	return parsed if parsed is Array else []