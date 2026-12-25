# ui/battle_result.gd
# BattleResult — итоги встречи (SPECIFICATION.md, 11.2/13.7; M6C). Оверлей
# поверх боя: полученный XP по героям (XP_GAINED-события award_victory),
# новые способности/подвиги встречи (FIFO-уведомления ProfileService),
# взято за забег (RunStats.total_captures), кнопка «Продолжить» — сохранение
# run.json на состояние карты (без battle_snapshot; complete_node) и возврат
# на карту; для босса — «Продолжить» ведёт на RunResult (победа в акте).
#
# Раскладка: структура в _init (ВНЕ дерева), ВСЕ anchors — в _ready (ВНУТРИ):
# грабли M6B — set_anchors_preset(FULL_RECT) вне дерева раздувает rect.
class_name BattleResult
extends Control

## «Продолжить» (сцена: finalize_encounter + навигация).
signal continue_pressed

var _bg: ColorRect = null
var _center: CenterContainer = null
var _panel: PanelContainer = null
var _content_box: VBoxContainer = null
var _continue_button: Button = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_bg = ColorRect.new()
	_bg.color = Color(0, 0, 0, 0.6)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)
	_center = CenterContainer.new()
	_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_center)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UiTheme.frame_style())
	_center.add_child(_panel)
	_content_box = VBoxContainer.new()
	_content_box.add_theme_constant_override("separation", 8)
	_panel.add_child(_content_box)
	_continue_button = UiFactory.button(tr("UI_CONTINUE"))
	_continue_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_continue_button.pressed.connect(func(): continue_pressed.emit())


func _ready() -> void:
	# Anchors ТУТ (в дереве) — см. грабли в шапке файла.
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_center.set_anchors_preset(Control.PRESET_FULL_RECT)


## Показ итогов: payload {outcome: won/boss_won, xp_events, unlocks} + забег
## (взятые за забег). Пересобирает содержимое.
func setup(payload: Dictionary, run_state: RunState) -> void:
	visible = true
	for child in _content_box.get_children():
		if child != _continue_button:
			child.queue_free()
	var outcome := str(payload.get("outcome", "won"))
	var title_key := "UI_RESULT_BOSS" if outcome == "boss_won" else "UI_RESULT_VICTORY"
	var title := UiFactory.title_label(tr(title_key))
	_content_box.add_child(title)
	# XP по героям (5.2: clear_xp + выживание + xp_bonus финала).
	var xp_lines: Array[String] = []
	for event_variant in payload.get("xp_events", []):
		var event: Dictionary = event_variant
		if StringName(str(event.get("type", ""))) != GameEvents.XP_GAINED:
			continue
		var amount := int(event.get("amount", 0))
		if amount <= 0:
			continue
		xp_lines.append(tr("UI_RESULT_XP_LINE").format({
			"hero": tr("HERO_" + str(event.get("hero", "")).to_upper() + "_NAME"),
			"amount": amount,
			"level": int(event.get("level", 1)),
		}))
	_content_box.add_child(_make_section(tr("UI_RESULT_XP"), xp_lines))
	# Новые способности/подвиги встречи (уведомления этого боя).
	var ability_names: Array[String] = []
	var achievement_names: Array[String] = []
	var abilities: Dictionary = ContentDB.abilities
	for notification_variant in payload.get("unlocks", []):
		var notification: Dictionary = notification_variant
		for ability_id_variant in notification.get("abilities", []):
			var ability_id := StringName(str(ability_id_variant))
			var record: Dictionary = abilities.get(ability_id, {})
			ability_names.append(tr(str(record.get("name_key", ""))))
		for achievement_id_variant in notification.get("achievements", []):
			var ach := UiFactory.achievement_record(str(achievement_id_variant))
			achievement_names.append(tr(str(ach.get("name_key", ""))))
	_content_box.add_child(_make_section(tr("UI_RESULT_NEW_ABILITIES"), ability_names))
	_content_box.add_child(_make_section(tr("UI_RESULT_NEW_ACHIEVEMENTS"), achievement_names))
	# Взято за забег (13.8: total_captures).
	if run_state != null:
		var captures := UiFactory.label(tr("UI_RESULT_CAPTURES").format({"count": run_state.run_stats.total_captures}))
		captures.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		captures.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
		_content_box.add_child(captures)
	_content_box.add_child(_continue_button)
	if _continue_button.is_inside_tree():
		_continue_button.grab_focus()
	UiFactory.play_ui_sound("victory")


func _make_section(header_text: String, items: Array[String]) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	var header := UiFactory.label(header_text)
	header.add_theme_color_override("font_color", UiTheme.GOLD)
	box.add_child(header)
	if items.is_empty():
		var none := UiFactory.label(tr("UI_RESULT_NONE"))
		none.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
		box.add_child(none)
	else:
		for item in items:
			var line := UiFactory.label(item)
			line.add_theme_color_override("font_color", UiTheme.TEXT)
			box.add_child(line)
	return box