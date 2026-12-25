# ui/pause_menu.gd
# PauseMenu — меню паузы (SPECIFICATION.md, 13.7; M6C). «Продолжить»,
# «Настройки», «Справка», «Выйти в меню» (с подтверждением: забег сохранён на
# начало текущего боя — снимок записан в начале стадии). Открывается кнопкой
# «Пауза»/Esc (логика состояний — в battle.gd: недоступна в черновике/
# уведомлении/итогах). На время паузы ввод по доске выключен сценой; AI-поиск
# продолжается (свой _process AIService), результат удерживается контроллером
# («не терять результат»).
#
# Настройки/Справка — оверлеи поверх боя (сцена не выгружается — состояние боя
# не теряется); battle.gd освобождает их по возврату.
#
# Раскладка: структура в _init (ВНЕ дерева), ВСЕ anchors — в _ready (ВНУТРИ):
# грабли M6B — set_anchors_preset(FULL_RECT) вне дерева раздувает rect.
class_name PauseMenu
extends Control

signal resume_requested
signal settings_requested
signal help_requested
signal exit_requested

var _bg: ColorRect = null
var _center: CenterContainer = null
var _panel: PanelContainer = null
var _confirm_overlay: Control = null
var _confirm_dim: ColorRect = null
var _confirm_center: CenterContainer = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_bg = ColorRect.new()
	_bg.color = Color(0, 0, 0, 0.55)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)
	_center = CenterContainer.new()
	_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_center)
	_panel = UiFactory.panel(UiTheme.PANEL, UiTheme.PURPLE)
	_panel.custom_minimum_size = Vector2(360, 0)
	_center.add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_panel.add_child(box)
	var title := UiFactory.title_label(tr("UI_PAUSE"))
	box.add_child(title)
	var resume_button := UiFactory.button(tr("UI_CONTINUE"))
	resume_button.pressed.connect(func(): resume_requested.emit())
	box.add_child(resume_button)
	var settings_button := UiFactory.button(tr("UI_SETTINGS"))
	settings_button.pressed.connect(func(): settings_requested.emit())
	box.add_child(settings_button)
	var help_button := UiFactory.button(tr("UI_HELP"))
	help_button.pressed.connect(func(): help_requested.emit())
	box.add_child(help_button)
	var exit_button := UiFactory.button(tr("UI_TO_MENU"), "ui_back")
	exit_button.pressed.connect(_on_exit_pressed)
	box.add_child(exit_button)
	_build_confirm()


func _ready() -> void:
	# Anchors ТУТ (в дереве) — см. грабли в шапке файла.
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm_center.set_anchors_preset(Control.PRESET_FULL_RECT)


## Подтверждение выхода (AcceptDialog без отмены — грабли M6A: у AcceptDialog
## нет cancel_button_text; своя мини-панель с «Отменой»).
func _build_confirm() -> void:
	_confirm_overlay = Control.new()
	_confirm_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_confirm_overlay.visible = false
	add_child(_confirm_overlay)
	_confirm_dim = ColorRect.new()
	_confirm_dim.color = Color(0, 0, 0, 0.35)
	_confirm_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_confirm_overlay.add_child(_confirm_dim)
	_confirm_center = CenterContainer.new()
	_confirm_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_confirm_overlay.add_child(_confirm_center)
	var panel := UiFactory.panel(UiTheme.PANEL, UiTheme.DANGER)
	_confirm_center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var title := UiFactory.label(tr("UI_PAUSE_EXIT_TITLE"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", UiTheme.GOLD)
	box.add_child(title)
	var text := UiFactory.label(tr("UI_PAUSE_EXIT_TEXT"))
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	box.add_child(text)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(buttons)
	var confirm_button := UiFactory.button(tr("UI_OK"))
	confirm_button.pressed.connect(_on_exit_confirmed)
	buttons.add_child(confirm_button)
	var cancel_button := UiFactory.button(tr("UI_CANCEL"), "ui_back")
	cancel_button.pressed.connect(func(): _confirm_overlay.visible = false)
	buttons.add_child(cancel_button)


func _on_exit_pressed() -> void:
	_confirm_overlay.visible = true


func _on_exit_confirmed() -> void:
	_confirm_overlay.visible = false
	exit_requested.emit()


func open() -> void:
	_confirm_overlay.visible = false
	visible = true


func close() -> void:
	visible = false


## Esc: сначала скрыть подтверждение выхода, иначе — «Продолжить» (дети
## получают _unhandled_input ПЕРВЫМИ — battle.gd сюда не дойдёт).
func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if (event as InputEventKey).keycode == KEY_ESCAPE:
		if _confirm_overlay.visible:
			_confirm_overlay.visible = false
		else:
			resume_requested.emit()
		get_viewport().set_input_as_handled()