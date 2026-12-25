# scenes/map.gd
# Map — экран карты забега (SPECIFICATION.md, 10.1–10.5, 11.1; задача M6B).
# Вертикальная карта снизу вверх: 6 этажей [1,3,4,4,3,1], узлы и рёбра из
# RunState (пройденные/текущий/доступные/будущие; обычный/элита/босс; линии-
# соединения; маркер текущей позиции; цвет — не единственный носитель, 11.6:
# форма/размер/галочка/черепа/корона). Панель героев (6 HeroCard: уровень,
# XP, иконки способностей, тултипы), показ seed, «В меню» с подтверждением
# (забег сохраняется). Клик по доступному узлу -> брифинг боя (узел НЕ
# отмечается до «В бой» — enter_node вызывает battle). Невалидный run.json ->
# сообщение -> меню.
extends Control

var _run: RunState = null
var _canvas: MapCanvas = null
var _canvas_box: HBoxContainer = null
var _heroes_box: VBoxContainer = null
var _tooltip: AbilityTooltip = null
var _continue_button: Button = null
var _exit_dialog: AcceptDialog = null


func _ready() -> void:
	add_child(UiFactory.background())
	_tooltip = AbilityTooltip.new()
	add_child(_tooltip)
	_run = SaveService.load_run()
	if _run == null:
		_show_load_error()
		return
	if _run.finished:
		_build_finished()
		return
	_build_ui()


## Невалидный/отсутствующий run.json (14.3): сообщение + возврат в меню.
func _show_load_error() -> void:
	var dialog := AcceptDialog.new()
	dialog.title = tr("UI_MAP_LOAD_ERROR_TITLE")
	dialog.dialog_text = tr("UI_MAP_LOAD_ERROR_TEXT")
	dialog.ok_button_text = tr("UI_OK")
	add_child(dialog)
	dialog.confirmed.connect(func(): App.goto_scene("main_menu"))
	dialog.canceled.connect(func(): App.goto_scene("main_menu"))
	dialog.close_requested.connect(func(): App.goto_scene("main_menu"))
	dialog.popup_centered.call_deferred()


## Завершённый забег (победа/поражение): итоги — M6C (run_result); здесь
## только констатация + «В меню» (без подтверждения — забег уже сохранён).
func _build_finished() -> void:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	center.add_child(box)
	var label := UiFactory.label(tr("UI_MAP_RUN_OVER"))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(label)
	var menu_button := UiFactory.button(tr("UI_TO_MENU"))
	menu_button.pressed.connect(func(): App.goto_scene("main_menu"))
	box.add_child(menu_button)


func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	margin.add_child(box)
	# Верхняя строка: заголовок, seed, «Продолжить бой» (если есть текущий
	# узел), «В меню» (с подтверждением — забег сохраняется).
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	box.add_child(top)
	var title := UiFactory.label(tr("UI_MAP_TITLE"))
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.add_theme_font_override("font", UiTheme.title_font())
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", UiTheme.GOLD)
	top.add_child(title)
	var seed_label := UiFactory.label(tr("UI_MAP_SEED").format({"seed": _run.seed_value}))
	# В HBoxContainer лейбл без EXPAND получает МИНИМАЛЬНУЮ ширину; с autowrap
	# это ~1 символ -> текст столбиком и взрыв высоты строки. Только OFF здесь.
	seed_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	seed_label.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	seed_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(seed_label)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	_continue_button = UiFactory.button(tr("UI_MAP_CONTINUE"))
	_continue_button.visible = _run.current_node_id != ""
	_continue_button.pressed.connect(func(): App.goto_scene("battle", {"resume": true}))
	top.add_child(_continue_button)
	var menu_button := UiFactory.button(tr("UI_TO_MENU"))
	menu_button.pressed.connect(_on_exit_pressed)
	top.add_child(menu_button)
	# Тело: карта слева, панель героев справа.
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 24)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(body)
	_canvas = MapCanvas.new()
	_canvas.setup(_run)
	_canvas.node_activated.connect(_on_node_activated)
	body.add_child(_canvas)
	_canvas_box = body
	var heroes_panel := UiFactory.panel()
	body.add_child(heroes_panel)
	# Прокрутка: 6 карточек (~620 px) не помещаются в 720p-окно рядом
	# с холстом 540 px — вертикальный ScrollContainer (горизонталь выключена).
	var heroes_scroll := ScrollContainer.new()
	heroes_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	heroes_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	heroes_panel.add_child(heroes_scroll)
	var heroes_box := VBoxContainer.new()
	heroes_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heroes_box.add_theme_constant_override("separation", 8)
	heroes_scroll.add_child(heroes_box)
	var heroes_title := UiFactory.label(tr("UI_MAP_HEROES"))
	heroes_title.add_theme_color_override("font_color", UiTheme.GOLD)
	heroes_box.add_child(heroes_title)
	_heroes_box = heroes_box
	_rebuild_heroes()
	# Подтверждение выхода (забег сохраняется, 11.1). ConfirmationDialog —
	# две кнопки (AcceptDialog не имеет cancel_button_text).
	_exit_dialog = ConfirmationDialog.new()
	_exit_dialog.title = tr("UI_MAP_EXIT_TITLE")
	_exit_dialog.dialog_text = tr("UI_MAP_EXIT_TEXT")
	_exit_dialog.ok_button_text = tr("UI_OK")
	_exit_dialog.cancel_button_text = tr("UI_CANCEL")
	_exit_dialog.confirmed.connect(_on_exit_confirmed)
	add_child(_exit_dialog)
	var hint := UiFactory.label(tr("UI_MAP_HINT"))
	hint.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	box.add_child(hint)


