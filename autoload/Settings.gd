# autoload/Settings.gd
# Settings — настройки игрока (SPECIFICATION.md, 11.1, 11.6, 14.3):
# громкости Master/Music/SFX/UI, полноэкранный режим, уменьшение движения,
# координаты, скорость анимаций, язык (только ru). user://settings.cfg
# (ConfigFile), запись СРАЗУ при изменении (14.3).
# Шины Music/SFX/UI создаёт AudioService._ready (Позже Settings._ready —
# порядок автозагрузок 13.2), поэтому apply_to_audio() молча пропускает
# отсутствующие шины; AudioService применяет громкости после создания.
extends Node

## Изменена настройка (ключ, новое значение).
signal settings_changed(key: String, value: Variant)

const SETTINGS_PATH := "user://settings.cfg"
## Dest-файл импорта ru.csv: csv_translation-импортёр создаёт <basename>.<locale>.
## .translation и выставляет locale из имени файла. Source .csv в Godot 4.8
## НЕ резолвится через ResourceLoader.load (remap импорта не применяется к
## translation-файлам в рантайме) — грузим dest (проверено пробником).
const LOCALIZATION_DEST_PATH := "res://localization/ru.ru.translation"

const KEY_MASTER_VOLUME := "master_volume"
const KEY_MUSIC_VOLUME := "music_volume"
const KEY_SFX_VOLUME := "sfx_volume"
const KEY_UI_VOLUME := "ui_volume"
const KEY_FULLSCREEN := "fullscreen"
const KEY_REDUCE_MOTION := "reduce_motion"
const KEY_SHOW_COORDINATES := "show_coordinates"
const KEY_ANIMATION_SPEED := "animation_speed"
const KEY_LANGUAGE := "language"

## Значения по умолчанию (11.1: 80/60/80/70).
const DEFAULTS := {
	KEY_MASTER_VOLUME: 80,
	KEY_MUSIC_VOLUME: 60,
	KEY_SFX_VOLUME: 80,
	KEY_UI_VOLUME: 70,
	KEY_FULLSCREEN: false,
	KEY_REDUCE_MOTION: false,
	KEY_SHOW_COORDINATES: true,
	KEY_ANIMATION_SPEED: 100,
	KEY_LANGUAGE: "ru",
}

var _values: Dictionary = {}
var _path := SETTINGS_PATH


func _ready() -> void:
	_values = DEFAULTS.duplicate(true)
	_load_file()
	ensure_localization()
	_apply_window_mode()
	apply_to_audio()


## Регистрация локализации (14.2): в Godot 4 res://localization НЕ загружается
## автоматически (в отличие от Godot 3) — добавляем ru в TranslationServer
## и выставляем локаль языка. Идемпотентно (проверка по get_loaded_locales).
## Вызывается из _ready; в --script режиме _ready автозагрузок выполняется
## ПОСЛЕ _initialize раннера тестов — тесты вызывают этот метод явно.
func ensure_localization() -> void:
	var language := str(get_setting(KEY_LANGUAGE))
	if not TranslationServer.get_loaded_locales().has(language):
		var translation: Variant = ResourceLoader.load(LOCALIZATION_DEST_PATH)
		if translation is Translation:
			TranslationServer.add_translation(translation as Translation)
		else:
			push_warning("Settings: не удалось загрузить %s" % LOCALIZATION_DEST_PATH)
	TranslationServer.set_locale(language)


## Путь файла настроек (тесты: user://test_*.cfg). Вызывать до reload_from_disk().
func set_path_for_tests(path: String) -> void:
	_path = path


## Перечитать значения с диска (сброс к дефолтам + файл). Тесты.
func reload_from_disk() -> void:
	_values = DEFAULTS.duplicate(true)
	_load_file()


func get_setting(key: String) -> Variant:
	return _values.get(key, DEFAULTS.get(key))


## Установка с валидацией, немедленной записью и сигналом (14.3).
func set_setting(key: String, value: Variant) -> void:
	if not DEFAULTS.has(key):
		push_warning("Settings: неизвестный ключ '%s' проигнорирован" % key)
		return
	var normalized: Variant = _normalize(key, value)
	if _values.get(key) == normalized:
		return
	_values[key] = normalized
	_save_file()
	settings_changed.emit(key, normalized)
	_apply_side_effects(key)


## Применить громкости к шинам (0% — mute; иначе linear_to_db).
## Отсутствующие шины пропускаются (создаёт AudioService).
func apply_to_audio() -> void:
	_apply_bus_volume("Master", get_setting(KEY_MASTER_VOLUME))
	_apply_bus_volume("Music", get_setting(KEY_MUSIC_VOLUME))
	_apply_bus_volume("SFX", get_setting(KEY_SFX_VOLUME))
	_apply_bus_volume("UI", get_setting(KEY_UI_VOLUME))


func _apply_bus_volume(bus_name: String, percent: Variant) -> void:
	var index := AudioServer.get_bus_index(bus_name)
	if index < 0:
		return
	var value := clampi(int(percent), 0, 100)
	if value == 0:
		AudioServer.set_bus_mute(index, true)
		AudioServer.set_bus_volume_db(index, -80.0)
	else:
		AudioServer.set_bus_mute(index, false)
		AudioServer.set_bus_volume_db(index, linear_to_db(float(value) / 100.0))


func _apply_side_effects(key: String) -> void:
	match key:
		KEY_MASTER_VOLUME, KEY_MUSIC_VOLUME, KEY_SFX_VOLUME, KEY_UI_VOLUME:
			apply_to_audio()
		KEY_FULLSCREEN:
			_apply_window_mode()
		KEY_LANGUAGE:
			ensure_localization()


func _apply_window_mode() -> void:
	if bool(get_setting(KEY_FULLSCREEN)):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)


func _normalize(key: String, value: Variant) -> Variant:
	match key:
		KEY_MASTER_VOLUME, KEY_MUSIC_VOLUME, KEY_SFX_VOLUME, KEY_UI_VOLUME:
			return clampi(int(value), 0, 100)
		KEY_FULLSCREEN, KEY_REDUCE_MOTION, KEY_SHOW_COORDINATES:
			return bool(value)
		KEY_ANIMATION_SPEED:
			return clampi(int(value), 10, 400)
		KEY_LANGUAGE:
			var language := str(value)
			if language != "ru":
				push_warning("Settings: язык '%s' не поддерживается (MVP: только ru)" % language)
				return "ru"
			return language
	return value


func _load_file() -> void:
	if not FileAccess.file_exists(_path):
		return
	var config := ConfigFile.new()
	var error := config.load(_path)
	if error != OK:
		push_warning("Settings: не удалось прочитать %s (код %d) — значения по умолчанию" % [_path, error])
		return
	for key in DEFAULTS.keys():
		if config.has_section_key("settings", key):
			_values[key] = _normalize(key, config.get_value("settings", key))


func _save_file() -> void:
	var config := ConfigFile.new()
	for key in _values.keys():
		config.set_value("settings", key, _values[key])
	var error := config.save(_path)
	if error != OK:
		push_warning("Settings: не удалось сохранить %s (код %d)" % [_path, error])