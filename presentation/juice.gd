# presentation/juice.gd
# Juice — слой «отдачи» (SPECIFICATION.md, 12.3/12.4/12.6; задача M7).
# КОМПЛЕКСНЫЙ слой над доской (FULL_RECT внутри _board_root, координаты —
# координаты сцены; модальные оверлеи добавляются ПОЗЖЕ -> рисуются поверх):
#   - частицы: пыль/искры/обломки/конфетти, <= 64 активных (12.6),
#     reduce_motion -> количество x0.5 (11.6); текстуры dust/spark (AssetCatalog,
#     file-first) или квадратный fallback;
#   - тряска доски: смещается КОНТЕЙНЕР доски (shake_target), НЕ весь UI —
#     панели/модалки не дрожат (12.3/12.6); reduce_motion -> тряска = 0;
#   - виньетка шаха (пульс 0.35 c; reduce_motion -> без пульсации), вспышки
#     (белые/затемнение), радиальная вспышка на клетке, всплывающий текст.
# ТОЛЬКО представление: правил нет; логика не зависит от наличия частиц/тряски.
# ЧИСТАЯ ФУНКЦИЯ reduced_count — предмет тестов (test_audio_juice).
class_name Juice
extends Control

## Лимит активных частиц (12.6: <= 64).
const MAX_PARTICLES := 64
const TAU := 6.283185307179586
## Коэффициент частиц при reduce_motion (11.6: x0.5).
const REDUCE_MOTION_FACTOR := 0.5
## Прямоугольник доски в координатах сцены (11.3: поле 640 в (40, 40)).
const BOARD_RECT := Rect2(40, 40, 640, 640)

## Контейнер доски для тряски (устанавливает сцена; UI НЕ трясётся).
var shake_target: Control = null

var _particles: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _shake_time := 0.0
var _shake_duration := 0.0
var _shake_amp := 0.0
var _shake_base := Vector2.ZERO
var _vignette_rect: TextureRect = null
var _flash_rect: ColorRect = null
var _dim_rect: ColorRect = null
var _vignette_tween: Tween = null
var _flash_tween: Tween = null
var _dim_tween: Tween = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rng.seed = 777


func _ready() -> void:
	# Anchors ТУТ (в дереве) — грабли M6B (FULL_RECT вне дерева раздувает rect).
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_effect_rects()


## Виньетка/вспышка/затемнение — lazily в _ready (текстуры могут отсутствовать).
func _build_effect_rects() -> void:
	var vignette_tex := AssetCatalog.vignette_texture()
	if vignette_tex != null:
		_vignette_rect = TextureRect.new()
		_vignette_rect.texture = vignette_tex
		_vignette_rect.stretch_mode = TextureRect.STRETCH_SCALE
		_vignette_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_vignette_rect.modulate = Color(0.85, 0.25, 0.25, 0.0)
		add_child(_vignette_rect)
	_flash_rect = ColorRect.new()
	_flash_rect.color = Color(1, 1, 1, 0)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_flash_rect)
	_dim_rect = ColorRect.new()
	_dim_rect.color = Color(0, 0, 0, 0)
	_dim_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim_rect)


# ============================================================================
# Чистые функции (тесты)
# ============================================================================

## Количество частиц с учётом reduce_motion (11.6: x0.5, округление вверх).
static func reduced_count(count: int, reduce_motion: bool) -> int:
	if reduce_motion:
		return int(ceil(float(count) * REDUCE_MOTION_FACTOR))
	return count


# ============================================================================
# Частицы (12.3: пыль 4-8 px, искры, обломки; <= 64 активных — 12.6)
# ============================================================================

## Взрыв частиц в точке (координаты сцены). kind: dust/spark/debris/confetti.
## color — основной цвет (обломки: список цветов — по палитре фигуры).
func burst(pos: Vector2, kind: String, count: int, color: Color = Color.WHITE) -> void:
	var n := reduced_count(count, _reduce_motion())
	for i in n:
		_spawn_particle(kind, pos, color)
	_cap_particles()
	if is_inside_tree():
		queue_redraw()


## Взрыв с выбором цвета из списка (обломки белой/чёрной фигуры).
func burst_colors(pos: Vector2, kind: String, count: int, colors: Array) -> void:
	var n := reduced_count(count, _reduce_motion())
	for i in n:
		var color: Color = colors[_rng.randi_range(0, colors.size() - 1)]
		_spawn_particle(kind, pos, color)
	_cap_particles()
	if is_inside_tree():
		queue_redraw()