## Панель героев (11.3: уровень, XP, иконки способностей, тултипы) — из
## RunState.heroes; остаток использований на карте не показан (нет стадии).
func _rebuild_heroes() -> void:
	for child in _heroes_box.get_children():
		if child is HeroCard:
			child.queue_free()
	for hero: StringName in XpSystem.HERO_ORDER:
		var hero_data: Dictionary = _run.heroes.get(hero, {"xp": 0, "level": 1, "abilities": []})
		var card := HeroCard.new()
		card.custom_minimum_size = Vector2(420, 0)
		card.setup(hero, int(hero_data.get("xp", 0)), int(hero_data.get("level", 1)), hero_data.get("abilities", []), _tooltip)
		_heroes_box.add_child(card)


func _on_node_activated(node_id: String) -> void:
	if _run == null:
		return
	if node_id == _run.current_node_id:
		App.goto_scene("battle", {"resume": true})
	else:
		App.goto_scene("battle", {"node_id": node_id})


func _on_exit_pressed() -> void:
	_exit_dialog.popup_centered()


func _on_exit_confirmed() -> void:
	SaveService.save_run(_run)
	App.goto_scene("main_menu")


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var keycode := (event as InputEventKey).keycode
	# Отладка (14.4): F8 — перегенерировать карту с тем же seed.
	if keycode == KEY_F8 and OS.is_debug_build() and _run != null and not _run.finished:
		_debug_regenerate_map()
		return
	if _run == null or (_exit_dialog != null and _exit_dialog.visible):
		return
	if keycode == KEY_ESCAPE:
		_on_exit_pressed()


## Отладка (14.4, F8): перегенерировать карту с тем же seed — узлы/рёбра/
## назначения сбрасываются (hero-прогресс забега сохраняется).
func _debug_regenerate_map() -> void:
	var fresh := RunState.new_run(_run.seed_value)
	_run.map = fresh.map
	_run.nodes = fresh.nodes
	_run.encounter_assignments = fresh.encounter_assignments
	_run.current_node_id = ""
	_run.visited_path.clear()
	_run.battle_snapshot = {}
	SaveService.save_run(_run)
	if _canvas != null:
		_canvas.queue_free()
	_canvas = MapCanvas.new()
	_canvas.setup(_run)
	_canvas.node_activated.connect(_on_node_activated)
	_canvas_box.add_child(_canvas)
	if _continue_button != null:
		_continue_button.visible = false
	print("Debug F8: карта перегенерирована (seed %d)" % _run.seed_value)


# ============================================================================
# MapCanvas — отрисовка и ввод карты (внутренний класс: только представление)
# ============================================================================

