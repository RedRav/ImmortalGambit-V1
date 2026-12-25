# scenes/help.gd
# Help — справка (SPECIFICATION.md, 11.1; задача M6A): правила, отличия от
# шахмат, управление (11.2), мета-прогресс и ВСЕ 30 способностей по героям
# с отметкой «открыта/закрыта» (ContentDB + ProfileService). Прокрутка —
# ScrollContainer (колесо/стрелки); возврат — App.back_or_menu() (сценный
# режим) или сигнал closed (M6C оверлейный режим поверх боя/паузы).
extends Control

## Оверлейный режим: запрос закрытия (сцена-владелец освобождает инстанс).
signal closed


func _ready() -> void:
	add_child(UiFactory.background())
	_build_ui()


func _build_ui() -> void:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 40)
	margin.add_theme_constant_override("margin_right", 40)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	scroll.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	margin.add_child(box)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	box.add_child(header)
	var title := UiFactory.title_label(tr("UI_HELP"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var back_button := UiFactory.button(tr("UI_BACK"), "ui_back")
	back_button.pressed.connect(_on_back_pressed)
	header.add_child(back_button)
	_add_section(box, "UI_HELP_RULES", "UI_HELP_RULES_TEXT")
	_add_section(box, "UI_HELP_CHESS_DIFF", "UI_HELP_CHESS_DIFF_TEXT")
	_add_controls_section(box)
	_add_section(box, "UI_HELP_META", "UI_HELP_META_TEXT")
	_add_abilities_section(box)


func _add_section(box: VBoxContainer, header_key: String, text_key: String) -> void:
	box.add_child(_section_header(tr(header_key)))
	var text_label := UiFactory.label(tr(text_key))
	box.add_child(text_label)


func _section_header(text: String) -> Label:
	var label := UiFactory.label(text)
	label.add_theme_font_override("font", UiTheme.title_font())
	label.add_theme_font_size_override("font_size", 22)
	label.add_theme_color_override("font_color", UiTheme.GOLD)
	return label


func _add_controls_section(box: VBoxContainer) -> void:
	box.add_child(_section_header(tr("UI_HELP_CONTROLS")))
	# Управление (11.2) — по строке на действие.
	for key in [
		"UI_HELP_CTRL_SELECT",
		"UI_HELP_CTRL_MOVE",
		"UI_HELP_CTRL_CANCEL",
		"UI_HELP_CTRL_DRAFT",
		"UI_HELP_CTRL_UNLOCK",
		"UI_HELP_CTRL_ARSENAL",
		"UI_HELP_CTRL_PAUSE",
		"UI_HELP_CTRL_HELP_PIECE",
		"UI_HELP_CTRL_FAST",
	]:
		var line := UiFactory.label(tr(key))
		line.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
		box.add_child(line)


## Все 30 способностей по героям (порядок XpSystem.HERO_ORDER) с отметками
## «открыта/закрыта» (ProfileService.is_ability_unlocked).
func _add_abilities_section(box: VBoxContainer) -> void:
	var unlocked_total := ProfileService.get_unlocked_abilities().size()
	var total := ContentDB.abilities.size()
	box.add_child(_section_header(tr("UI_HELP_ABILITIES").format({
		"unlocked": unlocked_total,
		"total": total,
	})))
	var heroes: Dictionary = ContentDB.heroes
	var abilities: Dictionary = ContentDB.abilities
	for hero in XpSystem.HERO_ORDER:
		var hero_name := tr("HERO_" + str(hero).to_upper() + "_NAME")
		box.add_child(_section_header(hero_name))
		var hero_record: Dictionary = heroes[hero]
		for ability_id in hero_record.get("ability_pool", []):
			var record: Dictionary = abilities[ability_id]
			var unlocked := ProfileService.is_ability_unlocked(StringName(str(ability_id)))
			var card := AbilityCard.new()
			card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			card.setup(record, StringName(str(hero)), unlocked, false, tr("UI_HELP_LOCKED") if not unlocked else "")
			box.add_child(card)


## Оверлейный режим (M6C): сцена — не current_scene (владелец — бой/пауза).
func _is_overlay() -> bool:
	return get_tree().current_scene != self


func _on_back_pressed() -> void:
	if _is_overlay():
		closed.emit()
	else:
		App.back_or_menu()


## Esc в оверлейном режиме — закрыть справку (сценарный режим: как в M6A,
## Esc ничего не делает — возврат кнопкой «Назад»).
func _unhandled_input(event: InputEvent) -> void:
	if _is_overlay() and event is InputEventKey and event.pressed and not event.echo:
		if (event as InputEventKey).keycode == KEY_ESCAPE:
			closed.emit()
			get_viewport().set_input_as_handled()