# tools/gen_placeholders.gd
# Генератор плейсхолдер-ассетов M7 (SPECIFICATION.md, 12.2/12.5). Запуск:
#   godot --headless --path . --script res://tools/gen_placeholders.gd
# Создаёт ВСЕ обязательные ассеты процедурно (CC0, заменяемые без правок кода —
# AssetCatalog file-first):
#   - 12 спрайтов фигур 40×40 (PieceArt-силуэты) -> assets/pieces/;
#   - тайлы доски 80×80 (лёгкая пиксельная фактура) -> assets/board/;
#   - 30 иконок способностей 32×32 + 3 иконки типов 16×16 -> assets/ui/;
#   - UI 9-slice текстуры 32×32 (панели/кнопки 4 состояния+фокус/карточки/
#     XP/вкладки/печать/рамка/оверлей закрытой) -> assets/ui/textures/;
#   - фон карты 440×540 + 4 узла-медальона 48×48 -> assets/map/;
#   - частицы: пыль/искра 8×8, вспышка 32×32, виньетка 256×256 -> assets/particles/;
#   - SFX: 26 WAV 16-bit 44.1 kHz mono -> assets/audio/sfx/;
#   - музыка: 4 лупа ~10 c WAV -> assets/audio/music/ (loop выставляется в
#     коде AudioStreamWAV.loop_mode — у Godot 4 нет кодировщика OGG).
# Детерминированность: фиксированный seed шума (повторный запуск = те же файлы).
extends SceneTree

const SR := 44100
const TAU := 6.283185307179586
const PIECE_TYPES: Array[StringName] = [&"king", &"queen", &"rook", &"bishop", &"knight", &"pawn"]

var _rng := RandomNumberGenerator.new()


## Цвета типов способностей — копия AbilityCard.kind_color (инструмент не
## зависит от UI-цепочки AbilityCard -> UiFactory -> ContentDB: в --script
## режиме идентификаторы автозагрузок на этапе компиляции недоступны).
func _kind_color(kind: String) -> Color:
	match kind:
		"active":
			return Color("#8e6bbf")
		"passive":
			return Color("#6faf6a")
		"trigger":
			return Color("#e6b450")
	return Color("#b9a78c")


func _initialize() -> void:
	_rng.seed = 20261225
	var dirs := [
		"res://assets/pieces", "res://assets/board", "res://assets/ui/abilities",
		"res://assets/ui/kinds", "res://assets/ui/textures", "res://assets/map",
		"res://assets/particles", "res://assets/audio/sfx", "res://assets/audio/music",
	]
	for dir_path in dirs:
		DirAccess.make_dir_recursive_absolute(dir_path)
	_gen_pieces()
	_gen_board_tiles()
	_gen_ability_icons()
	_gen_kind_icons()
	_gen_ui_textures()
	_gen_map()
	_gen_particles()
	_gen_sfx()
	_gen_music()
	print("GEN PLACEHOLDERS: done (pieces/tiles/icons/ui/map/particles/sfx/music)")
	quit(0)


# ============================================================================
# Изображения
# ============================================================================

func _img(w: int, h: int) -> Image:
	return Image.create(w, h, false, Image.FORMAT_RGBA8)


func _fill_rect(img: Image, x: int, y: int, w: int, h: int, color: Color) -> void:
	img.fill_rect(Rect2i(x, y, w, h), color)


func _gen_pieces() -> void:
	for type: StringName in PIECE_TYPES:
		for white in [true, false]:
			var image := PieceArt.build_image(type, white)
			var path := "res://assets/pieces/%s_%s.png" % ["w" if white else "b", str(type)]
			image.save_png(path)


func _gen_board_tiles() -> void:
	# Тайлы 80×80: база + лёгкая пиксельная фактура (случайные пиксели ±6%) +
	# тонкая внутренняя тень по краю (12.2: «лёгкая пиксельная фактура»).
	for light in [true, false]:
		var base := Color("#eadfc8") if light else Color("#8a6a52")
		var img := _img(80, 80)
		img.fill(base)
		for y in 80:
			for x in 80:
				if _rng.randf() < 0.06:
					img.set_pixel(x, y, base.lightened(_rng.randf_range(-0.06, 0.06)))
		var edge := Color(0, 0, 0, 0.07)
		_fill_rect(img, 0, 0, 80, 1, edge)
		_fill_rect(img, 0, 79, 80, 1, edge)
		_fill_rect(img, 0, 0, 1, 80, edge)
		_fill_rect(img, 79, 0, 1, 80, edge)
		img.save_png("res://assets/board/tile_%s.png" % ("light" if light else "dark"))


