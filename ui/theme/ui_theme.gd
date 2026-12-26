# ui/theme/ui_theme.gd
# UiTheme — палитра и Theme по SPECIFICATION.md, 12.1 (задача M6A).
# Статический утилитный класс: только билдеры StyleBox и сборка Theme;
# состояние — кэш шрифтов. Тексты кнопок/панелей — StyleBoxFlat (масштабируются
# без 9-slice); текстурные 9-slice-панели — M7 вместе с ассетами (12.2).
class_name UiTheme
extends RefCounted

# --- Палитра 12.1 ---
const BG := Color("#1b1622")
const PANEL := Color("#2a2233")
const GOLD := Color("#e6b450")
const PURPLE := Color("#8e6bbf")
const DANGER := Color("#c44545")
const SUCCESS := Color("#6faf6a")
const SQUARE_LIGHT := Color("#eadfc8")
const SQUARE_DARK := Color("#8a6a52")
const WHITE_PIECE := Color("#f2e8d5")
const WHITE_PIECE_SHADE := Color("#b9a78c")
const WHITE_PIECE_GOLD := Color("#d9a441")
const BLACK_PIECE := Color("#2b2630")
const BLACK_PIECE_SHADE := Color("#15121a")
const BLACK_PIECE_ACCENT := Color("#c44545")
const BOSS := Color("#6e7480")
const BOSS_ACCENT := Color("#e0702f")
# 11.3: рамка доски и координаты.
const BOARD_FRAME := Color("#2a1f2d")
const COORD_COLOR := Color("#d9c7a3")
# Текст: основной — светлый пергамент, второстепенный — приглушённый.
const TEXT := Color("#eadfc8")
const TEXT_DIM := Color("#b9a78c")

# --- Типографика (11.6): заголовки — пиксельный шрифт, основной текст —
# читаемый; основной текст >= 16 px при 1280x720. Шрифты встроены (OFL,
# кириллица); при отсутствии файла — системный fallback без падения.
const TITLE_FONT_PATH := "res://assets/fonts/PixelifySans.ttf"
const BODY_FONT_PATH := "res://assets/fonts/Rubik.ttf"
const TITLE_SIZE := 32
const BODY_SIZE := 16

static var _title_font: Font = null
static var _body_font: Font = null


static func title_font() -> Font:
	if _title_font == null:
		_title_font = _load_font(TITLE_FONT_PATH)
	return _title_font


static func body_font() -> Font:
	if _body_font == null:
		_body_font = _load_font(BODY_FONT_PATH)
	return _body_font


static func _load_font(path: String) -> Font:
	# M8 (экспорт): ResourceLoader.exists вместо FileAccess.file_exists — в
	# упакованной сборке TTF подменяется импортированным FontFile (+ remap);
	# FileAccess.file_exists remap-ы не видит (шрифт «не найден» -> fallback).
	if ResourceLoader.exists(path):
		var font := load(path) as Font
		if font != null:
			return font
	push_warning("UiTheme: шрифт не найден '%s' — системный fallback" % path)
	return ThemeDB.fallback_font


# --- Билдеры StyleBox -------------------------------------------------------
# M7 (12.2): ФИКСИРОВАННЫЕ палитрой стили — 9-slice StyleBoxTexture (файлы
# assets/ui/textures/, AssetCatalog file-first); при отсутствии файла —
# StyleBoxFlat (прежний вид). ПАРАМЕТРИЗОВАННЫЕ (panel_style с цветами
# вызывающей стороны) — всегда StyleBoxFlat (цвет не выразить текстурой).

static var _tex_style_cache: Dictionary = {}

## 9-slice стиль по имени текстуры (AssetCatalog.ui_texture); нет файла -> null.
## content: поля контента [left, top, right, bottom] (px); expand — отступ
## рамки наружу (фокус-состояние кнопки).
static func _texture_style(name: String, content: Array = [12, 8, 12, 8], expand: float = 0.0) -> StyleBoxTexture:
	var cache_key := name + "|" + str(content) + "|" + str(expand)
	if _tex_style_cache.has(cache_key):
		return _tex_style_cache[cache_key] as StyleBoxTexture
	var texture := AssetCatalog.ui_texture(name)
	var style: StyleBoxTexture = null
	if texture != null:
		style = StyleBoxTexture.new()
		style.texture = texture
		# Поле 9-slice = рамка текстуры (генератор: 32×32, рамка 2 px, поле 8).
		style.texture_margin_left = 8
		style.texture_margin_right = 8
		style.texture_margin_top = 8
		style.texture_margin_bottom = 8
		style.content_margin_left = float(content[0])
		style.content_margin_top = float(content[1])
		style.content_margin_right = float(content[2])
		style.content_margin_bottom = float(content[3])
		if expand > 0.0:
			style.set_expand_margin_all(expand)
	_tex_style_cache[cache_key] = style
	return style


## Основная панель (UiFactory.panel по умолчанию): 9-slice или плоская.
static func main_panel_style() -> StyleBox:
	var style := _texture_style("panel")
	return style if style != null else panel_style(PANEL)


static func panel_style(bg: Color, border: Color = Color(0, 0, 0, 0), radius: int = 6, border_width: int = 1) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	return style


