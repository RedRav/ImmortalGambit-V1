# presentation/piece_view.gd
# PieceView — представление одной фигуры на доске (SPECIFICATION.md, 11.3/
# 11.4/12.1; задача M6B). Control 80×80 (клетка) с TextureRect 40×40 ->
# масштаб 2× с фильтром Nearest (12.1); тень и подъём 6 px / масштаб 1,08 при
# захвате (11.4); пипсы использований под спрайтом (11.3: заполненные —
# доступно, пустые — использовано). ТОЛЬКО представление: правил не содержит,
# позицию/вращение во время перетаскивания задаёт BoardInputController.
class_name PieceView
extends Control

## Подъём при захвате (11.4: 6 px) и масштаб (1,08).
const LIFT_PX := 6.0
const DRAG_SCALE := 1.08
const LIFT_TWEEN := 0.08
const RETURN_TWEEN := 0.12

## Базовая позиция клетки (для возврата/подъёма).
var base_position := Vector2.ZERO

var _main: TextureRect
var _shadow: TextureRect
var _lifted := false
var _returning := false
var _pips: Array[bool] = []
var _tween: Tween


func _init() -> void:
	# Вне контейнеров размер Control не наследуется автоматически — задаём
	# явно (клетка 80×80; 11.3/12.1).
	custom_minimum_size = Vector2(80, 80)
	size = Vector2(80, 80)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	pivot_offset = custom_minimum_size * 0.5
	_shadow = TextureRect.new()
	_shadow.size = Vector2(80, 80)
	_shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shadow.modulate = Color(0, 0, 0, 0.35)
	_shadow.stretch_mode = TextureRect.STRETCH_SCALE
	_shadow.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_shadow)
	_main = TextureRect.new()
	_main.size = Vector2(80, 80)
	_main.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_main.stretch_mode = TextureRect.STRETCH_SCALE
	_main.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_main.pivot_offset = custom_minimum_size * 0.5
	add_child(_main)


## Заполнение: текстура (AssetCatalog.piece_texture), базовая позиция клетки,
## состояние стадии — для пипсов (11.3: usage/side_usage).
func setup(piece: PieceState, state: GameState, texture: Texture2D, cell_position: Vector2) -> void:
	_main.texture = texture
	_shadow.texture = texture
	base_position = cell_position
	position = cell_position
	_refresh_pips(piece, state)
	queue_redraw()


## Пипсы: по одной на способность со счётчиком использований. per_piece —
## ЛЕНИВЫЙ счётчик (нет записи = 1, доступно); per_side — СТРОГИЙ (запись =
## 1 при выдаче; нет записи = 0, использовано) — семантика AbilitySystem.
func _refresh_pips(piece: PieceState, state: GameState) -> void:
	_pips.clear()
	for ability: StringName in piece.abilities:
		var scope := AbilitySystem.get_scope(ability)
		if scope != &"per_piece" and scope != &"per_side":
			continue
		var remaining := 0
		if scope == &"per_piece":
			var counters: Dictionary = state.usage.get(piece.uid, {})
			remaining = int(counters.get(ability, 1))
		else:
			var side_counters: Dictionary = state.side_usage.get(piece.color, {})
			remaining = int(side_counters.get(ability, 0))
		_pips.append(remaining > 0)


## Захват: тень + масштаб 1,08 + подъём 6 px (11.4). Без таймера: фигуру
## сразу ведёт контроллер (set_drag_center), подъём — мгновенный «отрыв».
func begin_drag() -> void:
	_kill_tween()
	_lifted = true
	_returning = false
	_shadow.visible = true
	_main.scale = Vector2.ONE * DRAG_SCALE
	position = base_position + Vector2(0, -LIFT_PX)
	rotation = 0.0


## Подъём 6 px при ВЫБОРЕ (click-click, 11.3: «золотая рамка + подъём
## спрайта») — без масштаба/тени (они только при захвате, 11.4). Во время
## перетаскивания трансформацией владеет контроллер (begin_drag).
func set_selection_lift(value: bool) -> void:
	if _lifted or _returning:
		return
	_kill_tween()
	position = base_position + (Vector2(0, -LIFT_PX) if value else Vector2.ZERO)


## Подъём 2 px при наведении на свою фигуру (12.3 строка 1: 0.08 c). Не
## действует при захвате/возврате/выборе — там трансформацией владеет
## контроллер (begin_drag/return_to_cell/set_selection_lift).
func set_hover_lift(value: bool) -> void:
	if _lifted or _returning:
		return
	_kill_tween()
	_tween = create_tween()
	_tween.tween_property(self, "position:y", base_position.y - (2.0 if value else 0.0), 0.08)


## Позиция во время перетаскивания: центр (с учётом смещения/наклонa 12.4)
## и угол; вращение — вокруг центра клетки (pivot_offset).
func set_drag_center(center: Vector2, angle: float) -> void:
	_kill_tween()
	_returning = false
	position = center - size * 0.5
	rotation = angle


## Возврат в клетку: пружинная анимация 0,12 с (11.4: нелегальный отпуск) /
## 0,08 с при отмене; приземление ТОЧНО в центр клетки (12.4: без остатка).
func return_to_cell(duration: float = RETURN_TWEEN) -> void:
	_kill_tween()
	_lifted = false
	_returning = true
	_tween = create_tween()
	_tween.set_parallel(true)
	_tween.tween_property(self, "position", base_position, duration)
	_tween.tween_property(self, "rotation", 0.0, duration)
	_tween.tween_property(_main, "scale", Vector2.ONE, duration)
	_tween.chain().tween_callback(func():
		_returning = false
		_shadow.visible = false)


func is_lifted() -> bool:
	return _lifted


func set_pips_for_test(states: Array) -> void:
	_pips.clear()
	for value in states:
		_pips.append(bool(value))
	queue_redraw()


## Пипсы под спрайтом (11.3): заполненные — золото, пустые — тёмные.
func _draw() -> void:
	var count := _pips.size()
	if count == 0:
		return
	var spacing := 11.0
	var start_x := size.x * 0.5 - spacing * float(count - 1) * 0.5
	for i in count:
		var center := Vector2(start_x + spacing * float(i), size.y - 8.0)
		if _pips[i]:
			draw_circle(center, 3.5, UiTheme.GOLD)
		else:
			# M7 фикс: «использовано» должно читаться на светлых И тёмных
			# клетках — тёмная подложка + светлое отверстие (кольцо): по форме
			# отличается и от «доступно» (залитый круг), и от «пипсов нет»
			# (11.6: цвет — не единственный носитель смысла).
			draw_circle(center, 3.5, Color(0.13, 0.10, 0.16))
			draw_circle(center, 1.7, Color(0.92, 0.87, 0.78, 0.95))


func _kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null