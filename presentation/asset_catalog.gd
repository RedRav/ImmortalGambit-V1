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
	# M8 (экспорт): ResourceLoader.exists вместо FileAccess.file_exists — в
	# упакованной сборке Godot подменяет исходники импортированными ресурсами
	# (+ remap-таблица); FileAccess.file_exists remap-ы НЕ видит (PNG->ctex),
	# ResourceLoader.exists — видит.
	if not path.is_empty() and ResourceLoader.exists(path):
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
	if ResourceLoader.exists(path):  # M8: remap-ы экспорта (см. texture_for)
		var loaded: Variant = load(path)
		if loaded is Texture2D:
			texture = loaded as Texture2D
	if texture == null:
		texture = PieceArt.texture(type, white)
	_texture_cache[cache_key] = texture
	return texture


# ============================================================================
# Пути M7 (12.2): все file-first — отсутствие файла не роняет игру.
# Текстуры без «цветного» фолбэка (тайлы/узлы/частицы/UI) возвращают null —
# вызывающая сторона рисует плоский цвет/процедурную графику.
# ============================================================================

## Тайл доски: светлая/тёмная клетка 80×80 (12.2).
static func board_tile_path(light: bool) -> String:
	return "res://assets/board/tile_%s.png" % ("light" if light else "dark")


## Текстура тайла или null (BoardView рисует плоский цвет UiTheme).
static func board_tile_texture(light: bool) -> Texture2D:
	return _load_texture(board_tile_path(light))


## Иконка типа способности (активная/пассивная/триггер, 12.2).
static func kind_icon_path(kind: String) -> String:
	return "res://assets/ui/kinds/%s.png" % kind


## Текстура частицы (dust/spark) или null (Juice рисует квадрат).
static func particle_path(kind: String) -> String:
	return "res://assets/particles/%s.png" % kind


static func particle_texture(kind: String) -> Texture2D:
	return _load_texture(particle_path(kind))


## Вспышка (радиальный градиент) и виньетка (12.3).
static func flash_texture() -> Texture2D:
	return _load_texture("res://assets/particles/flash.png")


static func vignette_texture() -> Texture2D:
	return _load_texture("res://assets/particles/vignette.png")


## Фон карты (тёмное дерево, 12.2) или null (плоский цвет).
static func map_background_texture() -> Texture2D:
	return _load_texture("res://assets/map/background.png")


## Медальон узла карты по состоянию (unvisited/available/current/visited)
## или null (MapCanvas рисует круг).
static func map_node_texture(node_state: String) -> Texture2D:
	return _load_texture("res://assets/map/node_%s.png" % node_state)


## UI 9-slice текстура (panel/button_*/card/frame/... — UiTheme) или null
## (StyleBoxFlat).
static func ui_texture(name: String) -> Texture2D:
	return _load_texture("res://assets/ui/textures/%s.png" % name)


## Загрузка текстуры по пути; нет файла/не Texture2D -> null (без плачущего
## плейсхолдера — вызывающая сторона сама решает, чем заменить).
static func _load_texture(path: String) -> Texture2D:
	if path.is_empty() or not ResourceLoader.exists(path):  # M8: remap-ы экспорта
		return null
	var cache_key := "load|" + path
	if _texture_cache.has(cache_key):
		return _texture_cache[cache_key] as Texture2D
	var loaded: Variant = load(path)
	if loaded is Texture2D:
		_texture_cache[cache_key] = loaded
		return loaded as Texture2D
	return null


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