func _gen_ability_icons() -> void:
	# 32×32: тёмная подложка + рамка цвета типа + силуэт фигуры (даунсэмпл
	# PieceArt 40×40 -> 20×20, Nearest) + бейдж типа (ромб/круг/«!»).
	var records: Array = _load_abilities_json()
	for record_variant in records:
		var record: Dictionary = record_variant
		var id := str(record.get("id", ""))
		var hero := str(record.get("hero", "king"))
		var kind := str(record.get("kind", "active"))
		var kind_color := _kind_color(kind)
		var img := _img(32, 32)
		img.fill(Color("#1e1826"))
		# Срезанные углы (пиксель-стиль) + рамка типа.
		for i in 3:
			img.set_pixel(i, i, Color(0, 0, 0, 0))
			img.set_pixel(31 - i, i, Color(0, 0, 0, 0))
			img.set_pixel(i, 31 - i, Color(0, 0, 0, 0))
			img.set_pixel(31 - i, 31 - i, Color(0, 0, 0, 0))
		_fill_rect(img, 3, 0, 26, 1, kind_color)
		_fill_rect(img, 3, 31, 26, 1, kind_color)
		_fill_rect(img, 0, 3, 1, 26, kind_color)
		_fill_rect(img, 31, 3, 1, 26, kind_color)
		# Силуэт фигуры: 40×40 -> 20×20 (выборка каждого 2-го пикселя = блок 2×2).
		var piece := PieceArt.build_image(StringName(hero), true)
		for y in 20:
			for x in 20:
				var color := piece.get_pixel(x * 2, y * 2)
				if color.a > 0.0:
					img.set_pixel(6 + x, 5 + y, color)
		# Бейдж типа 10×10 (справа снизу): тёмная подложка + символ цвета типа.
		_fill_rect(img, 21, 21, 10, 10, Color("#15121a"))
		_draw_kind_symbol(img, 21, 21, 10, 10, kind, kind_color)
		img.save_png("res://assets/ui/abilities/%s.png" % id)


func _gen_kind_icons() -> void:
	# 16×16: символ типа на прозрачном фоне (AbilityCard: иконка рядом с названием).
	for kind in ["active", "passive", "trigger"]:
		var color := _kind_color(kind)
		var img := _img(16, 16)
		img.fill(Color(0, 0, 0, 0))
		_draw_kind_symbol(img, 3, 3, 10, 10, kind, color)
		img.save_png("res://assets/ui/kinds/%s.png" % kind)


## Символ типа в прямоугольнике (x, y, w, h): активная — ромб, пассивная —
## круг, триггер — «!». Форма != цвет (11.6).
func _draw_kind_symbol(img: Image, x: int, y: int, w: int, h: int, kind: String, color: Color) -> void:
	var cx := x + w * 0.5
	var cy := y + h * 0.5
	match kind:
		"active":
			for dy in h:
				for dx in w:
					var d := absf(float(dx) - w * 0.5 + 0.5) + absf(float(dy) - h * 0.5 + 0.5)
					if d <= w * 0.42:
						img.set_pixel(x + dx, y + dy, color)
		"passive":
			for dy in h:
				for dx in w:
					var d := Vector2(float(dx) - w * 0.5 + 0.5, float(dy) - h * 0.5 + 0.5).length()
					if d <= w * 0.42:
						img.set_pixel(x + dx, y + dy, color)
		_:
			# «!» — вертикальная линия + точка.
			_fill_rect(img, x + int(w * 0.5) - 1, y + 1, 2, h - 4, color)
			_fill_rect(img, x + int(w * 0.5) - 1, y + h - 2, 2, 2, color)


