# presentation/board_view.gd
# BoardView — представление доски (SPECIFICATION.md, 11.3; задача M6B).
# Компоновка: клетка 80×80, доска 8×80 = 640 px (угол сцены задаёт сцена:
# 11.3 — (40, 40)); координаты a–h снизу / 1–8 слева (скрываются настройкой
# «показ координат», 11.1); светлые #EADFC8 / тёмные #8A6A52 (UiTheme).
#
# СЛОИ (снизу): _draw() — клетки, след последнего хода, маркеры ходов, рамки
# (выбор/наведение/фокус/шах/вспышка), пипсы рисует PieceView; поверх —
# PieceView (фигуры). ТОЛЬКО представление: правил нет, состояние приходит
# через render(state) / set_move_highlights(moves); ввод — BoardInputController.
#
# ЧИСТЫЕ ФУНКЦИИ (предмет тестов test_ui_smoke): square_to_pos /
# square_to_rect / pos_to_square (пиксельный hit-test) / marker_rank
# (приоритет маркеров: обмен > спец > взятие > обычный).
class_name BoardView
extends Control

const C := preload("res://core/rules/constants.gd")

## Размер клетки и доски (11.3/12.1).
const CELL := 80
const BOARD_PX := 640

## Кэши маркеров: кольцо взятия (текстура, modulate при отрисовке).
static var _ring_texture: Texture2D = null

var _state: GameState = null
var _pieces: Dictionary = {}
var _highlights: Dictionary = {}
var _selected_square := -1
var _hover_square := -1
var _focus_square := -1
var _flash_square := -1
var _check_square := -1
var _last_move_squares: Array[int] = []
var _coord_labels: Array[Label] = []
var _flash_timer: Timer


func _init() -> void:
	custom_minimum_size = Vector2(BOARD_PX, BOARD_PX)
	size = Vector2(BOARD_PX, BOARD_PX)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash_timer = Timer.new()
	_flash_timer.wait_time = 0.15
	_flash_timer.one_shot = true
	_flash_timer.timeout.connect(_on_flash_timeout)
	add_child(_flash_timer)
	_build_coord_labels()


## Метки координат (11.3): буквы a–h в правых нижних углах нижнего ряда,
## цифры 1–8 в левых верхних углах левого столбца; COORD_COLOR, 13 px.
func _build_coord_labels() -> void:
	for f in 8:
		var label := Label.new()
		label.text = String.chr(97 + f)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_color_override("font_color", UiTheme.COORD_COLOR)
		label.add_theme_font_size_override("font_size", 13)
		add_child(label)
		_coord_labels.append(label)
	for r in 8:
		var label := Label.new()
		label.text = str(r + 1)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_color_override("font_color", UiTheme.COORD_COLOR)
		label.add_theme_font_size_override("font_size", 13)
		add_child(label)
		_coord_labels.append(label)
	_refresh_coord_labels()


func _refresh_coord_labels() -> void:
	var visible_flag := _show_coordinates()
	for f in 8:
		var pos := square_to_pos(C.square(f, 0))
		_coord_labels[f].position = pos + Vector2(CELL - 16.0, CELL - 20.0)
		_coord_labels[f].visible = visible_flag
	for r in 8:
		var pos := square_to_pos(C.square(0, r))
		_coord_labels[8 + r].position = pos + Vector2(5.0, 3.0)
		_coord_labels[8 + r].visible = visible_flag


## Настройка «показ координат» (11.1/11.3); вне дерева — по умолчанию видно.
func _show_coordinates() -> bool:
	var loop := Engine.get_main_loop()
	if loop is SceneTree:
		var settings: Node = (loop as SceneTree).root.get_node_or_null("Settings")
		if settings != null:
			return bool(settings.get_setting(Settings.KEY_SHOW_COORDINATES))
	return true


# ============================================================================
# Чистые функции координат (11.3: индекс 0 = a1 … 63 = h8; экран: y вниз,
# начало (0, 0) = a8). Тестируются в test_ui_smoke.
# ============================================================================

## Верхний левый угол клетки в локальных координатах доски; вне доски —
## (-CELL, -CELL) (гарантированно за пределами, без исключений).
static func square_to_pos(square: int) -> Vector2:
	if square < 0 or square >= 64:
		return Vector2(-CELL, -CELL)
	return Vector2(C.file_of(square) * CELL, (7 - C.rank_of(square)) * CELL)


## Прямоугольник клетки (для hit-test и отрисовки рамок).
static func square_to_rect(square: int) -> Rect2:
	return Rect2(square_to_pos(square), Vector2(CELL, CELL))


## Пиксельный hit-test: позиция -> индекс клетки; вне доски -> -1.
static func pos_to_square(pos: Vector2) -> int:
	if pos.x < 0.0 or pos.y < 0.0 or pos.x >= BOARD_PX or pos.y >= BOARD_PX:
		return -1
	var file := int(pos.x / CELL)
	var rank := 7 - int(pos.y / CELL)
	if file < 0 or file >= 8 or rank < 0 or rank >= 8:
		return -1
	return C.square(file, rank)