func _spawn_particle(kind: String, pos: Vector2, color: Color) -> void:
	var p := {}
	match kind:
		"spark":
			var angle := _rng.randf() * TAU
			var speed := _rng.randf_range(90.0, 220.0)
			p["pos"] = pos
			p["vel"] = Vector2(cos(angle), sin(angle)) * speed
			p["gravity"] = 60.0
			p["life"] = _rng.randf_range(0.2, 0.4)
			p["size"] = _rng.randf_range(3.0, 6.0)
		"debris":
			p["pos"] = pos
			p["vel"] = Vector2(_rng.randf_range(-140.0, 140.0), _rng.randf_range(-180.0, -40.0))
			p["gravity"] = 320.0
			p["life"] = _rng.randf_range(0.3, 0.55)
			p["size"] = _rng.randf_range(5.0, 9.0)
		"confetti":
			p["pos"] = Vector2(_rng.randf_range(BOARD_RECT.position.x, BOARD_RECT.end.x), _rng.randf_range(-20.0, 60.0))
			p["vel"] = Vector2(_rng.randf_range(-30.0, 30.0), _rng.randf_range(40.0, 90.0))
			p["gravity"] = 60.0
			p["life"] = _rng.randf_range(1.0, 1.8)
			p["size"] = _rng.randf_range(4.0, 8.0)
		_:
			# Пыль: лёгкие-square 4-8 px, upwards + гравитация (12.3).
			p["pos"] = pos
			p["vel"] = Vector2(_rng.randf_range(-40.0, 40.0), _rng.randf_range(-80.0, -20.0))
			p["gravity"] = 160.0
			p["life"] = _rng.randf_range(0.35, 0.6)
			p["size"] = _rng.randf_range(4.0, 8.0)
	p["color"] = color
	p["max_life"] = p["life"]
	p["tex_kind"] = "spark" if kind == "spark" else "dust"
	_particles.append(p)


## Лимит 64 (12.6): старые частицы вытесняются (серия взрывов не растит пул).
func _cap_particles() -> void:
	while _particles.size() > MAX_PARTICLES:
		_particles.pop_front()


## Количество активных частиц (тесты: <= 64).
func particle_count() -> int:
	return _particles.size()


func _process(delta: float) -> void:
	var active := false
	if not _particles.is_empty():
		var i := _particles.size() - 1
		while i >= 0:
			var p: Dictionary = _particles[i]
			var life := float(p["life"]) - delta
			if life <= 0.0:
				_particles.remove_at(i)
			else:
				var vel: Vector2 = p["vel"] + Vector2.DOWN * float(p["gravity"]) * delta
				var pos: Vector2 = p["pos"] + vel * delta
				p["life"] = life
				p["vel"] = vel
				p["pos"] = pos
				active = true
			i -= 1
	_update_shake(delta)
	if active or _shake_duration > 0.0:
		queue_redraw()


func _draw() -> void:
	for p_variant in _particles:
		var p: Dictionary = p_variant
		var pos: Vector2 = p["pos"]
		var size: float = p["size"]
		var color: Color = p["color"]
		var alpha := clampf(float(p["life"]) / float(p["max_life"]), 0.0, 1.0)
		var tex: Texture2D = AssetCatalog.particle_texture(str(p["tex_kind"]))
		var rect := Rect2(pos - Vector2(size, size) * 0.5, Vector2(size, size))
		if tex != null:
			draw_texture_rect(tex, rect, false, Color(color, alpha))
		else:
			draw_rect(rect, Color(color, alpha))


# ============================================================================
# Тряска доски (12.3/12.6: контейнер доски, НЕ UI; reduce_motion -> 0)
# ============================================================================

## Тряска: amp px, duration c. Смещается shake_target.position вокруг базовой
## позиции; по окончании — точно в базовую точку.
func shake(amp: float, duration: float) -> void:
	if _reduce_motion() or amp <= 0.0 or shake_target == null:
		return
	_shake_amp = amp
	_shake_duration = duration
	_shake_time = 0.0
	_shake_base = shake_target.position


func _update_shake(delta: float) -> void:
	if _shake_duration <= 0.0:
		return
	_shake_time += delta
	if shake_target == null or not is_instance_valid(shake_target):
		_reset_shake()
		return
	if _shake_time >= _shake_duration:
		shake_target.position = _shake_base
		_reset_shake()
		return
	var k := 1.0 - _shake_time / _shake_duration
	var offset := Vector2(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)) * _shake_amp * k
	shake_target.position = _shake_base + offset


