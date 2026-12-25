# ui/components/ability_card.gd
# AbilityCard — карточка способности (Справочник 11.8, Справка; задача M6A).
# Открытая: иконка в полном цвете, название, тип, полное описание, бейдж
# «Открыто»; «Новое» — открыта, но ещё не просмотрена в Арсенале
# (ProfileService.new_abilities; бейдж снимается кликом или наведением —
# сигнал card_viewed). Закрытая: затемнена, иконка-силуэт, текст
# «Открывается подвигом: ...».
# PanelContainer (авторазмер по контенту) + ручной фокус/клик/Enter —
# клавиатурная навигация (Tab/стрелки/Enter, 11.2/11.8).
class_name AbilityCard
extends PanelContainer

signal card_clicked(card: AbilityCard)
signal locked_card_clicked(card: AbilityCard)
## Карточка просмотрена наведением (задержка 0,5 с) — Арсенал снимает бейдж
## «Новое» (11.8: бейдж активен, пока способность не просмотрена).
signal card_viewed(card: AbilityCard)

var ability_id := StringName()
var hero_id := StringName()
var unlocked := false
var is_new := false

var _record: Dictionary = {}
var _locked_text := ""
## Текст бейджа «Новое!» (черновик 11.5 — с восклицательным знаком; Арсенал
## оставляет «Новое» UI_ARSENAL_BADGE_NEW).
var _new_badge_text := ""
var _hovered := false
var _view_timer: Timer
var _icon_rect: TextureRect
var _name_label: Label
var _type_label: Label
var _kind_icon: TextureRect
var _desc_label: Label
var _locked_label: Label
var _badge_label: Label


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	box.add_child(header)
	_icon_rect = TextureRect.new()
	_icon_rect.custom_minimum_size = Vector2(32, 32)
	_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(_icon_rect)
	var name_box := VBoxContainer.new()
	name_box.add_theme_constant_override("separation", 2)
	name_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(name_box)
	_name_label = Label.new()
	_name_label.add_theme_font_override("font", UiTheme.title_font())
	_name_label.add_theme_font_size_override("font_size", 18)
	_name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_box.add_child(_name_label)
	# M7 (12.2): иконка типа (ромб/круг/«!» — форма != цвет, 11.6) рядом с
	# названием типа; file-first (AssetCatalog.kind_icon_path), фолбэк —
	# цветной плейсхолдер цвета типа.
	var type_row := HBoxContainer.new()
	type_row.add_theme_constant_override("separation", 4)
	name_box.add_child(type_row)
	_kind_icon = TextureRect.new()
	_kind_icon.custom_minimum_size = Vector2(14, 14)
	_kind_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_kind_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_kind_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	type_row.add_child(_kind_icon)
	_type_label = Label.new()
	_type_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	type_row.add_child(_type_label)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	_badge_label = Label.new()
	_badge_label.visible = false
	header.add_child(_badge_label)
	_desc_label = UiFactory.label("")
	_desc_label.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	_desc_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_desc_label)
	_locked_label = UiFactory.label("")
	_locked_label.add_theme_color_override("font_color", UiTheme.PURPLE.lightened(0.15))
	_locked_label.visible = false
	_locked_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_locked_label)
	focus_entered.connect(_update_style)
	focus_exited.connect(_update_style)
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	# Задержка «просмотра» наведением (card_viewed): короткий проход мышью
	# над карточкой бейдж не снимает.
	_view_timer = Timer.new()
	_view_timer.wait_time = 0.5
	_view_timer.one_shot = true
	_view_timer.timeout.connect(_on_view_timeout)
	add_child(_view_timer)


## Заполнение карточки. record — запись abilities.json (id/name_key/desc_key/
## kind/icon/params); locked_text — текст для закрытой карты (Арсенал:
## «Открывается подвигом: ...» + условие; Справка: «закрыта»).
func setup(record: Dictionary, p_hero: StringName, p_unlocked: bool, p_is_new: bool = false, p_locked_text: String = "") -> void:
	_record = record
	hero_id = p_hero
	unlocked = p_unlocked
	is_new = p_is_new
	ability_id = StringName(str(record.get("id", "")))
	_locked_text = p_locked_text
	_refresh()


