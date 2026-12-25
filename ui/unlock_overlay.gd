# ui/unlock_overlay.gd
# UnlockOverlay — уведомление об открытии (SPECIFICATION.md, 11.7; M6C).
# Заголовок «Подвиг получен!», название подвига + условие, карточки открытых
# способностей (1-2: иконка/название/тип/полное описание), одна кнопка
# «Продолжить» (Enter/Space/клик). НЕ закрывается по таймеру; очередь FIFO —
# очередь ведёт BattleController (один payload = одно уведомление ProfileService).
# Визуал (базовая версия M6C): затемнение + золотая рамка (UiTheme.frame_style)
# + вспышка; частицы/искры — M7. В бою показывается после анимации хода и до
# черновиков (13.7).
#
# Раскладка: структура в _init (ВНЕ дерева), ВСЕ anchors — в _ready (ВНУТРИ):
# грабли M6B — set_anchors_preset(FULL_RECT) вне дерева раздувает rect.
class_name UnlockOverlay
extends Control

## Оверлей закрыт кнопкой/Enter/Space (сцена -> controller.unlock_closed()).
signal closed

var _bg: ColorRect = null
var _center: CenterContainer = null
var _panel: PanelContainer = null
var _content_box: VBoxContainer = null
var _continue_button: Button = null
var _flashing := false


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
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UiTheme.frame_style())
	_center.add_child(_panel)
	_content_box = VBoxContainer.new()
	_content_box.add_theme_constant_override("separation", 12)
	_panel.add_child(_content_box)
	_continue_button = UiFactory.button(tr("UI_CONTINUE"))
	_continue_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_continue_button.pressed.connect(_on_continue_pressed)


func _ready() -> void:
	# Anchors ТУТ (в дереве) — см. грабли в шапке файла.
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_center.set_anchors_preset(Control.PRESET_FULL_RECT)


## Показ уведомления (payload — запись FIFO ProfileService:
## {achievements: Array, abilities: Array}). Пересобирает содержимое.
func setup(payload: Dictionary) -> void:
	visible = true
	for child in _content_box.get_children():
		if child != _continue_button:
			child.queue_free()
	var title := UiFactory.title_label(tr("UI_UNLOCK_TITLE"))
	_content_box.add_child(title)
	var achievements: Array = payload.get("achievements", [])
	for achievement_id_variant in achievements:
		var record := UiFactory.achievement_record(str(achievement_id_variant))
		var name_label := UiFactory.label(tr(str(record.get("name_key", ""))))
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.add_theme_color_override("font_color", UiTheme.GOLD)
		name_label.add_theme_font_size_override("font_size", 22)
		_content_box.add_child(name_label)
		var desc_label := UiFactory.label(tr(str(record.get("desc_key", ""))))
		desc_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		desc_label.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
		_content_box.add_child(desc_label)
	var abilities: Dictionary = ContentDB.abilities
	var cards_row := HBoxContainer.new()
	cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cards_row.add_theme_constant_override("separation", 16)
	_content_box.add_child(cards_row)
	for ability_id_variant in payload.get("abilities", []):
		var ability_id := StringName(str(ability_id_variant))
		var card := AbilityCard.new()
		# Герой не важен для отображения (hero_id не рендерится); способности
		# уведомления — сводный список из наград подвигов.
		card.setup(abilities.get(ability_id, {}), StringName(""), true, false)
		cards_row.add_child(card)
	_content_box.add_child(_continue_button)
	# Фокус на «Продолжить» — Enter/Space работают штатно (11.7).
	if _continue_button.is_inside_tree():
		_continue_button.grab_focus()
	UiFactory.play_ui_sound("achievement_unlock")
	_flash_panel()


## Базовая вспышка золотой рамки (полный визуал 12.3/11.7 — M7).
func _flash_panel() -> void:
	if _flashing:
		return
	_flashing = true
	_panel.modulate = Color(1.6, 1.5, 1.2)
	var tween := create_tween()
	tween.tween_property(_panel, "modulate", Color.WHITE, 0.3)
	tween.finished.connect(func(): _flashing = false)


## Центры карточек способностей (глобальные координаты) — для искр M7
## (12.3 строка 13: «искры вокруг карточек»). Вызывать ПОСЛЕ кадра раскладки.
func card_centers() -> Array[Vector2]:
	var result: Array[Vector2] = []
	for child in _content_box.get_children():
		var row := child as HBoxContainer
		if row == null:
			continue
		for card_variant in row.get_children():
			var card := card_variant as AbilityCard
			if card != null:
				result.append(card.get_global_rect().get_center())
	return result


func _on_continue_pressed() -> void:
	visible = false
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if (event as InputEventKey).keycode == KEY_ENTER or (event as InputEventKey).keycode == KEY_SPACE:
		_on_continue_pressed()
		get_viewport().set_input_as_handled()