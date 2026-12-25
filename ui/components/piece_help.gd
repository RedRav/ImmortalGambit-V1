# ui/components/piece_help.gd
# PieceHelp — справка по фигуре в бою (SPECIFICATION.md 11.2 «Справка по
# фигуре»; фокус + F1). M7 фикс ручной проверки: эмиссии BoardInputController
# в сцене боя НЕ были подключены (работали только в tools/board_preview) —
# игрок не видел способностей и остатков фигур на доске, израсходованные
# способности выглядели «сломанными».
# Решение человека (доработка фикса): показ панели — по ПКМ/F1; НАВЕДЕНИЕ
# панель НЕ показывает (постоянно всплывающая панель при наведении шумит).
# Панель: иконка фигуры + имя (+клетка) + ВСЕ способности фигуры (иконка +
# название + остаток использований). В отличие от AbilityTooltip (одна
# способность) — панель целиком о фигуре. Данные приходят извне
# (GameState + PieceState +abilities.json) — панель ничего не хранит.
# Тултип с полным описанием: иконки способностей focusable, наведение/фокус
# строки показывает AbilityTooltip (11.6).
class_name PieceHelp
extends PanelContainer

const WIDTH := 320.0

const C := preload("res://core/rules/constants.gd")

var _header_icon: TextureRect
var _header_label: Label
var _abilities_box: VBoxContainer
var _tooltip: AbilityTooltip


