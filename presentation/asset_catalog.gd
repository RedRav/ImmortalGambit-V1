# presentation/asset_catalog.gd
# AssetCatalog — реестр путей ассетов (SPECIFICATION.md, 12.2; задача M6A).
# Единственный источник путей; отсутствующий/битый файл -> процедурный
# плейсхолдер ( цветной прямоугольник PLACEHOLDER_SIZE ), без падения и без
# шума в логах. Реальные текстуры (иконки, 9-slice панели) — M7.
class_name AssetCatalog
extends RefCounted

const PLACEHOLDER_SIZE := 32

static var _texture_cache: Dictionary = {}
static var _placeholder_cache: Dictionary = {}


## Текстура по пути; нет файла/не Texture2D -> плейсхолдер placeholder_color.
static func texture_for(path: String, placeholder_color: Color) -> Texture2D:
	var cache_key := path + "|" + placeholder_color.to_html(false)
	if _texture_cache.has(cache_key):
		return _texture_cache[cache_key]
	var texture: Texture2D = null
	if not path.is_empty() and FileAccess.file_exists(path):
		var loaded: Variant = load(path)
		if loaded is Texture2D:
			texture = loaded as Texture2D
	if texture == null:
		texture = _placeholder(placeholder_color)
	_texture_cache[cache_key] = texture
	return texture


## Путь спрайта фигуры (12.2; M7: кладём PNG 40×40 или 48×48 сюда — замена
## без правок кода: файл приоритетнее процедурного силуэта).
static func piece_path(type: StringName, white: bool) -> String:
	return "res://assets/pieces/%s_%s.png" % ["w" if white else "b", str(type)]


## Текстура фигуры: файл-first (контракт AssetCatalog), иначе — процедурный
## силуэт PieceArt (M6B: внешние ассеты не обязательны).
static func piece_texture(type: StringName, white: bool) -> Texture2D:
	var path := piece_path(type, white)
	var cache_key := "piece|" + path
	if _texture_cache.has(cache_key):
		return _texture_cache[cache_key] as Texture2D
	var texture: Texture2D = null
	if FileAccess.file_exists(path):
		var loaded: Variant = load(path)
		if loaded is Texture2D:
			texture = loaded as Texture2D
	if texture == null:
		texture = PieceArt.texture(type, white)
	_texture_cache[cache_key] = texture
	return texture


## Процедурный плейсхолдер: цветной прямоугольник (кэш по цвету).
static func _placeholder(color: Color) -> Texture2D:
	var key := color.to_html(false)
	if _placeholder_cache.has(key):
		return _placeholder_cache[key]
	var image := Image.create(PLACEHOLDER_SIZE, PLACEHOLDER_SIZE, false, Image.FORMAT_RGBA8)
	image.fill(color)
	var texture := ImageTexture.create_from_image(image)
	_placeholder_cache[key] = texture
	return texture