func _refresh() -> void:
	var kind := str(_record.get("kind", ""))
	var kind_color := kind_color(kind)
	_name_label.text = tr(str(_record.get("name_key", "")))
	_type_label.text = _type_text(kind)
	_type_label.add_theme_color_override("font_color", kind_color)
	# M7 (12.2): иконка типа (file-first; нет файла — цветной плейсхолдер).
	_kind_icon.texture = AssetCatalog.texture_for(AssetCatalog.kind_icon_path(kind), kind_color)
	var params: Variant = _record.get("params", {})
	if not (params is Dictionary):
		params = {}
	_desc_label.text = AbilityText.format_description(str(_record.get("desc_key", "")), params as Dictionary)
	_icon_rect.texture = AssetCatalog.texture_for(str(_record.get("icon", "")), kind_color)
	# Закрытая карта: силуэт иконки (11.8).
	_icon_rect.modulate = Color(0.35, 0.32, 0.4) if not unlocked else Color.WHITE
	_locked_label.text = _locked_text
	_locked_label.visible = not unlocked and not _locked_text.is_empty()
	_refresh_badge()
	_update_style()


func _refresh_badge() -> void:
	if not unlocked:
		_badge_label.visible = false
		return
	_badge_label.visible = true
	if is_new:
		# Черновик (11.5) показывает «Новое!» — текст передаётся сценой.
		_badge_label.text = _new_badge_text if not _new_badge_text.is_empty() else tr("UI_ARSENAL_BADGE_NEW")
		_badge_label.add_theme_stylebox_override("normal", _badge_style(UiTheme.PURPLE))
	else:
		_badge_label.text = tr("UI_ARSENAL_BADGE_OPEN")
		_badge_label.add_theme_stylebox_override("normal", _badge_style(UiTheme.GOLD))
	_badge_label.add_theme_color_override("font_color", UiTheme.BLACK_PIECE_SHADE)


## Компактный стиль бейджа (мелкие поля — в отличие от panel_style).
static func _badge_style(bg: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = bg.lightened(0.2)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 2.0
	style.content_margin_bottom = 2.0
	return style


## Состояния панели: фокус (золотая рамка) > наведение > обычное/закрытое.
func _update_style() -> void:
	if has_focus():
		add_theme_stylebox_override("panel", UiTheme.panel_style(UiTheme.PANEL, UiTheme.GOLD, 6, 2))
	elif _hovered:
		add_theme_stylebox_override("panel", UiTheme.panel_style(UiTheme.PANEL.lightened(0.06), UiTheme.GOLD.lightened(0.15), 6, 1))
	else:
		add_theme_stylebox_override("panel", UiTheme.card_style(unlocked))


func _on_mouse_entered() -> void:
	_hovered = true
	_update_style()
	UiFactory.play_ui_sound("ui_hover")
	# Бейдж «Новое»: наведение с задержкой = просмотр (защита от случайного
	# снятия при проходе мышью).
	if unlocked and is_new:
		_view_timer.start()


func _on_mouse_exited() -> void:
	_hovered = false
	_update_style()
	_view_timer.stop()


func _on_view_timeout() -> void:
	if is_new:
		card_viewed.emit(self)


## Живое обновление бейджа «Новое» без пересборки карточки (Арсенал: сигнал
## ProfileService.ability_seen).
func set_new(value: bool) -> void:
	is_new = value
	_view_timer.stop()
	_refresh_badge()


## Текст бейджа для новых способностей (вызывать ДО/ПОСЛЕ setup; черновик M6C).
func set_new_label(text: String) -> void:
	_new_badge_text = text
	_refresh_badge()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_emit_clicked()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER or event.keycode == KEY_SPACE:
			_emit_clicked()


func _emit_clicked() -> void:
	UiFactory.play_ui_sound("ui_click")
	if unlocked:
		card_clicked.emit(self)
	else:
		locked_card_clicked.emit(self)


static func kind_color(kind: String) -> Color:
	match kind:
		"active":
			return UiTheme.PURPLE
		"passive":
			return UiTheme.SUCCESS
		"trigger":
			return UiTheme.GOLD
	return UiTheme.TEXT_DIM


func _type_text(kind: String) -> String:
	match kind:
		"active":
			return tr("UI_TYPE_ACTIVE")
		"passive":
			return tr("UI_TYPE_PASSIVE")
		"trigger":
			return tr("UI_TYPE_TRIGGER")
	return ""