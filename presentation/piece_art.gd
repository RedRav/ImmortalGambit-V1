# presentation/piece_art.gd
# PieceArt — процедурный пиксель-арт фигур (SPECIFICATION.md, 12.1–12.2; задача
# M6B). Заменяет внешние спрайты до M7: 6 силуэтов 20×20 (ручные ASCII-карты),
# текстура 40×40 (каждый источник-пиксель = блок 2×2) под масштаб 2× с
# фильтром Nearest (итого 80×80 — клетка). Симметричные фигуры хранятся
# половинками (10 символов) и зеркалируются кодом; конь — асимметричный,
# полными строками. Контуры 'D' добавляются АВТОМАТИЧЕСКИ: прозрачный пиксель,
# соседний (4-окрестность) с телом, становится контурным — читаемость на любых
# клетках без ручной обводки.
#
# Символы карт: '.' — прозрачно; 'M' — тело; 'S' — тень; 'A' — акцент
# (белые: золото; чёрные: «глаза»/рубы). Палитры — 12.1 (UiTheme):
#   белые: тело #F2E8D5, тень #B9A78C, акцент #D9A441, контур #15121A;
#   чёрные: тело #2B2630, тень #15121A, акцент #C44545, контур #15121A.
# AssetCatalog.piece_texture — файл-first (M7: кладём PNG без правок кода),
# иначе — силуэт отсюда.
class_name PieceArt
extends RefCounted

## Размер исходной карты (символов) и текстуры (px); TEX_SIZE = ART_SIZE * 2.
const ART_SIZE := 20
const TEX_SIZE := 40

## Палитры (12.1). Ключи — символы карт.
const WHITE_PALETTE := {
	"M": Color("#f2e8d5"),
	"S": Color("#b9a78c"),
	"A": Color("#d9a441"),
	"D": Color("#15121a"),
}
const BLACK_PALETTE := {
	"M": Color("#2b2630"),
	"S": Color("#15121a"),
	"A": Color("#c44545"),
	"D": Color("#15121a"),
}

## Кэши textures (ключ: "тип|цвет"); статический — общие для всех BoardView.
static var _texture_cache: Dictionary = {}

## Половинки симметричных фигур: 20 строк по 10 символов; полное поле =
## half + reverse(half) (центральная линия между колонками 9 и 10).
const HALF_MAPS := {
	"pawn": [
		"..........",
		"..........",
		"..........",
		"........MM",
		".......MMM",
		".......MMM",
		"........MM",
		"........MM",
		"........MM",
		".......MMM",
		"......MMMM",
		".....MMMMM",
		"....MMMMMM",
		"....MMMMMM",
		"....SSSSSS",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
	],
	"king": [
		"..........",
		"..........",
		"..........",
		".........A",
		".......AAA",
		".........A",
		".........A",
		"..MMMMMMMM",
		"..MMMMMMMM",
		".....MMMMM",
		".....MMMMM",
		"......MMMM",
		"......MMMM",
		"...MMMMMMM",
		"...SSSSSSS",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
	],
	"queen": [
		"..........",
		"..........",
		"..........",
		".........A",
		"..A...A..A",
		"..MM..MM.M",
		"..MM..MM.M",
		"..MMMMMMMM",
		"..MMMMMMMM",
		".....MMMMM",
		".....MMMMM",
		"......MMMM",
		"......MMMM",
		"...MMMMMMM",
		"...SSSSSSS",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
	],
	"rook": [
		"..........",
		"..........",
		"..........",
		"..........",
		"...MMM..MM",
		"...MMM..MM",
		"...MMMMMMM",
		"...MMMMMMM",
		".....MMMMM",
		".....MMMMM",
		".....MMMMM",
		"....MMMMMM",
		"...MMMMMMM",
		"...MMMMMMM",
		"...SSSSSSS",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
	],
	"bishop": [
		"..........",
		"..........",
		"..........",
		".........M",
		"........MS",
		".......MMS",
		"......MMMS",
		"......MMMS",
		".......MMM",
		".....MMMMM",
		".....MMMMM",
		"......MMMM",
		"......MMMM",
		"...MMMMMMM",
		"...SSSSSSS",
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
	],
}

