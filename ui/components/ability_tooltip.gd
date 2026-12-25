# ui/components/ability_tooltip.gd
# AbilityTooltip — всплывающая подсказка способности (SPECIFICATION.md,
# 11.3/11.6; задача M6B). Полное описание С подстановкой чисел (params из
# data/abilities.json — одно место правки), тип (цвет + текст), остаток
# использований (пипсы/счётчики 11.3). Доступна с клавиатуры: якорь
# (иконка/карточка) вызывает show_for по focus_entered/mouse_entered; сам
# тултип ввод не перехватывает (MOUSE_FILTER_IGNORE) и не мигает.
# Позиция: под якорем, с удержанием в границах окна (1280×720).
class_name AbilityTooltip
extends PanelContainer

const WIDTH := 340.0

var _name_label: Label
var _type_label: Label
var _desc_label: Label
var _uses_label: Label


func _init() -> void:
	custom_minimum_size = Vector2(WIDTH, 0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", UiTheme.panel_style(UiTheme.PANEL, UiTheme.GOLD, 6, 2))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	add_child(box)
	_name_label = UiFactory.label("")
	_name_label.add_theme_font_override("font", UiTheme.title_font())
	_name_label.add_theme_font_size_override("font_size", 17)
	_name_label.add_theme_color_override("font_color", UiTheme.GOLD)
	box.add_child(_name_label)
	_type_label = UiFactory.label("")
	_type_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_type_label)
	_desc_label = UiFactory.label("")
	_desc_label.add_theme_color_override("font_color", UiTheme.TEXT)
	_desc_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_desc_label)
	_uses_label = UiFactory.label("")
	_uses_label.add_theme_color_override("font_color", UiTheme.PURPLE)
	_uses_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_uses_label.visible = false
	box.add_child(_uses_label)
	visible = false
	z_index = 50


## Показать тултип у якоря. record — запись abilities.json; remaining_text —
## остаток использований ("" — строка скрыта; текст форматирует вызывающая
## сторона: локализация «использований» зависит от scope способности).
func show_for(record: Dictionary, anchor: Control, remaining_text: String = "") -> void:
	var kind := str(record.get("kind", ""))
	_name_label.text = tr(str(record.get("name_key", "")))
	_type_label.text = _type_text(kind)
	_type_label.add_theme_color_override("font_color", AbilityCard.kind_color(kind))
	var params: Variant = record.get("params", {})
	if not (params is Dictionary):
		params = {}
	_desc_label.text = AbilityText.format_description(str(record.get("desc_key", "")), params as Dictionary)
	_uses_label.text = remaining_text
	_uses_label.visible = not remaining_text.is_empty()
	visible = true
	_reposition(anchor)


func hide_tooltip() -> void:
	visible = false


## Позиция под якорем; при нехватке места — сверху; удержание в окне.
## Один кадр ждём ради актуального размера после раскладки.
func _reposition(anchor: Control) -> void:
	if get_tree() == null:
		return
	await get_tree().process_frame
	if not visible or anchor == null or not is_instance_valid(anchor):
		return
	var anchor_rect := anchor.get_global_rect()
	var popup_size := size
	var viewport_size := get_viewport_rect().size
	var pos := Vector2(anchor_rect.position.x, anchor_rect.end.y + 6.0)
	if pos.y + popup_size.y > viewport_size.y:
		pos.y = anchor_rect.position.y - popup_size.y - 6.0
	pos.x = clampf(pos.x, 8.0, viewport_size.x - popup_size.x - 8.0)
	pos.y = clampf(pos.y, 8.0, viewport_size.y - popup_size.y - 8.0)
	global_position = pos


func _type_text(kind: String) -> String:
	match kind:
		"active":
			return tr("UI_TYPE_ACTIVE")
		"passive":
			return tr("UI_TYPE_PASSIVE")
		"trigger":
			return tr("UI_TYPE_TRIGGER")
	return ""