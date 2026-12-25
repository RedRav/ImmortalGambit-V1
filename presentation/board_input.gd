# presentation/board_input.gd
# BoardInputController — ввод по доске: drag-and-drop И click-click через
# ОДИН контроллер (SPECIFICATION.md, 11.4; задача M6B).
#
# КОНТРАКТ M6C (13.7): контроллер НЕ вызывает apply_move и НЕ мутирует
# GameState — только отображение + Rules.get_legal_moves для подсветки +
# сигналы:
#   move_requested(from, to, ability_id, promotion) — ход подтверждён;
#   selection_changed(from_square)                  -1 = снят;
#   hover_piece(uid)                                -1 = нет фигуры;
#   info_requested(piece)                           — справка по фигуре (ПКМ/F1).
# Ввод разрешён только когда set_input_enabled(true) (M6C: WAITING_INPUT).
#
# 11.4/12.4: захват (подъём 6 px, масштаб 1,08, тень, звук pickup), слежение
# за курсором со сглаживанием + наклон (DragLean), легальная клетка —
# подсветка, нелегальная — курсор forbidden + красная вспышка при отпускании,
# пружинный возврат 0,12 с + invalid; превращение — выбор из 4 фигур (Q/R/B/N,
# клавиши, Esc — отмена, состояние не меняется до выбора); click-click:
# выбор/переключение/снятие; ПКМ/Esc — отмена; Tab/стрелки/Enter/Esc —
# клавиатура с видимым фокусом.
class_name BoardInputController
extends Control

signal move_requested(from: int, to: int, ability_id: StringName, promotion: StringName)
signal selection_changed(from_square: int)
signal hover_piece(uid: int)
signal info_requested(piece: PieceState)

const C := preload("res://core/rules/constants.gd")

## Порог старта перетаскивания (px) и длительности (11.4/12.4).
const DRAG_THRESHOLD := 4.0
const RETURN_TWEEN := 0.12

## Порядок фигур превращения (11.4: Q/R/B/N).
const PROMOTION_ORDER: Array[StringName] = [&"queen", &"rook", &"bishop", &"knight"]

var _board: BoardView = null
var _state: GameState = null
var _legal_moves: Array[Move] = []
var _selected_from := -1
var _selected_moves: Array[Move] = []

var _press_square := -1
var _press_pos := Vector2.ZERO
var _dragging := false
var _drag_from := -1
var _grab_offset := Vector2.ZERO
var _v_smooth := Vector2.ZERO
var _last_mouse_local := Vector2.ZERO
var _cursor_forbidden := false
var _hover_square := -1

var _focus_square := -1
var _enabled := true
var _interactive_color := C.WHITE
## Клетка с подъёмом при наведении (12.3 строка 1) и последний ход — перетаскивание
## (сцена: приземление-отскок vs скольжение 12.4).
var _hover_lift_square := -1
var last_move_was_drag := false

var _promotion_overlay: Control = null
var _promotion_bg: ColorRect = null
var _promotion_title: Label = null
var _promotion_moves: Array[Move] = []
var _promotion_buttons: Array[Button] = []


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	# ВАЖНО: явный размер, НЕ anchors. set_anchors_preset(FULL_RECT) по
	# умолчанию СОХРАНЯЕТ текущий размер (keep_sizes=true) — у свежего 0×0
	# контрола смещения становятся отрицательными и rect остаётся 0×0 (мышь
	# не попадает; клавиатура работает через фокус). Доска фиксирована
	# 640×640 (11.3) — размер константный (тот же паттерн, что PieceView).
	custom_minimum_size = Vector2(BoardView.BOARD_PX, BoardView.BOARD_PX)
	size = Vector2(BoardView.BOARD_PX, BoardView.BOARD_PX)
	_build_promotion_overlay()


## Привязка к доске: контроллер — дочерний Control доски (полный прямоугольник,
## координаты совпадают с локальными координатами BoardView).
func setup(board: BoardView) -> void:
	_board = board
	if get_parent() == board:
		set_anchors_preset(Control.PRESET_FULL_RECT)