func _gen_ui_textures() -> void:
	# 9-slice 32×32, поле 8 px (UiTheme.texture_margin). 2 px рамка + внутренняя
	# тень 1 px — «чunky» пиксель-рамка под стиль 12.1.
	var tex_dir := "res://assets/ui/textures/"
	_nine_slice(tex_dir + "panel.png", Color("#2a2233"), Color(1, 1, 1, 0.14))
	_nine_slice(tex_dir + "card.png", Color("#2a2233"), Color("#8e6bbf"))
	_nine_slice(tex_dir + "row.png", Color("#241d2e"), Color(1, 1, 1, 0.08))
	_nine_slice(tex_dir + "button_normal.png", Color("#2a2233"), Color("#5a4370"))
	_nine_slice(tex_dir + "button_hover.png", Color("#3a2f49"), Color("#e6b450"))
	_nine_slice(tex_dir + "button_pressed.png", Color("#221b2a"), Color("#e6b450"))
	_nine_slice(tex_dir + "button_disabled.png", Color("#1e1826"), Color(1, 1, 1, 0.08))
	_nine_slice(tex_dir + "button_focus.png", Color(0, 0, 0, 0), Color("#e6b450"))
	_nine_slice(tex_dir + "frame.png", Color("#2a2233"), Color("#e6b450"))
	_nine_slice(tex_dir + "seal.png", Color("#e6b450"), Color("#d9a441"))
	_nine_slice(tex_dir + "tab.png", Color("#221b2a"), Color(1, 1, 1, 0.08))
	_nine_slice(tex_dir + "tab_active.png", Color("#2a2233"), Color(1, 1, 1, 0.10), Color("#e6b450"), 3)
	_nine_slice(tex_dir + "locked.png", Color(0, 0, 0, 0.35), Color(0, 0, 0, 0))
	# Полосы XP.
	var bg := _img(32, 32)
	bg.fill(Color("#15121a"))
	bg.save_png(tex_dir + "xp_bar_bg.png")
	var fill := _img(32, 32)
	fill.fill(Color("#e6b450"))
	_fill_rect(fill, 0, 0, 32, 2, Color("#e6b450").lightened(0.25))
	_fill_rect(fill, 0, 30, 32, 2, Color("#e6b450").darkened(0.2))
	fill.save_png(tex_dir + "xp_bar_fill.png")


## 9-slice 32×32: база + рамка 2 px + внутренняя тень; опциональная нижняя
## полоса (вкладка «активна» — золотая линия 3 px, 12.1). Прозрачная рамка/
## база пропускаются (fill с alpha=0 затёр бы подложку).
func _nine_slice(path: String, base: Color, border: Color, bottom_bar := Color(0, 0, 0, 0), bottom_h := 0) -> void:
	var img := _img(32, 32)
	if base.a > 0.0:
		img.fill(base)
	else:
		img.fill(Color(0, 0, 0, 0))
	if border.a > 0.0:
		_fill_rect(img, 0, 0, 32, 1, border)
		_fill_rect(img, 0, 31, 32, 1, border)
		_fill_rect(img, 0, 0, 1, 32, border)
		_fill_rect(img, 31, 0, 1, 32, border)
		if base.a > 0.0:
			_fill_rect(img, 1, 29, 30, 1, Color(0, 0, 0, 0.18))
			_fill_rect(img, 1, 2, 1, 27, Color(0, 0, 0, 0.10))
			_fill_rect(img, 30, 2, 1, 27, Color(0, 0, 0, 0.10))
	if bottom_h > 0:
		_fill_rect(img, 0, 32 - bottom_h, 32, bottom_h, bottom_bar)
	img.save_png(path)


