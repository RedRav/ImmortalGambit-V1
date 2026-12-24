# scenes/boot.gd
# Boot — загрузка контента ( autoload-ы делают её в своих _ready) и переход
# в меню (SPECIFICATION.md, 11.1). Защита: в --script тестовом режиме
# current_scene == null — переход не срабатывает.
extends Control


func _ready() -> void:
	add_child(UiFactory.background())
	var title := UiFactory.title_label(tr("UI_GAME_TITLE"))
	title.set_anchors_preset(Control.PRESET_FULL_RECT)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(title)
	if get_tree().current_scene == self:
		App.goto_scene("main_menu")