## Новое состояние стадии (M6C: после apply_move/восстановления): легальные
## ходы пересчитаны, выбор/маркеры/фокус сброшены, активный перетаскивание
## отменено (внешняя смена состояния прерывает ввод).
func set_state(state: GameState) -> void:
	_state = state
	if state != null:
		_legal_moves = Rules.get_legal_moves(state)
	else:
		_legal_moves.clear()
	if _dragging:
		_abort_drag()
	_close_promotion()
	_selected_from = -1
	_selected_moves.clear()
	_focus_square = -1
	_hover_square = -1
	_clear_hover_lift()
	if _board != null:
		_board.set_selected_square(-1)
		_board.set_hover_square(-1)
		_board.set_focus_square(-1)
		_board.clear_move_highlights()


## Ввод по доске разрешён/заблокирован (11.4: анимация, AI, модальные окна).
## Блокировка отменяет активное перетаскивание; выбор сохраняется.
func set_input_enabled(enabled: bool) -> void:
	_enabled = enabled
	if not enabled:
		if _dragging:
			_abort_drag()
		_cursor_forbidden = false
		_clear_hover_lift()
		if _board != null:
			_board.set_hover_square(-1)
	else:
		grab_focus()


## Интерактивный цвет фигур (11.4). M6B: ходят ОБЕ стороны (сцена вызывает
## set_interactive_color(side_to_move) после каждого хода); M6C: чёрные — ИИ
## (во время AI_THINKING цвет остаётся белым).
func set_interactive_color(color: int) -> void:
	_interactive_color = color


# ============================================================================
# Чистые функции (предмет тестов test_ui_smoke)
# ============================================================================

## Ходы на указанную клетку (порядок детерминирован — сортировка Rules).
static func moves_to_square(moves: Array, square: int) -> Array:
	var result: Array = []
	for move_variant in moves:
		var move: Move = move_variant
		if move.to == square:
			result.append(move)
	return result


## Нужен ли выбор превращения: >= 2 ходов на клетку, все с promotion.
static func needs_promotion_choice(moves: Array) -> bool:
	if moves.size() < 2:
		return false
	for move_variant in moves:
		if StringName((move_variant as Move).promotion) == &"":
			return false
	return true


## Варианты превращения в фиксированном порядке Q/R/B/N (только присутствующие).
static func promotion_options(moves: Array) -> Array[StringName]:
	var present := {}
	for move_variant in moves:
		present[StringName((move_variant as Move).promotion)] = true
	var result: Array[StringName] = []
	for type: StringName in PROMOTION_ORDER:
		if present.has(type):
			result.append(type)
	return result


# ============================================================================
# Ввод мыши
# ============================================================================

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		_on_mouse_button(event as InputEventMouseButton)
	elif event is InputEventKey:
		_on_key(event as InputEventKey)


func _on_mouse_button(event: InputEventMouseButton) -> void:
	if not _enabled or _state == null or _board == null:
		return
	if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		grab_focus()
		var square := BoardView.pos_to_square(event.position)
		if square < 0:
			return
		var piece := _state.piece_at(square)
		var own_moves := _moves_from(square)
		if _selected_from != -1 and not moves_to_square(_selected_moves, square).is_empty():
			# Второй клик по легальной клетке — ход (11.4).
			_try_move(square)
		elif piece != null and piece.color == _interactive_color and not own_moves.is_empty():
			# Первый клик по своей фигуре — выбор + подготовка перетаскивания.
			_select(square)
			_press_square = square
			_press_pos = event.position
		else:
			# Клик по недостижимой клетке — снятие выбора (11.4).
			_deselect()
	elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		# ПКМ: справка по фигуре (11.2: закрепление панели) + отмена выбора.
		var square := BoardView.pos_to_square(event.position)
		if square >= 0 and _state != null:
			var piece := _state.piece_at(square)
			if piece != null:
				info_requested.emit(piece)
		_cancel_all()