## Холст карты: рёбра + узлы + номера этажей + фокус клавиатуры. Клики и
## Tab/стрелки/Enter — доступные узлы (10.4: frontir; «назад нельзя»).
class MapCanvas extends Control:
	signal node_activated(node_id: String)

	## Фиксированный размер холста (вписывается в 720px под верхнюю строку
	## и подсказку); MapCanvas не растягивается родителем (дефолтные flags).
	const SIZE := Vector2(440, 540)
	const FLOOR_COUNT := 6

	var _run: RunState = null
	var _focus_id := ""
	var _floor_labels: Array[Label] = []

	func _init() -> void:
		custom_minimum_size = SIZE
		focus_mode = Control.FOCUS_ALL
		mouse_filter = Control.MOUSE_FILTER_STOP

	func setup(run: RunState) -> void:
		_run = run
		_focus_id = ""
		_rebuild_floor_labels()
		queue_redraw()

	## Позиция узла (ЧИСТАЯ, детерминированная): этаж — строка снизу вверх,
	## узел — по индексу с центрировкой ряда (10.1: этажи [1,3,4,4,3,1]).
	static func node_position(floor_index: int, index: int, count: int, area: Vector2) -> Vector2:
		var floor_h := area.y / float(FLOOR_COUNT)
		var y := area.y - (float(floor_index) + 0.5) * floor_h
		var spacing := minf(100.0, (area.x - 80.0) / maxf(float(count - 1), 1.0))
		var x := area.x * 0.5 + (float(index) - float(count - 1) * 0.5) * spacing
		return Vector2(x, y)

	static func node_radius(tier: String) -> float:
		match tier:
			"boss":
				return 23.0
			"elite":
				return 17.0
			_:
				return 13.0

	# Центр узла — от константы SIZE (детерминированно, независимо от факта
	# раскладки; холст не растягивается — см. комментарий к SIZE).
	func _node_center(node: Dictionary) -> Vector2:
		var floor_index := int(node.get("floor", 0))
		var count: int = MapGenerator.FLOOR_SIZES[floor_index] if floor_index < MapGenerator.FLOOR_SIZES.size() else 1
		return node_position(floor_index, int(node.get("index", 0)), count, SIZE)

	func _rebuild_floor_labels() -> void:
		for label in _floor_labels:
			label.queue_free()
		_floor_labels.clear()
		var floor_h := SIZE.y / float(FLOOR_COUNT)
		for floor_index in FLOOR_COUNT:
			var label := Label.new()
			label.text = str(floor_index + 1)
			label.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
			label.add_theme_font_size_override("font_size", 14)
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			label.position = Vector2(6.0, SIZE.y - (float(floor_index) + 0.5) * floor_h - 9.0)
			add_child(label)
			_floor_labels.append(label)

	func _draw() -> void:
		if _run == null:
			return
		_draw_background()
		_draw_edges()
		for node_id in _run.nodes.keys():
			_draw_node(_run.nodes[node_id])
		_draw_focus()

	## M7 (12.2): фон карты — тёмное дерево (file-first); нет файла — плоский
	## цвет (прежний вид).
	func _draw_background() -> void:
		var tex := AssetCatalog.map_background_texture()
		if tex != null:
			draw_texture_rect(tex, Rect2(Vector2.ZERO, SIZE), false, Color.WHITE)
		else:
			draw_rect(Rect2(Vector2.ZERO, SIZE), Color("#241c2b"))

	func _draw_edges() -> void:
		for node_id in _run.nodes.keys():
			var node: Dictionary = _run.nodes[node_id]
			var from_center := _node_center(node)
			var state := str(node.get("state", RunState.NODE_UNVISITED))
			var bright := state == RunState.NODE_VISITED or state == RunState.NODE_CURRENT
			for next_variant in node.get("next", []):
				var next_node: Dictionary = _run.nodes.get(str(next_variant), {})
				if next_node.is_empty():
					continue
				draw_line(from_center, _node_center(next_node), Color(0.9, 0.72, 0.3, 0.45) if bright else Color(1, 1, 1, 0.1), 3.0)

	func _draw_node(node: Dictionary) -> void:
		var center := _node_center(node)
		var tier := str(node.get("tier", "normal"))
		var radius := node_radius(tier)
		var state := str(node.get("state", RunState.NODE_UNVISITED))
		var fill := Color(0.2, 0.17, 0.26)
		var border := Color(1, 1, 1, 0.12)
		var border_width := 2.0
		match state:
			RunState.NODE_AVAILABLE:
				fill = Color(0.45, 0.36, 0.18) if tier != "boss" else Color(0.32, 0.3, 0.33)
				border = UiTheme.GOLD if tier != "boss" else UiTheme.BOSS_ACCENT
				border_width = 3.0
			RunState.NODE_CURRENT:
				fill = Color(0.62, 0.48, 0.2) if tier != "boss" else Color(0.45, 0.35, 0.28)
				border = UiTheme.TEXT
				border_width = 2.0
			RunState.NODE_VISITED:
				fill = Color(0.16, 0.13, 0.2)
				border = UiTheme.TEXT_DIM
				border_width = 2.0
		# M7 (12.2): медальон-спрайт узла по состоянию (file-first); нет
		# файла — прежний круг. Декор (череп/корона/галочка/маркер) — поверх.
		var node_tex := AssetCatalog.map_node_texture(state)
		if node_tex != null:
			var diameter := radius * 2.0 + 8.0
			draw_texture_rect(node_tex, Rect2(center - Vector2(diameter, diameter) * 0.5, Vector2(diameter, diameter)), false, Color.WHITE)
		else:
			draw_circle(center, radius, fill)
			draw_circle(center, radius, border, false, border_width)
		# Тип узла — форма/размер/иконка (11.6: цвет не единственный носитель).
		if tier == "elite":
			_draw_skull_eyes(center, radius)
		if tier == "boss":
			_draw_crown(center, radius)
		if state == RunState.NODE_VISITED:
			_draw_checkmark(center, border)
		if state == RunState.NODE_CURRENT:
			# Маркер текущей позиции: треугольник над узлом.
			draw_colored_polygon(PackedVector2Array([
				center + Vector2(0, -radius - 5),
				center + Vector2(-6, -radius - 13),
				center + Vector2(6, -radius - 13),
			]), UiTheme.GOLD)

	func _draw_skull_eyes(center: Vector2, radius: float) -> void:
		var eye := Color(0.08, 0.06, 0.1, 0.9)
		draw_rect(Rect2(center + Vector2(-radius * 0.45, -radius * 0.25), Vector2(4, 5)), eye)
		draw_rect(Rect2(center + Vector2(radius * 0.45 - 4, -radius * 0.25), Vector2(4, 5)), eye)

	func _draw_crown(center: Vector2, radius: float) -> void:
		var color := UiTheme.BOSS_ACCENT
		var base_y := center.y - radius - 2.0
		for offset: float in [-8.0, 0.0, 8.0]:
			draw_colored_polygon(PackedVector2Array([
				center + Vector2(offset, base_y - 9.0),
				center + Vector2(offset - 4, base_y),
				center + Vector2(offset + 4, base_y),
			]), color)

	func _draw_checkmark(center: Vector2, color: Color) -> void:
		draw_polyline(PackedVector2Array([
			center + Vector2(-5, 0),
			center + Vector2(-1, 4),
			center + Vector2(6, -5),
		]), color, 2.5, true)

	func _draw_focus() -> void:
		if _focus_id.is_empty() or not _run.nodes.has(_focus_id):
			return
		var center := _node_center(_run.nodes[_focus_id])
		var radius := node_radius(str(_run.nodes[_focus_id].get("tier", "normal")))
		draw_circle(center, radius + 6.0, UiTheme.PURPLE, false, 2.0)

	func _gui_input(event: InputEvent) -> void:
		if _run == null:
			return
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			grab_focus()
			var node_id := _node_at(event.position)
			if node_id != "":
				node_activated.emit(node_id)
		elif event is InputEventKey and event.pressed and not event.echo:
			_on_key((event as InputEventKey).keycode)

	func _node_at(pos: Vector2) -> String:
		for node_id in _run.nodes.keys():
			var node: Dictionary = _run.nodes[node_id]
			var state := str(node.get("state", RunState.NODE_UNVISITED))
			if state != RunState.NODE_AVAILABLE and state != RunState.NODE_CURRENT:
				continue
			var radius := node_radius(str(node.get("tier", "normal")))
			if _node_center(node).distance_to(pos) <= radius + 6.0:
				return str(node_id)
		return ""

	func _on_key(keycode: Key) -> void:
		match keycode:
			KEY_TAB, KEY_DOWN, KEY_RIGHT:
				_cycle_focus(1)
			KEY_UP, KEY_LEFT:
				_cycle_focus(-1)
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				if not _focus_id.is_empty():
					node_activated.emit(_focus_id)

	func _cycle_focus(direction: int) -> void:
		var available := _run.get_available_nodes()
		if available.is_empty():
			return
		var index := available.find(_focus_id)
		var next: String
		if index == -1:
			next = available[0]
		else:
			next = available[wrapi(index + direction, 0, available.size())]
		_focus_id = next
		queue_redraw()