## Приоритет маркера цели (11.3/11.6: форма != цвет): обмен > спец >
## взятие > обычный. Для слияний нескольких ходов в одну клетку.
static func marker_rank(kind: StringName) -> int:
	match kind:
		&"swap":
			return 3
		&"special":
			return 2
		&"capture":
			return 1
		_:
			return 0


## Вид маркера хода: обмен / спецход (способность) / взятие / обычный.
static func marker_kind(move: Move) -> StringName:
	if bool(move.flags.get("swap", false)):
		return &"swap"
	if move.ability_id != &"":
		return &"special"
	if bool(move.flags.get("capture", false)):
		return &"capture"
	return &"normal"


# ============================================================================
# Состояние и отрисовка
# ============================================================================

func state() -> GameState:
	return _state


## Полная перерисовка: фигуры из state (живые, по board[]), след последнего
## хода, шах короля противной стороны. Маркеры ходов — отдельно
## (set_move_highlights): контроллер управляет ими сам.
func render(state: GameState) -> void:
	_state = state
	for uid in _pieces.keys():
		var view: PieceView = _pieces[uid]
		if is_instance_valid(view):
			view.queue_free()
	_pieces.clear()
	if _state != null:
		for square in 64:
			var uid := _state.board[square]
			if uid == C.EMPTY:
				continue
			var piece: PieceState = _state.pieces.get(uid)
			if piece == null or not piece.alive:
				continue
			var view := PieceView.new()
			add_child(view)
			view.setup(piece, _state, AssetCatalog.piece_texture(piece.type, piece.color == C.WHITE), square_to_pos(square))
			_pieces[uid] = view
	_last_move_squares.clear()
	if _state != null and _state.last_move != null:
		_last_move_squares = [_state.last_move.from, _state.last_move.to]
	_refresh_check()
	_refresh_coord_labels()
	queue_redraw()


func _refresh_check() -> void:
	_check_square = -1
	if _state == null or _state.status != C.STATUS_ONGOING:
		return
	var king_square := _state.get_king_square(_state.side_to_move)
	if king_square < 0:
		return
	if AttackMap.is_square_attacked(_state, king_square, 1 - _state.side_to_move):
		_check_square = king_square


func piece_view_at(square: int) -> PieceView:
	if _state == null or square < 0 or square >= 64:
		return null
	var uid := _state.board[square]
	if uid == C.EMPTY:
		return null
	var view: Variant = _pieces.get(uid)
	return view as PieceView


## Маркеры легальных ходов (выбранная фигура): слияние по целевой клетке с
## приоритетом marker_rank; спецход хранит ability_id (+capture — кольцо
## под ромбом). Пустой массив — очистить.
func set_move_highlights(moves: Array) -> void:
	_highlights.clear()
	for move_variant in moves:
		var move: Move = move_variant
		var square := move.to
		var kind := marker_kind(move)
		var existing: Dictionary = _highlights.get(square, {})
		if existing.is_empty() or marker_rank(kind) >= marker_rank(StringName(existing.get("kind", &"normal"))):
			var merged := existing.duplicate()
			merged["kind"] = kind
			merged["ability"] = move.ability_id if kind == &"special" else StringName(existing.get("ability", &""))
			merged["capture"] = bool(move.flags.get("capture", false)) or bool(existing.get("capture", false))
			_highlights[square] = merged
	queue_redraw()


func clear_move_highlights() -> void:
	_highlights.clear()
	queue_redraw()


func set_selected_square(square: int) -> void:
	_selected_square = square
	queue_redraw()


func set_hover_square(square: int) -> void:
	_hover_square = square
	queue_redraw()


## Видимый фокус клавиатуры (11.6): рамка отдельно от наведения/выбора.
func set_focus_square(square: int) -> void:
	_focus_square = square
	queue_redraw()


## Краткая красная вспышка клетки при нелегальном отпускании (11.4).
func flash_invalid(square: int) -> void:
	_flash_square = square
	_flash_timer.start()
	queue_redraw()


func _on_flash_timeout() -> void:
	_flash_square = -1
	queue_redraw()


func _draw() -> void:
	_draw_cells()
	_draw_overlays()
	_draw_highlights()
	_draw_frames()


func _draw_cells() -> void:
	for square in 64:
		var file := C.file_of(square)
		var rank := C.rank_of(square)
		var light := (file + rank) % 2 != 0
		var rect := Rect2(square_to_pos(square), Vector2(CELL, CELL))
		# M7 (12.2): тайлы 80×80 с лёгкой пиксельной фактурой (file-first);
		# нет файла — плоский цвет UiTheme (прежний вид).
		var tex := AssetCatalog.board_tile_texture(light)
		if tex != null:
			draw_texture_rect(tex, rect, false, Color.WHITE)
		else:
			draw_rect(rect, UiTheme.SQUARE_LIGHT if light else UiTheme.SQUARE_DARK)