func _input(event: InputEvent) -> void:
	# Отпускание и движение — ГЛОБАЛЬНО (курсор может уйти за пределы доски):
	# _gui_input их уже не получит, а drag должен завершиться где угодно.
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT and not button.pressed and _dragging:
			_release_drag()
	elif event is InputEventMouseMotion and _enabled and _state != null and _board != null:
		var local := get_local_mouse_position()
		if _dragging:
			_last_mouse_local = local
		elif _press_square >= 0 and local.distance_to(_press_pos) > DRAG_THRESHOLD:
			_start_drag()
		elif not _dragging:
			_update_hover(local)


## Наведение (без захвата): рамка клетки + hover_piece (M6C: панель справки) +
## подъём 2 px своей фигуры с легальными ходами (12.3 строка 1: 0.08 c).
func _update_hover(local: Vector2) -> void:
	var square := BoardView.pos_to_square(local)
	if square == _hover_square:
		return
	_clear_hover_lift()
	_hover_square = square
	_board.set_hover_square(square)
	var piece := _state.piece_at(square)
	hover_piece.emit(piece.uid if piece != null else -1)
	if piece != null and piece.color == _interactive_color and square != _selected_from \
			and not _moves_from(square).is_empty():
		_hover_lift_square = square
		var view := _board.piece_view_at(square)
		if view != null:
			view.set_hover_lift(true)


## Снять подъём наведения (смена клетки/сброс состояния/блокировка ввода).
func _clear_hover_lift() -> void:
	if _hover_lift_square < 0:
		return
	if _board != null:
		var view := _board.piece_view_at(_hover_lift_square)
		if view != null:
			view.set_hover_lift(false)
	_hover_lift_square = -1


func _start_drag() -> void:
	var view := _board.piece_view_at(_press_square)
	if view == null:
		_press_square = -1
		return
	_dragging = true
	_drag_from = _press_square
	# Точка захвата: исходное смещение курсор–центр сохраняется (12.4),
	# чтобы фигура не «прыгала» под курсор.
	_grab_offset = view.position + view.size * 0.5 - _press_pos
	_v_smooth = Vector2.ZERO
	_last_mouse_local = get_local_mouse_position()
	view.begin_drag()
	_play_sfx("pickup")


func _release_drag() -> void:
	_dragging = false
	_cursor_forbidden = false
	DisplayServer.cursor_set_shape(DisplayServer.CURSOR_ARROW)
	var local := get_local_mouse_position()
	var square := BoardView.pos_to_square(local)
	var moves := moves_to_square(_selected_moves, square)
	if not moves.is_empty():
		# Ход из перетаскивания — сцена играет приземление-отскок (12.3 строка 4).
		last_move_was_drag = true
		if needs_promotion_choice(moves):
			# Превращение: выбор из 4 фигур; состояние не меняется до выбора.
			_open_promotion(moves)
		else:
			_emit_move(moves[0])
	else:
		last_move_was_drag = false
		# Нелегально: пружинный возврат 0,12 с + invalid + вспышка клетки.
		var view := _board.piece_view_at(_drag_from)
		if view != null:
			view.return_to_cell(RETURN_TWEEN)
		_play_sfx("invalid")
		if square >= 0:
			_board.flash_invalid(square)
	_press_square = -1
	_drag_from = -1


func _process(delta: float) -> void:
	if not _dragging or _board == null:
		return
	var local := get_local_mouse_position()
	var dt := maxf(delta, 0.0001)
	# Скорость курсора -> сглаживание -> смещение/наклон (12.4).
	var velocity := (local - _last_mouse_local) / dt
	_v_smooth = DragLean.smooth_velocity(_v_smooth, velocity, delta)
	_last_mouse_local = local
	var values := DragLean.frame_values(_v_smooth, _reduce_motion())
	var view := _board.piece_view_at(_drag_from)
	if view != null:
		view.set_drag_center(local + _grab_offset + values.offset, values.rotation)
	# Подсветка легальной клетки / курсор forbidden (11.4).
	var square := BoardView.pos_to_square(local)
	if square != _hover_square:
		_hover_square = square
		_board.set_hover_square(square)
	var legal := not moves_to_square(_selected_moves, square).is_empty()
	if legal != _cursor_forbidden:
		_cursor_forbidden = not legal
		DisplayServer.cursor_set_shape(DisplayServer.CURSOR_FORBIDDEN if _cursor_forbidden else DisplayServer.CURSOR_ARROW)


