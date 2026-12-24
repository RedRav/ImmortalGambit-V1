# ui/components/xp_bar.gd
# XpBar — полоса XP героя (SPECIFICATION.md, 11.3: «текущий/порог»).
# Компонент готов в M6A; используется панелью героев боя в M6B.
# У ProgressBar в Godot 4 НЕТ свойства text — метка «cur/threshold» это
# наложенный Label (иначе текст полосы не кастомизируется).
class_name XpBar
extends ProgressBar

var _text_label: Label


func _init() -> void:
	custom_minimum_size = Vector2(140, 16)
	show_percentage = false
	var styles := UiTheme.xp_bar_styles()
	add_theme_stylebox_override("background", styles["background"])
	add_theme_stylebox_override("fill", styles["fill"])
	_text_label = Label.new()
	_text_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_text_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_text_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_text_label)


## Заполнение: текущий XP и порог следующего уровня (метка «cur/threshold»).
func setup(current_xp: int, threshold: int) -> void:
	max_value = maxi(threshold, 1)
	value = clampi(current_xp, 0, int(max_value))
	_text_label.text = "%d/%d" % [current_xp, threshold]


## Текст метки «cur/threshold» (публичный доступ для тестов/M6B).
func label_text() -> String:
	return _text_label.text