# tools/board_preview.gd
# BoardPreview — отладочный просмотр доски (SPECIFICATION.md 11.3; задача M6B,
# промпт п.5: «debug board preview для ручных проверок»). Запуск:
#   godot --headless? НЕТ — это визуальный пробник:
#   godot --path . res://tools/board_preview.tscn
# Что проверяется вручную: раскладка/координаты (11.3), маркеры ходов
# (точка/кольцо/ромб/стрелки — 11.3/11.6), подсветка выбора/шаха/последнего
# хода, пипсы использований, drag-and-drop + наклон (12.4), click-click,
# клавиатура (Tab/стрелки/Enter/Esc/F1), оверлей превращения (11.4),
# «показ координат» (Настройки), forbidden-курсор и вспышка нелегала.
# Ходы применяются локально (Rules.apply_move); ИИ/чёрные ответы — M6C
# (кнопки позиций: стандарт и тест превращения e7-e8).
extends Control

const C := preload("res://core/rules/constants.gd")

const PROMOTION_FEN := "7k/4P3/8/8/8/8/8/K7 w - - 0 1"

var _board: BoardView = null
var _board_input: BoardInputController = null
var _stage: GameState = null
var _log_label: Label = null


func _ready() -> void:
	add_child(UiFactory.background())
	# Рамка + доска в (40, 40) — как в бою (11.3).
	var frame := ColorRect.new()
	frame.color = UiTheme.BOARD_FRAME
	frame.position = Vector2(32, 32)
	frame.size = Vector2(656, 656)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	_board = BoardView.new()
	_board.position = Vector2(40, 40)
	add_child(_board)
	_board_input = BoardInputController.new()
	_board.add_child(_board_input)
	_board_input.setup(_board)
	_board_input.move_requested.connect(_on_move_requested)
	_board_input.selection_changed.connect(_on_selection_changed)
	_board_input.info_requested.connect(_on_info_requested)
	_board_input.hover_piece.connect(_on_hover_piece)
	# Панель управления справа (вне зоны доски).
	var panel := UiFactory.panel()
	panel.position = Vector2(716, 40)
	panel.size = Vector2(528, 640)
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var title := UiFactory.label(tr("UI_PREVIEW_TITLE"))
	title.add_theme_color_override("font_color", UiTheme.GOLD)
	box.add_child(title)
	var standard := UiFactory.button(tr("UI_PREVIEW_STANDARD"))
	standard.pressed.connect(func(): _load_position(GameState.from_standard(), "стандарт"))
	box.add_child(standard)
	var promotion := UiFactory.button(tr("UI_PREVIEW_PROMOTION"))
	promotion.pressed.connect(func(): _load_position(GameState.from_fen(PROMOTION_FEN), "превращение"))
	box.add_child(promotion)
	_log_label = UiFactory.label("")
	_log_label.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	_log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_log_label)
	var hint := UiFactory.label(tr("UI_PREVIEW_HINT"))
	hint.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	box.add_child(hint)
	_load_position(GameState.from_standard(), "стандарт")


func _load_position(state: GameState, name: String) -> void:
	_stage = state
	_board.render(_stage)
	_board_input.set_state(_stage)
	_board_input.set_input_enabled(true)
	_log_label.text = tr("UI_PREVIEW_POSITION").format({"name": name})


func _on_move_requested(from: int, to: int, ability_id: StringName, promotion: StringName) -> void:
	var move := _board_input.resolve_move(from, to, ability_id, promotion)
	if move == null:
		_log_label.text = "ход не найден: %d->%d" % [from, to]
		return
	var result := Rules.apply_move(_stage, move)
	_stage = result["state"]
	_board.render(_stage)
	_board_input.set_state(_stage)
	_log_label.text = tr("UI_PREVIEW_LAST_MOVE").format({
		"move": "%d->%d" % [from, to],
		"ability": str(ability_id),
		"promotion": str(promotion),
	})


func _on_selection_changed(from_square: int) -> void:
	if from_square >= 0:
		_log_label.text = tr("UI_PREVIEW_SELECTED").format({"square": _square_name(from_square)})


func _on_info_requested(piece: PieceState) -> void:
	_log_label.text = tr("UI_PREVIEW_INFO").format({
		"piece": str(piece.type),
		"square": _square_name(piece.square),
	})


func _on_hover_piece(uid: int) -> void:
	if uid >= 0:
		_log_label.text = "hover uid=%d" % uid


## Имя клетки (a1..h8) для лога (отладка; не UI-текст).
func _square_name(square: int) -> String:
	if square < 0 or square >= 64:
		return "?"
	return String.chr(97 + C.file_of(square)) + str(C.rank_of(square) + 1)