# scenes/battle.gd
# Battle — заглушка (SPECIFICATION.md, 11.3): бой будет в M6B.
# Надпись + «В меню» (возврат — туда, откуда пришли).
extends Control


func _ready() -> void:
	add_child(UiFactory.background())
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	center.add_child(box)
	var label := UiFactory.label(tr("UI_STUB_BATTLE"))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(label)
	var button := UiFactory.button(tr("UI_TO_MENU"))
	button.pressed.connect(App.back_or_menu)
	box.add_child(button)