## Асимметричные фигуры — полные строки 20 символов (конь смотрит влево:
## морда cols 4–7, ear сверху, грива 'S' справа, eye 'A').
const FULL_MAPS := {
	"knight": [
		"....................",
		"....................",
		".........MMMM.......",
		"........MMMMMM......",
		".......MMMMMMMM.....",
		"......MMAMMMMM......",
		".....MMMMMMMMSS.....",
		"...MMMMMMMMMMSS.....",
		"...MMMMMMMM.........",
		"....MMMMMMM.........",
		".......MMMSS........",
		".......MMMMSS.......",
		"......MMMMMSS.......",
		"......MMMMMSS.......",
		".....MMMMMMSS.......",
		"....MMMMMMMSS.......",
		"....MMMMMMMMMMMM....",
		"....SSSSSSSSSSSS....",
		"....................",
		"....................",
	],
}


## Полная карта 20×20 (PackedStringArray из 20 строк по 20 символов):
## половины зеркалятся, полные — как есть; неизвестный тип -> пустая карта
## (push_warning, без падения — дымовой тест/новый тип не роняют отрисовку).
static func pixel_map(type: StringName) -> PackedStringArray:
	var key := str(type)
	var result := PackedStringArray()
	if HALF_MAPS.has(key):
		var half: Array = HALF_MAPS[key]
		for row in half:
			var text: String = row
			var mirrored := ""
			for i in range(text.length() - 1, -1, -1):
				mirrored += text[i]
			result.append(text + mirrored)
		return result
	if FULL_MAPS.has(key):
		var full: Array = FULL_MAPS[key]
		for row in full:
			result.append(str(row))
		return result
	push_warning("PieceArt: неизвестный тип фигуры '%s' — пустая карта" % key)
	for i in ART_SIZE:
		result.append(".".repeat(ART_SIZE))
	return result


## Изображение 40×40 RGBA: пиксель карты (x, y) -> блок 2×2 (2x, 2y);
## контуры 'D' — прозрачные пиксели рядом с телом (4-окрестность).
static func build_image(type: StringName, white: bool) -> Image:
	var map := pixel_map(type)
	var palette: Dictionary = BLACK_PALETTE if not white else WHITE_PALETTE
	var image := Image.create(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	for y in ART_SIZE:
		var row: String = map[y]
		for x in ART_SIZE:
			var ch := row[x]
			var color := Color(0, 0, 0, 0)
			if ch != ".":
				color = palette[ch]
			elif _has_body_neighbor(map, x, y):
				color = palette["D"]
			if color.a > 0.0:
				image.fill_rect(Rect2i(x * 2, y * 2, 2, 2), color)
	return image


## Текстура фигуры (кэш на (тип, цвет)); фильтр Nearest задаёт PieceView.
static func texture(type: StringName, white: bool) -> Texture2D:
	var key := "%s|%s" % [str(type), "w" if white else "b"]
	if _texture_cache.has(key):
		return _texture_cache[key] as Texture2D
	var image := build_image(type, white)
	var texture := ImageTexture.create_from_image(image)
	_texture_cache[key] = texture
	return texture


## Есть ли тело ('M'/'S'/'A') в 4-окрестности клетки (для автоконтура).
static func _has_body_neighbor(map: PackedStringArray, x: int, y: int) -> bool:
	for candidate in [Vector2i(x - 1, y), Vector2i(x + 1, y), Vector2i(x, y - 1), Vector2i(x, y + 1)]:
		var cx := int(candidate.x)
		var cy := int(candidate.y)
		if cx < 0 or cy < 0 or cx >= ART_SIZE or cy >= ART_SIZE:
			continue
		var row: String = map[cy]
		if row[cx] != ".":
			return true
	return false