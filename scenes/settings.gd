# scenes/settings.gd
# Settings — экран настроек (SPECIFICATION.md, 11.1, 11.6; задача M6A):
# громкости Master/Music/SFX/UI (слайдеры 0–100), полноэкранный режим,
# «Уменьшить движение», координаты, скорость анимаций, язык (только ru).
# Значения — из автозагрузки Settings (запись сразу при изменении, 14.3).
# «Сбросить прогресс» — два модальных окна: предупреждение -> ввод слова
# «СБРОС»; ProfileService.reset_profile() НЕ удаляет run.json.
#
# M6C — два режима: (а) отдельная сцена (возврат — App.back_or_menu);
# (б) ОВЕРЛЕЙ поверх боя/паузы (battle.gd инстанцирует сцену; возврат —
# сигнал closed, состояние боя не теряется).
extends Control

## Оверлейный режим: запрос закрытия (сцена-владелец освобождает инстанс).
signal closed

const VOLUME_ROWS := [
	[Settings.KEY_MASTER_VOLUME, "UI_VOLUME_MASTER"],
	[Settings.KEY_MUSIC_VOLUME, "UI_VOLUME_MUSIC"],
	[Settings.KEY_SFX_VOLUME, "UI_VOLUME_SFX"],
	[Settings.KEY_UI_VOLUME, "UI_VOLUME_UI"],
]

var _sliders: Dictionary = {}
var _value_labels: Dictionary = {}
var _checks: Dictionary = {}
var _speed_option: OptionButton
var _reset_warning_overlay: Control
var _reset_input_overlay: Control
var _reset_input: LineEdit
var _reset_hint: Label
var _reset_result_label: Label


func _ready() -> void:
	add_child(UiFactory.background())
	_build_ui()
	_load_from_settings()