func _gen_map() -> void:
	# Фон 440×540: тёмное дерево — доски (вертикальные планки) + шум + виньетка.
	var img := _img(440, 540)
	var base := Color("#241c2b")
	img.fill(base)
	for plank in 8:
		var x0 := plank * 55
		var shade := base.lightened(_rng.randf_range(-0.03, 0.03))
		_fill_rect(img, x0, 0, 55, 540, shade)
		_fill_rect(img, x0, 0, 1, 540, Color(0, 0, 0, 0.30))
		_fill_rect(img, x0 + 1, 0, 1, 540, Color(1, 1, 1, 0.03))
	for y in 540:
		for x in 440:
			if _rng.randf() < 0.02:
				img.set_pixel(x, y, base.lightened(_rng.randf_range(-0.08, 0.08)))
	# Виньетка: затемнение к краям.
	for y in 540:
		for x in 440:
			var d := Vector2(x - 220.0, y - 270.0).length() / 320.0
			var k := clampf(1.0 - d * 0.35, 0.62, 1.0)
			img.set_pixel(x, y, img.get_pixel(x, y) * Color(k, k, k, 1.0))
	img.save_png("res://assets/map/background.png")
	# Узлы-медальоны 48×48 по состояниям (12.2).
	var states := {
		"unvisited": [Color("#332b40"), Color(1, 1, 1, 0.12)],
		"available": [Color("#735c2e"), Color("#e6b450")],
		"current": [Color("#9e7a33"), Color("#eadfc8")],
		"visited": [Color("#292133"), Color("#b9a78c")],
	}
	for state in states.keys():
		var colors: Array = states[state]
		var node := _img(48, 48)
		node.fill(Color(0, 0, 0, 0))
		for y in 48:
			for x in 48:
				var d := Vector2(x - 24.0, y - 24.0).length()
				if d <= 21.0:
					node.set_pixel(x, y, colors[0])
				elif d <= 23.0:
					node.set_pixel(x, y, colors[1])
		# Внутренняя тень для объёма.
		for y in 48:
			for x in 48:
				var d := Vector2(x - 24.0, y - 24.0).length()
				if d > 17.0 and d <= 21.0:
					node.set_pixel(x, y, node.get_pixel(x, y).darkened(0.18))
		node.save_png("res://assets/map/node_%s.png" % state)


func _gen_particles() -> void:
	# Пылинка 8×8: мягкий квадрат (центр 1.0, края 0.55) — tint в коде.
	var dust := _img(8, 8)
	dust.fill(Color(0, 0, 0, 0))
	for y in 8:
		for x in 8:
			var d := Vector2(x - 4.0, y - 4.0).length()
			if d <= 2.2:
				dust.set_pixel(x, y, Color(1, 1, 1, 1.0))
			elif d <= 4.0:
				dust.set_pixel(x, y, Color(1, 1, 1, 0.55))
	dust.save_png("res://assets/particles/dust.png")
	# Искра 8×8: яркий центр + лучи.
	var spark := _img(8, 8)
	spark.fill(Color(0, 0, 0, 0))
	_fill_rect(spark, 3, 2, 2, 4, Color(1, 1, 1, 1.0))
	_fill_rect(spark, 2, 3, 4, 2, Color(1, 1, 1, 1.0))
	_fill_rect(spark, 3, 0, 2, 1, Color(1, 1, 1, 0.5))
	_fill_rect(spark, 3, 7, 2, 1, Color(1, 1, 1, 0.5))
	_fill_rect(spark, 0, 3, 1, 2, Color(1, 1, 1, 0.5))
	_fill_rect(spark, 7, 3, 1, 2, Color(1, 1, 1, 0.5))
	spark.save_png("res://assets/particles/spark.png")
	# Вспышка 32×32: радиальный градиент (белый -> прозрачный).
	var flash := _img(32, 32)
	flash.fill(Color(0, 0, 0, 0))
	for y in 32:
		for x in 32:
			var d := Vector2(x - 16.0, y - 16.0).length() / 16.0
			if d <= 1.0:
				flash.set_pixel(x, y, Color(1, 1, 1, pow(1.0 - d, 1.5)))
	flash.save_png("res://assets/particles/flash.png")
	# Виньетка 256×256: прозрачный центр -> тёмные края (tint красный в коде).
	var vignette := _img(256, 256)
	vignette.fill(Color(0, 0, 0, 0))
	for y in 256:
		for x in 256:
			var d := Vector2(x - 128.0, y - 128.0).length() / 128.0
			var t := clampf((d - 0.45) / 0.55, 0.0, 1.0)
			if t > 0.0:
				vignette.set_pixel(x, y, Color(1, 1, 1, pow(t, 1.6) * 0.9))
	vignette.save_png("res://assets/particles/vignette.png")


# ============================================================================
# Звук: синтез + WAV
# ============================================================================