# ============================================================================
# Выбор и ходы
# ============================================================================

func _moves_from(square: int) -> Array[Move]:
	var result: Array[Move] = []
	for move: Move in _legal_moves:
		if move.from == square:
			result.append(move)
	return result


func _select(square: int) -> void:
	if _selected_from != -1 and _selected_from != square:
		var old := _board.piece_view_at(_selected_from)
		if old != null:
			old.set_selection_lift(false)
	_selected_from = square
	_selected_moves = _moves_from(square)
	_board.set_selected_square(square)
	_board.set_move_highlights(_selected_moves)
	var view := _board.piece_view_at(square)
	if view != null:
		view.set_selection_lift(true)
	selection_changed.emit(square)


func _deselect(skip_lift := false) -> void:
	if _selected_from == -1:
		return
	if not skip_lift:
		var view := _board.piece_view_at(_selected_from)
		if view != null:
			view.set_selection_lift(false)
	_selected_from = -1
	_selected_moves.clear()
	_board.set_selected_square(-1)
	_board.clear_move_highlights()
	selection_changed.emit(-1)


## Отмена всего: перетаскивание (возврат пружинкой) + выбор (11.4: ПКМ/Esc).
func _cancel_all() -> void:
	var was_dragging := _dragging
	if was_dragging:
		_abort_drag()
	# Фигура уже возвращается в клетку — подъём не трогаем (иначе рывок).
	_deselect(was_dragging)


func _abort_drag() -> void:
	if not _dragging:
		return
	_dragging = false
	_cursor_forbidden = false
	DisplayServer.cursor_set_shape(DisplayServer.CURSOR_ARROW)
	var view := _board.piece_view_at(_drag_from)
	if view != null:
		view.return_to_cell(RETURN_TWEEN)
	_press_square = -1
	_drag_from = -1


func _try_move(square: int) -> void:
	var moves := moves_to_square(_selected_moves, square)
	if moves.is_empty():
		return
	# Click-click — скольжение фигуры from->to (12.4: полёт 0.14-0.22 c).
	last_move_was_drag = false
	if needs_promotion_choice(moves):
		_open_promotion(moves)
	else:
		_emit_move(moves[0])


## Ход «в чистом виде»: только сигнал — apply_move и анимации делает
## BattleController (контракт M6C; 13.7).
func _emit_move(move: Move) -> void:
	move_requested.emit(move.from, move.to, move.ability_id, move.promotion)


## Есть ли выбранная фигура (для контекстной подсказки сцены боя).
func has_selection() -> bool:
	return _selected_from != -1


## Полный Move по параметрам сигнала move_requested: Rules.apply_move
## валидирует ход среди легальных (from/to/piece_uid/promotion/ability_id —
## 13.4 п.4), поэтому потребителю нужен точный объект из списка легальных
## ходов контроллера, а не реконструкция по четырём полям. Не найден -> null.
func resolve_move(from: int, to: int, ability_id: StringName, promotion: StringName) -> Move:
	for move: Move in _legal_moves:
		if move.from == from and move.to == to and move.ability_id == ability_id \
				and move.promotion == promotion:
			return move
	return null


# ============================================================================
# Клавиатура (11.2: Tab/стрелки — навигация, Enter — выбор/ход, Esc — отмена)
# ============================================================================

func _on_key(event: InputEventKey) -> void:
	if not event.pressed or event.echo or _state == null:
		return
	if _promotion_overlay.visible:
		# Оверлей превращения обрабатывает свои клавиши сам (дочерний фокус).
		return
	match event.keycode:
		KEY_ESCAPE:
			_cancel_all()
		KEY_TAB:
			_cycle_focus()
			accept_event()
		KEY_UP:
			_move_focus(0, 1)
			accept_event()
		KEY_DOWN:
			_move_focus(0, -1)
			accept_event()
		KEY_LEFT:
			_move_focus(-1, 0)
			accept_event()
		KEY_RIGHT:
			_move_focus(1, 0)
			accept_event()
		KEY_ENTER, KEY_KP_ENTER:
			_activate_focus()
			accept_event()
		KEY_F1:
			_request_info()
			accept_event()