static func card_style(unlocked: bool) -> StyleBox:
	if unlocked:
		var style := _texture_style("card")
		if style != null:
			return style
		return panel_style(PANEL, PURPLE, 6, 1)
	# Закрытая карта: затемнение + почти невидимая рамка (11.8).
	return panel_style(PANEL.darkened(0.3), Color(1, 1, 1, 0.12), 6, 1)


static func row_style() -> StyleBox:
	var style := _texture_style("row")
	return style if style != null else panel_style(PANEL.darkened(0.15), Color(1, 1, 1, 0.08), 6, 1)


## Пять состояний кнопки (12.1): обычная / наведение / нажатие /
## недоступная / фокус. Фокус — золотая рамка с отступом (видимый фокус, 11.6).
## M7: 9-slice текстуры (assets/ui/textures/button_*.png), fallback — плоские.
static func button_state_styles() -> Dictionary:
	var normal: StyleBox = _texture_style("button_normal")
	if normal == null:
		normal = panel_style(PANEL, PURPLE.darkened(0.35), 4, 1)
	var hover: StyleBox = _texture_style("button_hover")
	if hover == null:
		hover = panel_style(PANEL.lightened(0.08), GOLD, 4, 1)
	var pressed: StyleBox = _texture_style("button_pressed")
	if pressed == null:
		pressed = panel_style(PANEL.darkened(0.12), GOLD, 4, 1)
	var disabled: StyleBox = _texture_style("button_disabled")
	if disabled == null:
		disabled = panel_style(PANEL.darkened(0.35), Color(1, 1, 1, 0.1), 4, 1)
	var focus: StyleBox = _texture_style("button_focus", [12, 8, 12, 8], 2.0)
	if focus == null:
		focus = panel_style(Color(0, 0, 0, 0), GOLD, 4, 2)
		focus.set_expand_margin_all(2.0)
	return {
		"normal": normal,
		"hover": hover,
		"pressed": pressed,
		"disabled": disabled,
		"focus": focus,
	}


## Вкладка: активная — золотая нижняя линия (11.8; в 9-slice текстура уже
## содержит полосу). Fallback — StyleBoxFlat (widths — свойства, присваивание).
static func tab_style(active: bool) -> StyleBox:
	var style := _texture_style("tab_active" if active else "tab")
	if style != null:
		return style
	var flat := panel_style(PANEL, Color(1, 1, 1, 0.08), 4, 1)
	flat.set_border_width_all(0)
	if active:
		flat.border_width_bottom = 3
		flat.border_color = GOLD
	else:
		flat.bg_color = PANEL.darkened(0.25)
	return flat


## Золотая печать «Выполнено» (11.8).
static func seal_style() -> StyleBox:
	var style := _texture_style("seal", [10, 4, 10, 4])
	if style != null:
		return style
	var flat := StyleBoxFlat.new()
	flat.bg_color = GOLD
	flat.border_color = WHITE_PIECE_GOLD
	flat.set_border_width_all(2)
	flat.set_corner_radius_all(10)
	flat.content_margin_left = 10.0
	flat.content_margin_right = 10.0
	flat.content_margin_top = 4.0
	flat.content_margin_bottom = 4.0
	return flat


## Рамка подвига / оверлей закрытой карты (11.8, 12.1).
static func frame_style() -> StyleBox:
	var style := _texture_style("frame")
	return style if style != null else panel_style(PANEL, GOLD, 8, 2)


static func locked_overlay_style() -> StyleBox:
	var style := _texture_style("locked", [0, 0, 0, 0])
	if style != null:
		return style
	var flat := StyleBoxFlat.new()
	flat.bg_color = Color(0, 0, 0, 0.35)
	flat.set_corner_radius_all(6)
	return flat


static func xp_bar_styles() -> Dictionary:
	var background: StyleBox = _texture_style("xp_bar_bg", [0, 0, 0, 0])
	if background == null:
		background = StyleBoxFlat.new()
		background.bg_color = BLACK_PIECE_SHADE
		background.set_corner_radius_all(3)
	var fill: StyleBox = _texture_style("xp_bar_fill", [0, 0, 0, 0])
	if fill == null:
		fill = StyleBoxFlat.new()
		fill.bg_color = GOLD
		fill.set_corner_radius_all(3)
	return {"background": background, "fill": fill}


# --- Сборка Theme -----------------------------------------------------------

static func build_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font = body_font()
	theme.default_font_size = BODY_SIZE
	theme.set_color("font_color", "Label", TEXT)
	theme.set_color("font_color", "Button", TEXT)
	theme.set_color("font_hover_color", "Button", Color.WHITE)
	theme.set_color("font_pressed_color", "Button", GOLD)
	theme.set_color("font_disabled_color", "Button", Color(1, 1, 1, 0.35))
	theme.set_color("font_color", "LineEdit", TEXT)
	theme.set_color("font_placeholder_color", "LineEdit", TEXT_DIM)
	theme.set_color("font_color", "CheckButton", TEXT)
	theme.set_color("font_color", "OptionButton", TEXT)
	var states := button_state_styles()
	for state_name in states.keys():
		theme.set_stylebox(state_name, "Button", states[state_name])
	# У OptionButton гарантированы только 4 состояния (без «focus»).
	for state_name in ["normal", "hover", "pressed", "disabled"]:
		theme.set_stylebox(state_name, "OptionButton", states[state_name])
	return theme