func _init() -> void:
	custom_minimum_size = Vector2(WIDTH, 0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", UiTheme.panel_style(UiTheme.PANEL, UiTheme.GOLD, 6, 2))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	box.add_child(header)
	_header_icon = TextureRect.new()
	_header_icon.custom_minimum_size = Vector2(32, 32)
	_header_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_header_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_header_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(_header_icon)
	_header_label = UiFactory.label("")
	# autowrap OFF: лейбл в HBox БЕЗ EXPAND_FILL сжимается до минимальной
	# ширины — WORD_SMART рвёт текст по одной букве в строку (столбик; грабли
	# задокументированы в battle.gd/map.gd — M7 фикс 2: вертикальный текст).
	_header_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_header_label.add_theme_font_override("font", UiTheme.title_font())
	_header_label.add_theme_font_size_override("font_size", 17)
	_header_label.add_theme_color_override("font_color", UiTheme.GOLD)
	_header_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(_header_label)
	_abilities_box = VBoxContainer.new()
	_abilities_box.add_theme_constant_override("separation", 4)
	box.add_child(_abilities_box)
	visible = false
	z_index = 40


## Строки способностей панели (ЧИСТАЯ функция — unit-тесты): в порядке
## piece.abilities; способности, отсутствующие в abilities.json, пропускаются.
## Строка: {ability, record, remaining_text}. Остаток использований —
## per_piece (ленивый счётчик ФИГУРЫ: нет записи = 1) и per_side (СТРОГИЙ
## счётчик стороны: нет записи = 0); прочие scope — "" (строка скрыта).
## Формат остатка — ключ UI_USES_SIDE (тот же, что у карточек героев).
static func build_rows(state: GameState, piece: PieceState, abilities_db: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if state == null or piece == null:
		return rows
	for ability: StringName in piece.abilities:
		var record: Dictionary = abilities_db.get(ability, {})
		if record.is_empty():
			continue
		var remaining_text := ""
		var scope := AbilitySystem.get_scope(ability)
		if scope == &"per_piece":
			var counters: Dictionary = state.usage.get(piece.uid, {})
			var left := 1 if not counters.has(ability) else int(counters[ability])
			remaining_text = _uses_text(left)
		elif scope == &"per_side":
			var side_counters: Dictionary = state.side_usage.get(piece.color, {})
			remaining_text = _uses_text(int(side_counters.get(ability, 0)))
		rows.append({"ability": ability, "record": record, "remaining_text": remaining_text})
	return rows


static func _uses_text(n: int) -> String:
	return TranslationServer.translate("UI_USES_SIDE").format({"n": n})


## Заполнить и показать панель в глобальной позиции `at` (удержание в окне).
## tooltip — опционально: полное описание способности по наведению на строку.
func show_for(piece: PieceState, state: GameState, abilities_db: Dictionary, at: Vector2, tooltip: AbilityTooltip = null) -> void:
	_tooltip = tooltip
	_fill(piece, state, abilities_db)
	visible = true
	_reposition(at)


## Обновить содержимое уже показанной панели (закреплённая панель после
## ходов: позиция сохраняется, остатки использований пересчитываются).
func refresh(piece: PieceState, state: GameState, abilities_db: Dictionary) -> void:
	if not visible:
		return
	_fill(piece, state, abilities_db)


func hide_help() -> void:
	visible = false


func _fill(piece: PieceState, state: GameState, abilities_db: Dictionary) -> void:
	_header_icon.texture = AssetCatalog.piece_texture(piece.type, piece.color == C.WHITE)
	_header_label.text = tr("HERO_" + str(piece.type).to_upper() + "_NAME") + " · " + _square_name(piece.square)
	for child in _abilities_box.get_children():
		child.queue_free()
	var rows := build_rows(state, piece, abilities_db)
	if rows.is_empty():
		var none := UiFactory.label(tr("UI_ENEMY_NO_ABILITIES"))
		none.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
		_abilities_box.add_child(none)
		return
	for row: Dictionary in rows:
		var record: Dictionary = row["record"]
		var remaining_text := str(row["remaining_text"])
		var row_box := HBoxContainer.new()
		row_box.add_theme_constant_override("separation", 8)
		_abilities_box.add_child(row_box)
		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(24, 24)
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = AssetCatalog.texture_for(str(record.get("icon", "")), AbilityCard.kind_color(str(record.get("kind", ""))))
		icon.focus_mode = Control.FOCUS_ALL
		icon.mouse_filter = Control.MOUSE_FILTER_STOP
		row_box.add_child(icon)
		var name_label := UiFactory.label(tr(str(record.get("name_key", ""))))
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# autowrap OFF — строка способностей в одну строку (столбик-грабли,
		# см. _header_label); панель сама расширяется по содержимому.
		name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row_box.add_child(name_label)
		if not remaining_text.is_empty():
			var uses_label := UiFactory.label(remaining_text)
			uses_label.autowrap_mode = TextServer.AUTOWRAP_OFF
			uses_label.add_theme_color_override("font_color", UiTheme.PURPLE)
			uses_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row_box.add_child(uses_label)
		var ability_record := record
		var ability_remaining := remaining_text
		icon.mouse_entered.connect(func(): _show_row_tooltip(icon, ability_record, ability_remaining))
		icon.mouse_exited.connect(_hide_row_tooltip)
		icon.focus_entered.connect(func(): _show_row_tooltip(icon, ability_record, ability_remaining))
		icon.focus_exited.connect(_hide_row_tooltip)


func _show_row_tooltip(icon: TextureRect, record: Dictionary, remaining_text: String) -> void:
	if _tooltip != null and not record.is_empty():
		_tooltip.show_for(record, icon, remaining_text)


func _hide_row_tooltip() -> void:
	if _tooltip != null:
		_tooltip.hide_tooltip()


## Имя клетки (a1..h8) для заголовка (буквы/цифры — не переводимые тексты).
static func _square_name(square: int) -> String:
	if square < 0 or square >= 64:
		return ""
	return String.chr(97 + C.file_of(square)) + str(C.rank_of(square) + 1)


## Позиция `at` с удержанием в границах окна (1280x720); вне дерева — как есть.
## is_inside_tree (НЕ get_tree()==null): в 4.8 get_tree() вне дерева печатает
## «Parameter data.tree is null» (шум в headless-тестах).
func _reposition(at: Vector2) -> void:
	if not is_inside_tree():
		position = at
		return
	await get_tree().process_frame
	if not visible:
		return
	var viewport_size := get_viewport_rect().size
	var pos := at
	if viewport_size.x > 0.0:
		if pos.x + size.x > viewport_size.x - 8.0:
			pos.x = viewport_size.x - 8.0 - size.x
		pos.x = maxf(pos.x, 8.0)
	if viewport_size.y > 0.0:
		if pos.y + size.y > viewport_size.y - 8.0:
			pos.y = viewport_size.y - 8.0 - size.y
		pos.y = maxf(pos.y, 8.0)
	global_position = pos