func _build_ui() -> void:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 40)
	margin.add_theme_constant_override("margin_right", 40)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	scroll.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	margin.add_child(box)
	var title := UiFactory.title_label(tr("UI_SETTINGS"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	box.add_child(title)
	# Громкости (11.1).
	var volume_panel := UiFactory.panel()
	box.add_child(volume_panel)
	var volume_box := VBoxContainer.new()
	volume_box.add_theme_constant_override("separation", 8)
	volume_panel.add_child(volume_box)
	for row in VOLUME_ROWS:
		_add_volume_row(volume_box, str(row[0]), str(row[1]))
	# Экран и доступность (11.6).
	var display_panel := UiFactory.panel()
	box.add_child(display_panel)
	var display_box := VBoxContainer.new()
	display_box.add_theme_constant_override("separation", 8)
	display_panel.add_child(display_box)
	_add_check(display_box, Settings.KEY_FULLSCREEN, "UI_FULLSCREEN")
	_add_check(display_box, Settings.KEY_REDUCE_MOTION, "UI_REDUCE_MOTION")
	_add_check(display_box, Settings.KEY_SHOW_COORDINATES, "UI_SHOW_COORDINATES")
	_add_option_row(display_box, "UI_ANIMATION_SPEED")
	_add_option_row(display_box, "UI_LANGUAGE")
	# Сброс прогресса (14.3) + результат.
	var reset_button := UiFactory.button(tr("UI_RESET_PROGRESS"))
	reset_button.pressed.connect(_on_reset_pressed)
	box.add_child(reset_button)
	_reset_result_label = UiFactory.label("")
	_reset_result_label.add_theme_color_override("font_color", UiTheme.SUCCESS)
	_reset_result_label.visible = false
	box.add_child(_reset_result_label)
	var back_button := UiFactory.button(tr("UI_BACK"), "ui_back")
	back_button.pressed.connect(_on_back_pressed)
	box.add_child(back_button)
	_build_reset_dialogs()


## Оверлейный режим (M6C): сцена — не current_scene (владелец — бой/пауза).
func _is_overlay() -> bool:
	return get_tree().current_scene != self


func _on_back_pressed() -> void:
	if _is_overlay():
		closed.emit()
	else:
		App.back_or_menu()


func _add_volume_row(box: VBoxContainer, key: String, label_key: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	var name_label := UiFactory.label(tr(label_key))
	name_label.custom_minimum_size = Vector2(240, 0)
	row.add_child(name_label)
	var slider := HSlider.new()
	slider.min_value = 0
	slider.max_value = 100
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.focus_mode = Control.FOCUS_ALL
	slider.value_changed.connect(_on_slider_changed.bind(key))
	row.add_child(slider)
	var value_label := UiFactory.label("")
	value_label.custom_minimum_size = Vector2(64, 0)
	row.add_child(value_label)
	_sliders[key] = slider
	_value_labels[key] = value_label


func _on_slider_changed(value: float, key: String) -> void:
	Settings.set_setting(key, int(round(value)))
	_update_value_label(key)


func _update_value_label(key: String) -> void:
	var label: Label = _value_labels[key]
	label.text = tr("UI_PERCENT").format({"value": int(Settings.get_setting(key))})


func _add_check(box: VBoxContainer, key: String, label_key: String) -> void:
	var check := CheckButton.new()
	check.text = tr(label_key)
	check.focus_mode = Control.FOCUS_ALL
	check.toggled.connect(_on_check_toggled.bind(key))
	box.add_child(check)
	_checks[key] = check


func _on_check_toggled(pressed: bool, key: String) -> void:
	Settings.set_setting(key, pressed)


func _add_option_row(box: VBoxContainer, label_key: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	var name_label := UiFactory.label(tr(label_key))
	name_label.custom_minimum_size = Vector2(240, 0)
	row.add_child(name_label)
	var option := OptionButton.new()
	option.focus_mode = Control.FOCUS_ALL
	if label_key == "UI_ANIMATION_SPEED":
		option.add_item(tr("UI_ANIM_SPEED_100"), 100)
		option.add_item(tr("UI_ANIM_SPEED_150"), 150)
		option.item_selected.connect(_on_speed_selected)
		_speed_option = option
	else:
		option.add_item(tr("UI_LANGUAGE_RU"), 0)
		option.item_selected.connect(func(index: int): Settings.set_setting(Settings.KEY_LANGUAGE, "ru"))
	row.add_child(option)


func _on_speed_selected(index: int) -> void:
	Settings.set_setting(Settings.KEY_ANIMATION_SPEED, _speed_option.get_item_id(index))


func _load_from_settings() -> void:
	for row in VOLUME_ROWS:
		var key := str(row[0])
		_sliders[key].value = float(Settings.get_setting(key))
		_update_value_label(key)
	for key in _checks.keys():
		_checks[key].button_pressed = bool(Settings.get_setting(key))
	var speed := int(Settings.get_setting(Settings.KEY_ANIMATION_SPEED))
	for index in _speed_option.item_count:
		if _speed_option.get_item_id(index) == speed:
			_speed_option.select(index)
			break


# --- Диалоги сброса прогресса (два модальных окна, 11.1) -------------------

func _build_reset_dialogs() -> void:
	# Окно 1: предупреждение о необратимости (run.json не удаляется).
	var warning := UiFactory.modal_overlay()
	_reset_warning_overlay = warning["overlay"]
	var warning_panel := UiFactory.panel(UiTheme.PANEL, UiTheme.GOLD)
	warning_panel.custom_minimum_size = Vector2(520, 0)
	warning["center"].add_child(warning_panel)
	var warning_box := VBoxContainer.new()
	warning_box.add_theme_constant_override("separation", 12)
	warning_panel.add_child(warning_box)
	var warning_title := UiFactory.label(tr("UI_RESET_WARN_TITLE"))
	warning_title.add_theme_font_override("font", UiTheme.title_font())
	warning_title.add_theme_font_size_override("font_size", 24)
	warning_title.add_theme_color_override("font_color", UiTheme.GOLD)
	warning_box.add_child(warning_title)
	warning_box.add_child(UiFactory.label(tr("UI_RESET_WARN_TEXT")))
	var warning_buttons := HBoxContainer.new()
	warning_buttons.alignment = BoxContainer.ALIGNMENT_END
	warning_buttons.add_theme_constant_override("separation", 8)
	warning_box.add_child(warning_buttons)
	var cancel_button := UiFactory.button(tr("UI_CANCEL"))
	cancel_button.pressed.connect(func(): _reset_warning_overlay.visible = false)
	warning_buttons.add_child(cancel_button)
	var next_button := UiFactory.button(tr("UI_NEXT"))
	next_button.pressed.connect(_show_reset_input)
	warning_buttons.add_child(next_button)
	add_child(_reset_warning_overlay)
	# Окно 2: ввод слова «СБРОС».
	var input_overlay := UiFactory.modal_overlay()
	_reset_input_overlay = input_overlay["overlay"]
	var input_panel := UiFactory.panel(UiTheme.PANEL, UiTheme.GOLD)
	input_panel.custom_minimum_size = Vector2(520, 0)
	input_overlay["center"].add_child(input_panel)
	var input_box := VBoxContainer.new()
	input_box.add_theme_constant_override("separation", 12)
	input_panel.add_child(input_box)
	_reset_hint = UiFactory.label(tr("UI_RESET_TYPE_HINT"))
	_reset_hint.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	input_box.add_child(_reset_hint)
	_reset_input = LineEdit.new()
	# Слово подтверждения — ключ локализации (16.5: нет русских строк в коде).
	_reset_input.placeholder_text = tr("UI_RESET_CONFIRM_WORD")
	_reset_input.focus_mode = Control.FOCUS_ALL
	input_box.add_child(_reset_input)
	var input_buttons := HBoxContainer.new()
	input_buttons.alignment = BoxContainer.ALIGNMENT_END
	input_buttons.add_theme_constant_override("separation", 8)
	input_box.add_child(input_buttons)
	var input_cancel := UiFactory.button(tr("UI_CANCEL"))
	input_cancel.pressed.connect(func(): _reset_input_overlay.visible = false)
	input_buttons.add_child(input_cancel)
	var confirm_button := UiFactory.button(tr("UI_RESET_PROGRESS"))
	confirm_button.pressed.connect(_on_reset_confirmed)
	input_buttons.add_child(confirm_button)
	add_child(_reset_input_overlay)


func _on_reset_pressed() -> void:
	_reset_result_label.visible = false
	_reset_input.text = ""
	_reset_hint.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	_reset_warning_overlay.visible = true


func _show_reset_input() -> void:
	_reset_warning_overlay.visible = false
	_reset_input_overlay.visible = true
	_reset_input.grab_focus()


func _on_reset_confirmed() -> void:
	if _reset_input.text.strip_edges().to_upper() != tr("UI_RESET_CONFIRM_WORD"):
		_reset_hint.add_theme_color_override("font_color", UiTheme.DANGER)
		_reset_input.grab_focus()
		return
	# reset_profile НЕ трогает run.json (14.3); profile_loaded -> сводки обновятся.
	ProfileService.reset_profile()
	_reset_input_overlay.visible = false
	_reset_result_label.text = tr("UI_RESET_DONE")
	_reset_result_label.visible = true


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			if _reset_input_overlay.visible:
				_reset_input_overlay.visible = false
				get_viewport().set_input_as_handled()
			elif _reset_warning_overlay.visible:
				_reset_warning_overlay.visible = false
				get_viewport().set_input_as_handled()
			elif _is_overlay():
				# Оверлейный режим: «пустой» Esc — закрыть оверлей (бой не
				# выгружаем). Сценарный режим — возврат сцены.
				closed.emit()
				get_viewport().set_input_as_handled()
			else:
				App.back_or_menu()
				get_viewport().set_input_as_handled()