func _tone(freq: float, dur: float, amp: float, decay: float = 6.0, harm: float = 0.0) -> PackedFloat32Array:
	var n := int(dur * SR)
	var out := PackedFloat32Array()
	out.resize(n)
	var attack_n := maxi(int(0.004 * SR), 1)
	for i in n:
		var t := float(i) / SR
		var v := sin(TAU * freq * t)
		if harm > 0.0:
			v += harm * sin(TAU * freq * 2.0 * t)
		var env := clampf(float(i) / attack_n, 0.0, 1.0) * exp(-decay * t / maxf(dur, 0.001) * 3.0)
		out[i] = v * amp * env
	return out


## Тон со свипом частоты f0 -> f1 (пикап/дроп/захват/свип обмена).
func _glide(f0: float, f1: float, dur: float, amp: float, decay: float = 6.0) -> PackedFloat32Array:
	var n := int(dur * SR)
	var out := PackedFloat32Array()
	out.resize(n)
	var attack_n := maxi(int(0.004 * SR), 1)
	var phase := 0.0
	for i in n:
		var t := float(i) / SR
		var k := t / maxf(dur, 0.001)
		var freq := lerpf(f0, f1, k)
		phase += TAU * freq / SR
		var env := clampf(float(i) / attack_n, 0.0, 1.0) * exp(-decay * k * 3.0)
		out[i] = sin(phase) * amp * env
	return out


func _noise(dur: float, amp: float, decay: float = 8.0) -> PackedFloat32Array:
	var n := int(dur * SR)
	var out := PackedFloat32Array()
	out.resize(n)
	var attack_n := maxi(int(0.002 * SR), 1)
	for i in n:
		var t := float(i) / SR
		var env := clampf(float(i) / attack_n, 0.0, 1.0) * exp(-decay * t / maxf(dur, 0.001) * 3.0)
		out[i] = _rng.randf_range(-1.0, 1.0) * amp * env
	return out


## Наложение двух буферов (максимум по модулю, клип при записи).
func _mix(a: PackedFloat32Array, b: PackedFloat32Array) -> PackedFloat32Array:
	var n := maxi(a.size(), b.size())
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var va := a[i] if i < a.size() else 0.0
		var vb := b[i] if i < b.size() else 0.0
		out[i] = va + vb
	return out