func _reset_shake() -> void:
	_shake_duration = 0.0
	_shake_amp = 0.0
	_shake_time = 0.0


# ============================================================================
# Виньетка / вспышки / затемнение / текст (12.3)
# ============================================================================

## Пульс виньетки шаха 0.35 c (12.3). reduce_motion: без пульсации —
## ровное появление/исчезание (11.6).
func vignette_pulse(duration: float = 0.35) -> void:
	if _vignette_rect == null:
		return
	if _vignette_tween != null and _vignette_tween.is_valid():
		_vignette_tween.kill()
	_vignette_rect.modulate.a = 0.0
	_vignette_tween = create_tween()
	if _reduce_motion():
		_vignette_tween.tween_property(_vignette_rect, "modulate:a", 0.35, 0.12)
		_vignette_tween.tween_property(_vignette_rect, "modulate:a", 0.0, maxf(duration - 0.12, 0.05))
	else:
		# Двойной импульс (пульсация) за duration.
		_vignette_tween.tween_property(_vignette_rect, "modulate:a", 0.75, 0.09)
		_vignette_tween.tween_property(_vignette_rect, "modulate:a", 0.25, 0.08)
		_vignette_tween.tween_property(_vignette_rect, "modulate:a", 0.6, 0.08)
		_vignette_tween.tween_property(_vignette_rect, "modulate:a", 0.0, maxf(duration - 0.25, 0.05))


## Белая (или цветная) вспышка на весь слой: peak alpha, duration c.
func flash(color: Color = Color.WHITE, duration: float = 0.2, peak: float = 0.6) -> void:
	if _flash_rect == null:
		return
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_rect.color = Color(color.r, color.g, color.b, peak)
	_flash_tween = create_tween()
	_flash_tween.tween_property(_flash_rect, "color:a", 0.0, duration)


## Радиальная вспышка в точке (взятие/превращение): текстура flash или квадрат.
func flash_at(pos: Vector2, color: Color = Color.WHITE, size: float = 96.0, duration: float = 0.18) -> void:
	var tex := AssetCatalog.flash_texture()
	var node: Control = null
	if tex != null:
		var rect := TextureRect.new()
		rect.texture = tex
		rect.size = Vector2(size, size)
		rect.position = pos - Vector2(size, size) * 0.5
		rect.pivot_offset = Vector2(size, size) * 0.5
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.modulate = Color(color, 0.9)
		node = rect
	else:
		var rect := ColorRect.new()
		rect.color = Color(color, 0.7)
		rect.size = Vector2(size, size)
		rect.position = pos - Vector2(size, size) * 0.5
		rect.pivot_offset = Vector2(size, size) * 0.5
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		node = rect
	add_child(node)
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(node, "scale", Vector2.ONE * 1.5, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(node, "modulate:a", 0.0, duration)
	tween.chain().tween_callback(node.queue_free)


## Затемнение слоя (мат/поражение): alpha, duration c.
func darken(alpha: float, duration: float = 0.5) -> void:
	if _dim_rect == null:
		return
	if _dim_tween != null and _dim_tween.is_valid():
		_dim_tween.kill()
	_dim_tween = create_tween()
	_dim_tween.tween_property(_dim_rect, "color:a", alpha, duration)


## Сброс затемнения (новый бой/фаза).
func undarken(duration: float = 0.3) -> void:
	if _dim_rect == null:
		return
	if _dim_tween != null and _dim_tween.is_valid():
		_dim_tween.kill()
	_dim_tween = create_tween()
	_dim_tween.tween_property(_dim_rect, "color:a", 0.0, duration)


## Всплывающий текст («Шах!»/«Мат!»): подъём + затухание, затем queue_free.
func float_text(text: String, pos: Vector2, color: Color = UiTheme.DANGER, font_size: int = 28) -> void:
	var label := Label.new()
	label.text = text
	label.position = pos - Vector2(60, 16)
	label.size = Vector2(120, 32)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", UiTheme.title_font())
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "position:y", label.position.y - 36.0, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, 0.7).set_delay(0.25)
	tween.chain().tween_callback(label.queue_free)


func _reduce_motion() -> bool:
	var loop := Engine.get_main_loop()
	if loop is SceneTree:
		var settings: Node = (loop as SceneTree).root.get_node_or_null("Settings")
		if settings != null:
			return bool(settings.get_setting(Settings.KEY_REDUCE_MOTION))
	return false