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
	if FileAccess.file_exists(path):
		var font := load(path) as Font
		if font != null:
			return font
	push_warning("UiTheme: шрифт не найден '%s' — системный fallback" % path)
	return ThemeDB.fallback_font


# --- Билдеры StyleBox -------------------------------------------------------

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


static func card_style(unlocked: bool) -> StyleBoxFlat:
	if unlocked:
		return panel_style(PANEL, PURPLE, 6, 1)
	# Закрытая карта: затемнение + почти невидимая рамка (11.8).
	return panel_style(PANEL.darkened(0.3), Color(1, 1, 1, 0.12), 6, 1)


static func row_style() -> StyleBoxFlat:
	return panel_style(PANEL.darkened(0.15), Color(1, 1, 1, 0.08), 6, 1)


## Пять состояний кнопки (12.1): обычная / наведение / нажатие /
## недоступная / фокус. Фокус — золотая рамка с отступом (видимый фокус, 11.6).
static func button_state_styles() -> Dictionary:
	var normal := panel_style(PANEL, PURPLE.darkened(0.35), 4, 1)
	var hover := panel_style(PANEL.lightened(0.08), GOLD, 4, 1)
	var pressed := panel_style(PANEL.darkened(0.12), GOLD, 4, 1)
	var disabled := panel_style(PANEL.darkened(0.35), Color(1, 1, 1, 0.1), 4, 1)
	var focus := panel_style(Color(0, 0, 0, 0), GOLD, 4, 2)
	focus.set_expand_margin_all(2.0)
	return {
		"normal": normal,
		"hover": hover,
		"pressed": pressed,
		"disabled": disabled,
		"focus": focus,
	}


## Вкладка: активная — золотая нижняя линия (11.8). У StyleBoxFlat widths —
## свойства (set_border_width_bottom НЕТ), поэтому присваивание.
static func tab_style(active: bool) -> StyleBoxFlat:
	var style := panel_style(PANEL, Color(1, 1, 1, 0.08), 4, 1)
	style.set_border_width_all(0)
	if active:
		style.border_width_bottom = 3
		style.border_color = GOLD
	else:
		style.bg_color = PANEL.darkened(0.25)
	return style


## Золотая печать «Выполнено» (11.8).
static func seal_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = GOLD
	style.border_color = WHITE_PIECE_GOLD
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0
	return style


## Рамка подвига / оверлей закрытой карты (11.8, 12.1).
static func frame_style() -> StyleBoxFlat:
	return panel_style(PANEL, GOLD, 8, 2)


static func locked_overlay_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0.35)
	style.set_corner_radius_all(6)
	return style


static func xp_bar_styles() -> Dictionary:
	var background := StyleBoxFlat.new()
	background.bg_color = BLACK_PIECE_SHADE
	background.set_corner_radius_all(3)
	var fill := StyleBoxFlat.new()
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