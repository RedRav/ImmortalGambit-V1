# scenes/main_menu.gd
# MainMenu — главное меню (SPECIFICATION.md, 11.1; задача M6A): «Новый забег»
# с полем seed (число или строка -> hash, показ числа), «Продолжить» (активна
# только при валидном Незавершённом сохранении), «Арсенал», «Настройки»,
# «Справка», «Выход»; сводка профиля в углу (обновляется по сигналам
# ProfileService). UI не хранит копию профиля/забега — только запросы.
extends Control

var _continue_button: Button
var _seed_edit: LineEdit
var _seed_info_label: Label
var _summary_label: Label
var _overwrite_dialog: AcceptDialog


func _ready() -> void:
	add_child(UiFactory.background())
	_build_ui()
	_refresh_continue()
	_refresh_summary()
	ProfileService.profile_loaded.connect(_on_profile_loaded)
	ProfileService.unlocks_granted.connect(_on_unlocks_granted)


func _build_ui() -> void:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	center.add_child(box)
	box.add_child(UiFactory.title_label(tr("UI_GAME_TITLE")))
	# Панель нового забега: поле seed + кнопка «Случайный seed» (11.1).
	var seed_panel := UiFactory.panel()
	box.add_child(seed_panel)
	var seed_box := HBoxContainer.new()
	seed_box.add_theme_constant_override("separation", 8)
	seed_panel.add_child(seed_box)
	_seed_edit = LineEdit.new()
	_seed_edit.placeholder_text = tr("UI_SEED_PLACEHOLDER")
	_seed_edit.custom_minimum_size = Vector2(220, 0)
	_seed_edit.focus_mode = Control.FOCUS_ALL
	_seed_edit.text_changed.connect(_on_seed_text_changed)
	seed_box.add_child(_seed_edit)
	var random_button := UiFactory.button(tr("UI_SEED_RANDOM"))
	random_button.pressed.connect(_on_random_seed_pressed)
	seed_box.add_child(random_button)
	_seed_info_label = UiFactory.label("")
	_seed_info_label.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	seed_box.add_child(_seed_info_label)
	var new_run_button := UiFactory.button(tr("UI_NEW_RUN"))
	new_run_button.pressed.connect(_on_new_run_pressed)
	box.add_child(new_run_button)
	_continue_button = UiFactory.button(tr("UI_CONTINUE"))
	_continue_button.pressed.connect(_on_continue_pressed)
	box.add_child(_continue_button)
	var arsenal_button := UiFactory.button(tr("UI_ARSENAL"))
	arsenal_button.pressed.connect(func(): App.goto_scene("arsenal"))
	box.add_child(arsenal_button)
	var settings_button := UiFactory.button(tr("UI_SETTINGS"))
	settings_button.pressed.connect(func(): App.goto_scene("settings"))
	box.add_child(settings_button)
	var help_button := UiFactory.button(tr("UI_HELP"))
	help_button.pressed.connect(func(): App.goto_scene("help"))
	box.add_child(help_button)
	var quit_button := UiFactory.button(tr("UI_QUIT"))
	quit_button.pressed.connect(func(): get_tree().quit())
	box.add_child(quit_button)
	# Подтверждение перезаписи существующего забега (11.1).
	_overwrite_dialog = AcceptDialog.new()
	_overwrite_dialog.title = tr("UI_OVERWRITE_TITLE")
	_overwrite_dialog.dialog_text = tr("UI_OVERWRITE_TEXT")
	_overwrite_dialog.ok_button_text = tr("UI_OK")
	_overwrite_dialog.confirmed.connect(_on_overwrite_confirmed)
	add_child(_overwrite_dialog)
	# Сводка профиля (правый нижний угол; не перехватывает ввод).
	_summary_label = UiFactory.label("")
	_summary_label.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	_summary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_summary_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_summary_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_summary_label.offset_left = -420.0
	_summary_label.offset_top = -48.0
	_summary_label.offset_right = -12.0
	_summary_label.offset_bottom = -12.0
	add_child(_summary_label)


func _on_seed_text_changed(_text: String) -> void:
	_refresh_seed_info()


func _refresh_seed_info() -> void:
	var text := _seed_edit.text.strip_edges()
	if text.is_empty():
		_seed_info_label.text = ""
		return
	_seed_info_label.text = tr("UI_SEED_INFO").format({"seed": App.parse_seed(text)})


func _on_random_seed_pressed() -> void:
	_seed_edit.text = str(randi())
	# Программная установка .text НЕ эмитит text_changed (Godot 4.8) —
	# обновляем метку «Seed: N» явно (иначе она устаревает).
	_refresh_seed_info()


func _on_new_run_pressed() -> void:
	if App.has_unfinished_run():
		_overwrite_dialog.popup_centered()
	else:
		_start_new_run()


func _on_overwrite_confirmed() -> void:
	_start_new_run()


func _start_new_run() -> void:
	App.start_new_run(_seed_edit.text)


func _on_continue_pressed() -> void:
	App.continue_run()


func _on_profile_loaded(_profile: Profile) -> void:
	_refresh_summary()


func _on_unlocks_granted(_achievements: Array, _abilities: Array) -> void:
	_refresh_summary()


func _refresh_continue() -> void:
	_continue_button.disabled = not App.has_unfinished_run()


## Сводка «Подвиги: X/Y · Способности: Z/W» (11.1) — из ProfileService/ContentDB.
func _refresh_summary() -> void:
	var achievements_total := ContentDB.achievements.size()
	var abilities_total := ContentDB.abilities.size()
	_summary_label.text = tr("UI_PROFILE_SUMMARY").format({
		"achievements": ProfileService.get_completed_achievements().size(),
		"achievements_total": achievements_total,
		"abilities": ProfileService.get_unlocked_abilities().size(),
		"abilities_total": abilities_total,
	})