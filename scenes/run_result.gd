# scenes/run_result.gd
# RunResult — итоги забега (SPECIFICATION.md, 11.1–11.2; M6C). Победа (босс —
# «Акт I пройден») или поражение: пройденный путь (посещённые узлы -> имена
# встреч), финальные уровни/способности героев, seed, новые подвиги и
# способности за забег (RunState.run_achievements/run_abilities — журнал
# открытий M6C), кнопки «Новый забег»/«В меню»/«Арсенал».
#
# run.json удаляется ПОСЛЕ показа итогов (14.3: «Продолжить» неактивен);
# обратно из Арсенала забег уже не загрузить -> терпим null (минимальный экран).
extends Control


func _ready() -> void:
	add_child(UiFactory.background())
	var run := SaveService.load_run()
	# ScrollContainer — ПРЯМОЙ ребёнок корня (там anchors работают). Внутри
	# CenterContainer якоря ИГНОРИРУЮТСЯ (контейнер меряет ребёнка в минимум и
	# центрирует): scroll получал 319×0 — весь контент невидим («пустое окно»,
	# ручная проверка M6C; заглушка M6A работала — ScrollContainer там не было).
	# Паттерн help.gd: scroll FULL_RECT -> MarginContainer EXPAND -> box.
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 40)
	margin.add_theme_constant_override("margin_right", 40)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	scroll.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(box)
	if run == null:
		_build_null(box)
		return
	var won := run.finish_result == RunState.RESULT_WON
	var title := UiFactory.title_label(tr("UI_RUN_WON_TITLE") if won else tr("UI_RUN_LOST_TITLE"))
	box.add_child(title)
	# Пройденный путь: узлы -> имена встреч (порядок visited_path, 10.4).
	box.add_child(_section_header(tr("UI_RUN_PATH")))
	var path_names: Array[String] = []
	for node_id in run.visited_path:
		var node: Dictionary = run.nodes.get(node_id, {})
		var encounter := _find_encounter(str(node.get("encounter_id", "")))
		path_names.append(tr(str(encounter.get("name_key", str(node.get("encounter_id", "?"))))))
	# Пустой путь: фолбэк «—» внутри _items_label (ternary с [tr(...)] давал
	# untyped Array -> runtime-ошибка типа в Array[String]-параметр).
	box.add_child(_items_label(path_names))
	# Финальные герои: уровень + способности (5.4).
	box.add_child(_section_header(tr("UI_RUN_HEROES")))
	var abilities: Dictionary = ContentDB.abilities
	for hero: StringName in XpSystem.HERO_ORDER:
		var hero_data: Dictionary = run.heroes.get(str(hero), {"xp": 0, "level": 1, "abilities": []})
		var ability_names: Array[String] = []
		for ability_variant in hero_data.get("abilities", []):
			var record: Dictionary = abilities.get(StringName(str(ability_variant)), {})
			ability_names.append(tr(str(record.get("name_key", ""))))
		var line := UiFactory.label(tr("UI_RUN_HERO_LINE").format({
			"hero": tr("HERO_" + str(hero).to_upper() + "_NAME"),
			"level": int(hero_data.get("level", 1)),
			"abilities": ", ".join(ability_names) if not ability_names.is_empty() else tr("UI_RESULT_NONE"),
		}))
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(line)
	# Seed (11.1) + новые подвиги/способности за забег (журнал открытий M6C).
	var seed_label := UiFactory.label(tr("UI_MAP_SEED").format({"seed": run.seed_value}))
	seed_label.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	box.add_child(seed_label)
	box.add_child(_section_header(tr("UI_RUN_NEW_ACHIEVEMENTS")))
	box.add_child(_items_label(_achievement_names(run.run_achievements)))
	box.add_child(_section_header(tr("UI_RUN_NEW_ABILITIES")))
	box.add_child(_items_label(_ability_names(run.run_abilities, abilities)))
	# Кнопки (11.1): «Новый забег»/«В меню»/«Арсенал».
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(buttons)
	var new_run_button := UiFactory.button(tr("UI_NEW_RUN"))
	new_run_button.pressed.connect(func(): App.start_new_run())
	buttons.add_child(new_run_button)
	var menu_button := UiFactory.button(tr("UI_TO_MENU"), "ui_back")
	menu_button.pressed.connect(func(): App.goto_scene("main_menu"))
	buttons.add_child(menu_button)
	var arsenal_button := UiFactory.button(tr("UI_ARSENAL"))
	arsenal_button.pressed.connect(func(): App.goto_scene("arsenal"))
	buttons.add_child(arsenal_button)
	# Итоги показаны — run.json удаляется (14.3: «Продолжить» неактивен).
	if run.finished:
		SaveService.delete_run()


## Забег уже удалён/не загружен (возврат из Арсенала): минимум + «В меню».
func _build_null(box: VBoxContainer) -> void:
	var label := UiFactory.label(tr("UI_RUN_UNAVAILABLE"))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(label)
	var menu_button := UiFactory.button(tr("UI_TO_MENU"), "ui_back")
	menu_button.pressed.connect(func(): App.goto_scene("main_menu"))
	menu_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(menu_button)


func _section_header(text: String) -> Label:
	var label := UiFactory.label(text)
	label.add_theme_color_override("font_color", UiTheme.GOLD)
	return label


func _items_label(items: Array[String]) -> Label:
	var label := UiFactory.label(", ".join(items) if not items.is_empty() else tr("UI_RESULT_NONE"))
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	return label


func _achievement_names(ids: Array[StringName]) -> Array[String]:
	var result: Array[String] = []
	for id in ids:
		var record := UiFactory.achievement_record(str(id))
		result.append(tr(str(record.get("name_key", ""))))
	return result


func _ability_names(ids: Array[StringName], abilities: Dictionary) -> Array[String]:
	var result: Array[String] = []
	for id in ids:
		var record: Dictionary = abilities.get(id, {})
		result.append(tr(str(record.get("name_key", ""))))
	return result


func _find_encounter(encounter_id: String) -> Dictionary:
	for entry in ContentDB.encounters:
		var record: Dictionary = entry
		if str(record.get("id", "")) == encounter_id:
			return record
	return {}