## Последовательное склеивание (арпеджио/фанафары).
func _concat(parts: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for part_variant in parts:
		var part: PackedFloat32Array = part_variant
		for s in part:
			out.append(s)
	return out


## Тишина в начале (удары/аккорды с задержкой).
func _pad(part: PackedFloat32Array, silent_s: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(silent_s * SR))
	for s in part:
		out.append(s)
	return out


func _write_wav(path: String, samples: PackedFloat32Array) -> void:
	var data_size := samples.size() * 2
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("gen: не удалось создать %s" % path)
		return
	file.store_buffer("RIFF".to_ascii_buffer())
	file.store_32(36 + data_size)
	file.store_buffer("WAVE".to_ascii_buffer())
	file.store_buffer("fmt ".to_ascii_buffer())
	file.store_32(16)
	file.store_16(1)
	file.store_16(1)
	file.store_32(SR)
	file.store_32(SR * 2)
	file.store_16(2)
	file.store_16(16)
	file.store_buffer("data".to_ascii_buffer())
	file.store_32(data_size)
	for s in samples:
		file.store_16(int(clampf(s, -1.0, 1.0) * 32767.0))
	file.close()


func _gen_sfx() -> void:
	var dir := "res://assets/audio/sfx/"
	# Интерфейс.
	_write_wav(dir + "ui_click.wav", _mix(_noise(0.03, 0.30, 12.0), _tone(1800, 0.02, 0.14, 10.0)))
	_write_wav(dir + "ui_hover.wav", _mix(_noise(0.012, 0.10, 14.0), _tone(2600, 0.01, 0.05, 12.0)))
	_write_wav(dir + "ui_back.wav", _concat([_tone(520, 0.06, 0.26, 7.0), _tone(360, 0.09, 0.26, 6.0)]))
	# Пикап ×3 (восходящий блип, разные высоты).
	_write_wav(dir + "pickup_1.wav", _glide(320, 640, 0.07, 0.36))
	_write_wav(dir + "pickup_2.wav", _glide(360, 720, 0.07, 0.36))
	_write_wav(dir + "pickup_3.wav", _glide(280, 560, 0.07, 0.36))
	# Дроп ×3 (глухой удар + щелчок).
	_write_wav(dir + "drop_1.wav", _mix(_tone(150, 0.06, 0.40, 9.0), _noise(0.015, 0.16, 12.0)))
	_write_wav(dir + "drop_2.wav", _mix(_tone(165, 0.06, 0.40, 9.0), _noise(0.015, 0.16, 12.0)))
	_write_wav(dir + "drop_3.wav", _mix(_tone(140, 0.06, 0.40, 9.0), _noise(0.015, 0.16, 12.0)))
	# Захват ×3 (шумовой удар + нисходящий тон).
	_write_wav(dir + "capture_1.wav", _mix(_noise(0.12, 0.42, 9.0), _glide(220, 90, 0.14, 0.38)))
	_write_wav(dir + "capture_2.wav", _mix(_noise(0.12, 0.40, 9.0), _glide(200, 80, 0.14, 0.38)))
	_write_wav(dir + "capture_3.wav", _mix(_noise(0.12, 0.46, 9.0), _glide(240, 95, 0.14, 0.38)))
	# Тяжёлый захват (ферзь/ладья).
	_write_wav(dir + "capture_heavy.wav", _mix(_mix(_noise(0.22, 0.50, 7.0), _glide(120, 50, 0.25, 0.46)), _tone(60, 0.25, 0.28, 6.0)))
	# Нелегально (диссонансный buzz).
	_write_wav(dir + "invalid.wav", _mix(_tone(110, 0.12, 0.30, 4.0, 0.6), _tone(113, 0.12, 0.18, 4.0)))
	# Шах (два тревожных тона).
	_write_wav(dir + "check.wav", _concat([_tone(880, 0.09, 0.36, 5.0), _tone(660, 0.12, 0.36, 5.0)]))
	# Мат (низкий аккорд + шумовой обвал).
	_write_wav(dir + "checkmate.wav", _mix(_mix(_tone(110, 0.40, 0.34, 4.0), _tone(165, 0.40, 0.28, 4.0)), _mix(_tone(220, 0.40, 0.22, 4.0), _noise(0.30, 0.36, 6.0))))
	# Спецход (восходящее арпеджио с блеском).
	_write_wav(dir + "special_move.wav", _concat([_tone(420, 0.06, 0.28, 6.0), _tone(630, 0.06, 0.28, 6.0), _tone(840, 0.09, 0.30, 5.0, 0.3)]))
	# Обмен (свип-шум + подъём тона).
	_write_wav(dir + "swap.wav", _mix(_noise(0.18, 0.26, 5.0), _glide(300, 520, 0.18, 0.20)))
	# Превращение (4 восходящих тона).
	_write_wav(dir + "promote.wav", _concat([_tone(330, 0.06, 0.34, 6.0), _tone(440, 0.06, 0.34, 6.0), _tone(550, 0.06, 0.34, 6.0), _tone(740, 0.10, 0.36, 5.0, 0.2)]))
	# Уровень (яркое арпеджио 5 тонов + мерцание).
	_write_wav(dir + "level_up.wav", _concat([
		_tone(440, 0.06, 0.32, 6.0, 0.2), _tone(550, 0.06, 0.32, 6.0, 0.2),
		_tone(660, 0.06, 0.32, 6.0, 0.2), _tone(880, 0.06, 0.34, 6.0, 0.2),
		_tone(1100, 0.12, 0.36, 5.0, 0.25), _noise(0.06, 0.08, 8.0),
	]))
	# Выбор карточки (поп + перезвон).
	_write_wav(dir + "card_pick.wav", _mix(_noise(0.02, 0.18, 12.0), _tone(820, 0.08, 0.32, 7.0)))
	# Подвиг (фанафар 3 тона + мерцание).
	_write_wav(dir + "achievement_unlock.wav", _concat([
		_tone(520, 0.10, 0.38, 5.0), _tone(660, 0.10, 0.38, 5.0),
		_tone(880, 0.16, 0.40, 4.0, 0.25), _pad(_noise(0.08, 0.10, 7.0), 0.10),
	]))
	# Победа (арпеджио мажорного аккорда + финальный аккорд).
	_write_wav(dir + "victory.wav", _concat([
		_tone(440, 0.12, 0.34, 4.0), _tone(550, 0.12, 0.34, 4.0),
		_tone(660, 0.12, 0.34, 4.0), _tone(880, 0.16, 0.36, 3.5, 0.2),
		_pad(_mix(_mix(_tone(440, 0.40, 0.30, 3.0), _tone(550, 0.40, 0.26, 3.0)), _mix(_tone(660, 0.40, 0.24, 3.0), _tone(880, 0.40, 0.22, 3.0))), 0.16),
	]))
	# Поражение (нисходящий минор).
	_write_wav(dir + "defeat.wav", _concat([
		_tone(440, 0.18, 0.34, 4.0), _tone(392, 0.18, 0.34, 4.0),
		_tone(330, 0.18, 0.34, 4.0), _pad(_tone(220, 0.40, 0.36, 3.0), 0.18),
	]))
	# Босс-интро (тёмный дрон + удар).
	_write_wav(dir + "boss_intro.wav", _mix(_mix(_tone(55, 0.60, 0.36, 2.5), _tone(82.4, 0.60, 0.26, 2.5)), _pad(_noise(0.08, 0.36, 8.0), 0.0)))
	# Фаза босса (удар + мажорный аккорд).
	_write_wav(dir + "boss_phase.wav", _concat([
		_mix(_noise(0.10, 0.50, 7.0), _tone(65, 0.12, 0.42, 6.0)),
		_pad(_mix(_mix(_tone(220, 0.35, 0.32, 3.5), _tone(277, 0.35, 0.28, 3.5)), _tone(330, 0.35, 0.26, 3.5)), 0.10),
	]))


## Музыка: аддитивный секвенсор (ноты + бас-дрон + шумовые удары), ~10 c,
## фейд 5 мс на краях (бесщелчковый луп)._loop выставляется в AudioService.
func _gen_music() -> void:
	var dir := "res://assets/audio/music/"
	# Меню: спокойное арпеджио ля-минор + мягкий пад (bpm 72, 12 долей ~10 c).
	var menu := _music_buffer(10.0)
	_menu_notes(menu)
	_write_wav(dir + "menu.wav", _loop_fade(menu))
	# Карта: маршевый бас + мелодия восьмыми (bpm 96, 16 долей = 10 c).
	var map := _music_buffer(10.0)
	_map_notes(map)
	_write_wav(dir + "map.wav", _loop_fade(map))
	# Бой: напряжённые восьмые бас 110 + минорное арпеджио (bpm 128, 20 долей ~9.4 c).
	var battle := _music_buffer(9.4)
	_battle_notes(battle)
	_write_wav(dir + "battle.wav", _loop_fade(battle))
	# Босс: дрон 55/82 + удары + аккордовые стабы (bpm 84, 12 долей ~8.6 c).
	var boss := _music_buffer(8.6)
	_boss_notes(boss)
	_write_wav(dir + "boss.wav", _loop_fade(boss))


func _music_buffer(dur_s: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(dur_s * SR))
	return out


## Добавить ноту в буфер (синус + огибающая; harm — 2-я гармоника).
func _note(buf: PackedFloat32Array, freq: float, start_s: float, dur_s: float, amp: float, decay: float = 5.0, harm: float = 0.0) -> void:
	var start_i := int(start_s * SR)
	var n := int(dur_s * SR)
	var attack_n := maxi(int(0.01 * SR), 1)
	for i in n:
		var idx := start_i + i
		if idx < 0 or idx >= buf.size():
			continue
		var t := float(i) / SR
		var v := sin(TAU * freq * t)
		if harm > 0.0:
			v += harm * sin(TAU * freq * 2.0 * t)
		var env := clampf(float(i) / attack_n, 0.0, 1.0) * exp(-decay * t / maxf(dur_s, 0.001) * 2.0)
		buf[idx] += v * amp * env


## Шумовой удар в буфер (перкуссия).
func _hit(buf: PackedFloat32Array, start_s: float, dur_s: float, amp: float, decay: float = 8.0) -> void:
	var start_i := int(start_s * SR)
	var n := int(dur_s * SR)
	var attack_n := maxi(int(0.002 * SR), 1)
	for i in n:
		var idx := start_i + i
		if idx < 0 or idx >= buf.size():
			continue
		var t := float(i) / SR
		var env := clampf(float(i) / attack_n, 0.0, 1.0) * exp(-decay * t / maxf(dur_s, 0.001) * 3.0)
		buf[idx] += _rng.randf_range(-1.0, 1.0) * amp * env


## Фейд 5 мс на краях лупа (бесщелчковый стык).
func _loop_fade(buf: PackedFloat32Array) -> PackedFloat32Array:
	var fade_n := int(0.005 * SR)
	for i in fade_n:
		var k := float(i) / fade_n
		if i < buf.size():
			buf[i] *= k
		var j := buf.size() - 1 - i
		if j >= 0:
			buf[j] *= k
	return buf


func _menu_notes(buf: PackedFloat32Array) -> void:
	var beat := 60.0 / 72.0
	# Пад 110 Гц фоном (тихо, вся длительность).
	_note(buf, 110.0, 0.0, 9.8, 0.06, 1.2, 0.15)
	# Арпеджио Am: 220/261.6/329.6/440 — три круга, variations.
	for cycle in 3:
		var seq := [220.0, 261.6, 329.6, 440.0]
		if cycle == 2:
			seq = [220.0, 329.6, 440.0, 523.2]
		for i in 4:
			_note(buf, seq[i], beat * (cycle * 4.0 + i), beat * 0.9, 0.14, 3.0, 0.1)


func _map_notes(buf: PackedFloat32Array) -> void:
	var beat := 60.0 / 96.0
	for b in 16:
		_note(buf, 146.8, beat * b, beat * 0.8, 0.16, 6.0)
		_hit(buf, beat * b, 0.03, 0.05, 12.0)
	var melody := [293.6, 349.2, 440.0, 349.2, 293.6, 349.2, 440.0, 523.2]
	for i in 16:
		_note(buf, melody[i % melody.size()], beat * 0.5 * i + beat * 0.5, beat * 0.4, 0.10, 5.0, 0.1)


func _battle_notes(buf: PackedFloat32Array) -> void:
	var beat := 60.0 / 128.0
	for b in 20:
		# Бас-восьмые 110 Гц.
		_note(buf, 110.0, beat * 0.5 * (b * 2), beat * 0.4, 0.18, 7.0)
		_note(buf, 110.0, beat * 0.5 * (b * 2 + 1), beat * 0.4, 0.14, 7.0)
		if b % 4 == 2:
			_hit(buf, beat * b, 0.05, 0.10, 10.0)
	# Минорное арпеджио 220/261.6/329.6 восьмыми.
	var arp := [220.0, 261.6, 329.6, 261.6]
	for i in 40:
		_note(buf, arp[i % arp.size()], beat * 0.5 * i, beat * 0.45, 0.09, 5.0, 0.1)


func _boss_notes(buf: PackedFloat32Array) -> void:
	var beat := 60.0 / 84.0
	# Дрон 55 + 82.4 Гц (вся длительность).
	_note(buf, 55.0, 0.0, 8.4, 0.13, 1.0, 0.2)
	_note(buf, 82.4, 0.0, 8.4, 0.09, 1.0, 0.2)
	for b in 12:
		if b % 4 == 0:
			# Удар + низкий тон.
			_hit(buf, beat * b, 0.10, 0.22, 6.0)
			_note(buf, 55.0, beat * b, beat * 0.9, 0.26, 4.0)
		if b == 0 or b == 8:
			# Аккордовый стаб минор (164.8/196/246.9).
			_note(buf, 164.8, beat * b, beat * 1.8, 0.14, 2.5, 0.15)
			_note(buf, 196.0, beat * b, beat * 1.8, 0.12, 2.5, 0.15)
			_note(buf, 246.9, beat * b, beat * 1.8, 0.10, 2.5, 0.15)


# ============================================================================
# Данные
# ============================================================================

func _load_abilities_json() -> Array:
	var file := FileAccess.open("res://data/abilities.json", FileAccess.READ)
	if file == null:
		push_error("gen: не найден res://data/abilities.json")
		return []
	var text := file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Array:
		return parsed as Array
	push_error("gen: abilities.json — не массив")
	return []