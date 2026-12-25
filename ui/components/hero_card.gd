# ui/components/hero_card.gd
# HeroCard — строка героя: иконка (силуэт фигуры), название, уровень, полоса
# XP «текущий/порог» (11.3), иконки взятых способностей с тултипами (полное
# описание с числами + остаток использований). Используется в правой панели
# боя и в панели героев карты (M6B). Данные приходят извне (RunState.heroes /
# stage.heroes) — карточка ничего не хранит и не пересчитывает.
# Тултипы доступны с клавиатуры: иконки способностей — focusable (11.6).
class_name HeroCard
extends PanelContainer

## Герой карточки (M7: вспышка карточки героя при открытии черновика,
## 12.3 строка 11 — сцена ищет карточку по hero_id).
var hero_id := StringName()

var _icon_rect: TextureRect
var _name_label: Label
var _level_label: Label
var _xp_bar: XpBar
var _abilities_box: HBoxContainer
var _tooltip: AbilityTooltip
var _remaining: Dictionary = {}


func _init() -> void:
	add_theme_stylebox_override("panel", UiTheme.row_style())
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
	add_child(hbox)
	_icon_rect = TextureRect.new()
	_icon_rect.custom_minimum_size = Vector2(32, 32)
	_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(_icon_rect)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	hbox.add_child(info)
	_name_label = UiFactory.label("")
	_name_label.add_theme_color_override("font_color", UiTheme.GOLD)
	info.add_child(_name_label)
	_level_label = UiFactory.label("")
	_level_label.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	info.add_child(_level_label)
	_xp_bar = XpBar.new()
	info.add_child(_xp_bar)
	_abilities_box = HBoxContainer.new()
	_abilities_box.add_theme_constant_override("separation", 6)
	_abilities_box.alignment = BoxContainer.ALIGNMENT_END
	hbox.add_child(_abilities_box)


## Заполнение карточки. remaining: ability_id -> текст остатка использований
## («1 исп.» / «0 исп.» — форматирует вызывающая сторона, она знает scope);
## пустой словарь — строка остатка в тултипе скрыта.
func setup(hero_id: StringName, xp: int, level: int, abilities: Array, tooltip: AbilityTooltip, remaining: Dictionary = {}) -> void:
	_tooltip = tooltip
	_remaining = remaining
	self.hero_id = hero_id
	_icon_rect.texture = AssetCatalog.piece_texture(hero_id, true)
	_name_label.text = tr("HERO_" + str(hero_id).to_upper() + "_NAME")
	_level_label.text = tr("UI_HERO_LEVEL").format({"level": level})
	# Порог: следующий порог уровней; на макс. уровне — MAX_XP (5.1).
	var threshold := XpSystem.XP_THRESHOLDS[level] if level < XpSystem.XP_THRESHOLDS.size() else XpSystem.MAX_XP
	_xp_bar.setup(xp, threshold)
	for child in _abilities_box.get_children():
		child.queue_free()
	var abilities_db: Dictionary = ContentDB.abilities
	for ability_variant in abilities:
		var ability := StringName(str(ability_variant))
		var record: Dictionary = abilities_db.get(ability, {})
		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(24, 24)
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = AssetCatalog.texture_for(str(record.get("icon", "")), AbilityCard.kind_color(str(record.get("kind", ""))))
		icon.focus_mode = Control.FOCUS_ALL
		icon.mouse_filter = Control.MOUSE_FILTER_STOP
		icon.tooltip_text = ""
		icon.mouse_entered.connect(_show_tooltip.bind(icon, record))
		icon.mouse_exited.connect(_hide_tooltip)
		icon.focus_entered.connect(_show_tooltip.bind(icon, record))
		icon.focus_exited.connect(_hide_tooltip)
		_abilities_box.add_child(icon)


func _show_tooltip(icon: TextureRect, record: Dictionary) -> void:
	if _tooltip == null or record.is_empty():
		return
	var ability := StringName(str(record.get("id", "")))
	_tooltip.show_for(record, icon, str(_remaining.get(ability, "")))


func _hide_tooltip() -> void:
	if _tooltip != null:
		_tooltip.hide_tooltip()