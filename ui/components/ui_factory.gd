# ui/components/ui_factory.gd
# UiFactory — билдеры стандартных контролов с темой (задача M6A).
# Единая точка для фоновых ColorRect, кнопок (со звуками ui_click/ui_hover/
# ui_back), меток и панелей — сцены M6A собираются программно из этих
# билдеров (минимальные .tscn: root Control + скрипт).
class_name UiFactory
extends RefCounted


## Звук интерфейса через AudioService (заглушка play_sfx до M7; 12.5).
## Вне дерева/без autoload-а — тихий no-op.
static func play_ui_sound(sound_id: String) -> void:
	var main_loop := Engine.get_main_loop()
	if main_loop is SceneTree:
		var audio: Node = (main_loop as SceneTree).root.get_node_or_null("AudioService")
		if audio != null:
			audio.play_sfx(sound_id)


## Запись подвига по id (каталог ContentDB.achievements — Array; M6C:
## UnlockOverlay/BattleResult/RunResult показывают название+условие наград).
static func achievement_record(achievement_id: String) -> Dictionary:
	for entry in ContentDB.achievements:
		if entry is Dictionary and str((entry as Dictionary).get("id", "")) == achievement_id:
			return entry
	return {}


static func background() -> ColorRect:
	var rect := ColorRect.new()
	rect.color = UiTheme.BG
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


static func button(text: String, click_sound: String = "ui_click") -> Button:
	var result := Button.new()
	result.text = text
	result.focus_mode = Control.FOCUS_ALL
	result.mouse_entered.connect(func(): play_ui_sound("ui_hover"))
	result.pressed.connect(func(): play_ui_sound(click_sound))
	return result


static func label(text: String) -> Label:
	var result := Label.new()
	result.text = text
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return result


static func title_label(text: String) -> Label:
	var result := label(text)
	result.add_theme_font_override("font", UiTheme.title_font())
	result.add_theme_font_size_override("font_size", UiTheme.TITLE_SIZE)
	result.add_theme_color_override("font_color", UiTheme.GOLD)
	result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return result


static func panel(bg: Color = UiTheme.PANEL, border: Color = Color(0, 0, 0, 0)) -> PanelContainer:
	var result := PanelContainer.new()
	# M7 (12.2): панели по умолчанию — 9-slice текстура (file-first);
	# параметризованные цвета (тултип и т.п.) — плоский StyleBoxFlat.
	var style: StyleBox = UiTheme.main_panel_style() if bg == UiTheme.PANEL and border == Color(0, 0, 0, 0) else UiTheme.panel_style(bg, border)
	result.add_theme_stylebox_override("panel", style)
	return result


## Модальный оверлей (затемнение + центр): блокирует ввод под собой.
## Возвращает ColorRect с дочерним CenterContainer — сцены наполняют центр.
static func modal_overlay() -> Dictionary:
	var overlay := ColorRect.new()
	overlay.color = Color(0, 0, 0, 0.55)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.visible = false
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)
	return {"overlay": overlay, "center": center}