func _draw_overlays() -> void:
	# След последнего хода (11.3: полупрозрачный жёлтый след from/to).
	for square in _last_move_squares:
		if square >= 0:
			draw_rect(square_to_rect(square), Color(0.9, 0.72, 0.3, 0.25))
	# Вспышка нелегального отпускания (11.4).
	if _flash_square >= 0:
		draw_rect(square_to_rect(_flash_square), Color(0.77, 0.27, 0.27, 0.4))


func _draw_highlights() -> void:
	for square_variant in _highlights.keys():
		var square := int(square_variant)
		var info: Dictionary = _highlights[square]
		var kind := StringName(info.get("kind", &"normal"))
		var center := square_to_pos(square) + Vector2(CELL, CELL) * 0.5
		match kind:
			&"normal":
				draw_circle(center, 9.0, Color(0.08, 0.06, 0.1, 0.32))
			&"capture":
				_draw_ring(center, Color(0.08, 0.06, 0.1, 0.55))
			&"special":
				if bool(info.get("capture", false)):
					_draw_ring(center, Color(0.08, 0.06, 0.1, 0.55))
				_draw_diamond(center, StringName(info.get("ability", &"")))
			&"swap":
				_draw_swap_arrows(center)


## Кольцо-прицел взятия (11.3): кэшированная текстура + modulate.
func _draw_ring(center: Vector2, color: Color) -> void:
	if _ring_texture == null:
		var image := Image.create(72, 72, false, Image.FORMAT_RGBA8)
		image.fill(Color(0, 0, 0, 0))
		for y in 72:
			for x in 72:
				var distance := Vector2(x - 36, y - 36).length()
				if distance >= 29.0 and distance <= 34.0:
					image.set_pixel(x, y, Color(1, 1, 1, 1))
		_ring_texture = ImageTexture.create_from_image(image)
	draw_texture(_ring_texture, center - Vector2(36, 36), color)


## Фиолетово-золотой ромб спецхода + маленькая иконка способности (11.3).
func _draw_diamond(center: Vector2, ability: StringName) -> void:
	var points := PackedVector2Array([
		center + Vector2(0, -22),
		center + Vector2(22, 0),
		center + Vector2(0, 22),
		center + Vector2(-22, 0),
	])
	draw_colored_polygon(points, UiTheme.PURPLE)
	draw_polyline(PackedVector2Array([points[0], points[1], points[2], points[3], points[0]]), UiTheme.GOLD, 2.0, true)
	if ability == StringName():
		return
	var record: Dictionary = _ability_record(ability)
	var icon := AssetCatalog.texture_for(str(record.get("icon", "")), Color(0.95, 0.9, 0.8))
	draw_texture(icon, center - Vector2(12, 12))


## Значок двух стрелок обмена (11.3/11.6: форма отличается от ромба/точки).
func _draw_swap_arrows(center: Vector2) -> void:
	var dark := Color(0.08, 0.06, 0.1, 0.5)
	# Подложка (контур) + золото: читается и на светлой, и на тёмной клетке.
	draw_line(center + Vector2(-18, -9), center + Vector2(10, -9), dark, 7.0)
	draw_line(center + Vector2(18, 9), center + Vector2(-10, 9), dark, 7.0)
	draw_line(center + Vector2(-18, -9), center + Vector2(10, -9), UiTheme.GOLD, 3.0)
	draw_line(center + Vector2(18, 9), center + Vector2(-10, 9), UiTheme.GOLD, 3.0)
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(19, -9), center + Vector2(9, -15), center + Vector2(9, -3),
	]), UiTheme.GOLD)
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(-19, 9), center + Vector2(-9, 3), center + Vector2(-9, 15),
	]), UiTheme.GOLD)


func _draw_frames() -> void:
	# Шах короля: красная рамка (11.3; пульс/виньетка — M6C, reduce_motion).
	if _check_square >= 0:
		draw_rect(square_to_rect(_check_square).grow(-2.0), UiTheme.DANGER, false, 3.0)
	# Фокус клавиатуры (11.6: фокус явно виден) — фиолетовая рамка.
	if _focus_square >= 0:
		draw_rect(square_to_rect(_focus_square).grow(-2.0), UiTheme.PURPLE, false, 2.0)
	# Наведение: тонкая светлая рамка.
	if _hover_square >= 0 and _hover_square != _selected_square:
		draw_rect(square_to_rect(_hover_square).grow(-2.0), UiTheme.GOLD.lightened(0.2), false, 2.0)
	# Выбор: золотая рамка (11.3).
	if _selected_square >= 0:
		draw_rect(square_to_rect(_selected_square).grow(-2.0), UiTheme.GOLD, false, 3.0)


## Запись способности из ContentDB (иконка для ромба); вне дерева/нет — {}.
func _ability_record(ability: StringName) -> Dictionary:
	var loop := Engine.get_main_loop()
	if loop is SceneTree:
		var content_db: Node = (loop as SceneTree).root.get_node_or_null("ContentDB")
		if content_db != null:
			var abilities: Dictionary = content_db.abilities
			var record: Variant = abilities.get(ability)
			if record is Dictionary:
				return record
	return {}