## Tab: переход к следующей своей фигуре с легальными ходами (навигация).
func _cycle_focus() -> void:
	var squares: Array[int] = []
	for square in 64:
		var piece := _state.piece_at(square)
		if piece != null and piece.color == _interactive_color and not _moves_from(square).is_empty():
			squares.append(square)
	if squares.is_empty():
		return
	var index := squares.find(_focus_square)
	var next := squares[0] if index == -1 else squares[(index + 1) % squares.size()]
	_focus_square = next
	_board.set_focus_square(next)


func _move_focus(df: int, dr: int) -> void:
	var file := 0
	var rank := 0
	if _focus_square >= 0:
		file = C.file_of(_focus_square)
		rank = C.rank_of(_focus_square)
	else:
		# Старт навигации: выбранная фигура либо a1.
		if _selected_from >= 0:
			file = C.file_of(_selected_from)
			rank = C.rank_of(_selected_from)
	_focus_square = C.square(clampi(file + df, 0, 7), clampi(rank + dr, 0, 7))
	_board.set_focus_square(_focus_square)


## Enter на клетке: своя фигура — выбор; легальная цель — ход (11.2).
func _activate_focus() -> void:
	if _focus_square < 0 or not _enabled:
		return
	var piece := _state.piece_at(_focus_square)
	if piece != null and piece.color == _interactive_color and not _moves_from(_focus_square).is_empty():
		_select(_focus_square)
	elif _selected_from != -1 and not moves_to_square(_selected_moves, _focus_square).is_empty():
		_try_move(_focus_square)


func _request_info() -> void:
	var square := _focus_square if _focus_square >= 0 else _selected_from
	if square < 0 or _state == null:
		return
	var piece := _state.piece_at(square)
	if piece != null:
		info_requested.emit(piece)


# ============================================================================
# Оверлей превращения (11.4: выбор из 4 фигур; состояние не меняется до выбора)
# ============================================================================

func _build_promotion_overlay() -> void:
	_promotion_overlay = Control.new()
	# ВАЖНО: явный размер, БЕЗ anchors. _build_promotion_overlay вызывается из
	# _init — ВНЕ дерева; set_anchors_preset(FULL_RECT) (keep_sizes=true) там
	# вычисляет смещения от неизвестного родителя → offset_right/bottom = +size
	# → в дереве rect раздувается на размер каждого уровня (замер: overlay
	# 1280×1280 у родителя 640×640, bg/center 1920×1920 — панель карточек
	# центрировалась в 1920×1920 и уезжала за нижний край окна, а bg темнил
	# ВЕСЬ экран). Доска фиксирована 640×640 — явный size детерминирован
	# (паттерн PieceView/BoardView/_init контроллера).
	_promotion_overlay.custom_minimum_size = Vector2(BoardView.BOARD_PX, BoardView.BOARD_PX)
	_promotion_overlay.size = Vector2(BoardView.BOARD_PX, BoardView.BOARD_PX)
	_promotion_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_promotion_overlay.focus_mode = Control.FOCUS_ALL
	_promotion_overlay.visible = false
	_promotion_overlay.gui_input.connect(_on_promotion_gui)
	add_child(_promotion_overlay)
	_promotion_bg = ColorRect.new()
	_promotion_bg.color = Color(0, 0, 0, 0.45)
	_promotion_bg.size = Vector2(BoardView.BOARD_PX, BoardView.BOARD_PX)
	_promotion_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	# Клик ВНЕ карточек превращения отменяет ход (фигура возвращается в
	# клетку — как Esc, 11.4). Движение мыши игнорируем (иначе оверлей
	# закрылся бы первым же кадриком).
	_promotion_bg.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_cancel_promotion())
	_promotion_overlay.add_child(_promotion_bg)
	var center := CenterContainer.new()
	center.custom_minimum_size = Vector2(BoardView.BOARD_PX, BoardView.BOARD_PX)
	center.size = Vector2(BoardView.BOARD_PX, BoardView.BOARD_PX)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_promotion_overlay.add_child(center)
	var panel := UiFactory.panel()
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	_promotion_title = UiFactory.label(tr("UI_PROMOTION_TITLE"))
	_promotion_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_promotion_title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	for type: StringName in PROMOTION_ORDER:
		var button := UiFactory.button("")
		button.custom_minimum_size = Vector2(96, 110)
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
		button.set_meta("promotion", type)
		button.pressed.connect(_on_promotion_pressed.bind(StringName(type)))
		row.add_child(button)
		_promotion_buttons.append(button)


func _open_promotion(moves: Array) -> void:
	# assign() — а НЕ duplicate(): duplicate() untyped-массива возвращает
	# Array (не Array[Move]) — присваивание в типизированное поле падало
	# с runtime-ошибкой «Array -> Array[Move]» (баг M6B, пойман в окне).
	_promotion_moves.assign(moves)
	var options := promotion_options(moves)
	for button: Button in _promotion_buttons:
		var type := StringName(button.get_meta("promotion"))
		button.visible = options.has(type)
		if button.visible:
			var white := _interactive_color == C.WHITE
			button.icon = AssetCatalog.piece_texture(type, white)
			button.text = tr("HERO_" + str(type).to_upper() + "_NAME")
	_promotion_overlay.visible = true
	# grab_focus() вне дерева ERR_FAIL-ится (тесты: контроллер не в дереве) —
	# фокус нужен только клавиатурному вводу, поэтому под_guard.
	if is_inside_tree():
		_promotion_overlay.grab_focus()
		var first: Button = _promotion_buttons[0]
		for button: Button in _promotion_buttons:
			if button.visible:
				first = button
				break
		first.grab_focus()


func _on_promotion_pressed(type: StringName) -> void:
	for move_variant in _promotion_moves:
		var move: Move = move_variant
		if StringName(move.promotion) == type:
			_close_promotion()
			_emit_move(move)
			return


func _on_promotion_gui(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key := (event as InputEventKey).keycode
	if key == KEY_ESCAPE:
		# Esc: фигура возвращается в клетку, выбор снят (11.4).
		_cancel_promotion()
		accept_event()
	elif key == KEY_LEFT or key == KEY_RIGHT or key == KEY_UP or key == KEY_DOWN:
		_cycle_promotion_focus(key == KEY_LEFT or key == KEY_UP)
		accept_event()


func _cycle_promotion_focus(backwards: bool) -> void:
	var visible_buttons: Array[Button] = []
	for button: Button in _promotion_buttons:
		if button.visible:
			visible_buttons.append(button)
	if visible_buttons.is_empty():
		return
	var index := visible_buttons.find(get_viewport().gui_get_focus_owner())
	var next := visible_buttons[0] if index == -1 else visible_buttons[wrapi(index + (1 if not backwards else -1), 0, visible_buttons.size())]
	next.grab_focus()


func _close_promotion() -> void:
	_promotion_overlay.visible = false
	_promotion_moves.clear()


func _cancel_promotion() -> void:
	_close_promotion()
	var view: PieceView = null
	if _board != null and _selected_from >= 0:
		view = _board.piece_view_at(_selected_from)
	if view != null:
		view.return_to_cell(RETURN_TWEEN)
	_deselect()


# ============================================================================
# Сервисы (безопасный доступ к автозагрузкам вне дерева/в --script режиме)
# ============================================================================

func _reduce_motion() -> bool:
	var loop := Engine.get_main_loop()
	if loop is SceneTree:
		var settings: Node = (loop as SceneTree).root.get_node_or_null("Settings")
		if settings != null:
			return bool(settings.get_setting(Settings.KEY_REDUCE_MOTION))
	return false


func _play_sfx(sfx_id: String) -> void:
	var loop := Engine.get_main_loop()
	if loop is SceneTree:
		var audio: Node = (loop as SceneTree).root.get_node_or_null("AudioService")
		if audio != null:
			audio.play_sfx(sfx_id)