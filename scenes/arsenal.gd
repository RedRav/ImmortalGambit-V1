# scenes/arsenal.gd
# Arsenal — экран мета-прогресса (SPECIFICATION.md, 11.8; задача M6A).
# Верхняя панель профиля; вкладки «Способности»/«Подвиги»; переключатель
# героя (6); карточки в порядке ability_pool; счётчик и подсказка о
# черновиках; 11 подвигов в фиксированном порядке 6.8 (награда видна всегда,
# выполненные не исчезают). Данные — ТОЛЬКО ProfileService/ContentDB (UI не
# хранит копию прогресса). Бейдж «Новое» — ProfileService.new_abilities:
# активен, пока способность не просмотрена (клик/наведение на карточку его
# снимают — mark_ability_seen, запись в профиль). Навигация: Tab/стрелки/
# Enter, колесо; Esc — назад.
# Открытие из MainMenu и RunResult; возврат — туда, откуда пришли.
extends Control

var _current_hero := StringName()
var _active_tab := 0
var _focus_list: Array[Control] = []
var _achievement_rows: Dictionary = {}
var _hero_buttons: Dictionary = {}
var _tab_buttons: Array[Button] = []

var _ach_label: Label
var _abl_label: Label
var _bosses_label: Label
var _runs_label: Label
var _hero_switcher: HBoxContainer
var _cards_box: VBoxContainer
var _counter_label: Label
var _achievements_box: VBoxContainer
var _abilities_view: VBoxContainer
var _achievements_view: ScrollContainer
var _tab_row: HBoxContainer


func _ready() -> void:
	add_child(UiFactory.background())
	_current_hero = XpSystem.HERO_ORDER[0]
	_build_ui()
	_refresh_all()
	ProfileService.profile_loaded.connect(_on_profile_loaded)
	ProfileService.unlocks_granted.connect(_on_unlocks_granted)
	ProfileService.ability_seen.connect(_on_ability_seen)


func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 32)
	margin.add_theme_constant_override("margin_right", 32)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	margin.add_child(box)
	# Верхняя панель профиля (11.8): 4 счётчика из ProfileService.
	var top_panel := UiFactory.panel()
	box.add_child(top_panel)
	var top_box := HBoxContainer.new()
	top_box.add_theme_constant_override("separation", 24)
	top_panel.add_child(top_box)
	# Счётчики горизонтальной строки (HBox): AUTOWRAP_OFF — autowrap-лейбл
	# без EXPAND сжимается до ~1 px (вертикальный текст; те же грабли, что
	# map/battle, ручная проверка M6B).
	_ach_label = UiFactory.label("")
	_ach_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	top_box.add_child(_ach_label)
	_abl_label = UiFactory.label("")
	_abl_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	top_box.add_child(_abl_label)
	_bosses_label = UiFactory.label("")
	_bosses_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	top_box.add_child(_bosses_label)
	_runs_label = UiFactory.label("")
	_runs_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	top_box.add_child(_runs_label)
	# Вкладки + «Назад» (возврат — туда, откуда пришли).
	_tab_row = HBoxContainer.new()
	_tab_row.add_theme_constant_override("separation", 8)
	box.add_child(_tab_row)
	var abilities_tab := UiFactory.button(tr("UI_ARSENAL_TAB_ABILITIES"))
	abilities_tab.pressed.connect(_show_tab.bind(0))
	_tab_row.add_child(abilities_tab)
	_tab_buttons.append(abilities_tab)
	var achievements_tab := UiFactory.button(tr("UI_ARSENAL_TAB_ACHIEVEMENTS"))
	achievements_tab.pressed.connect(_show_tab.bind(1))
	_tab_row.add_child(achievements_tab)
	_tab_buttons.append(achievements_tab)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_row.add_child(spacer)
	var back_button := UiFactory.button(tr("UI_BACK"), "ui_back")
	back_button.pressed.connect(App.back_or_menu)
	_tab_row.add_child(back_button)
	# Вкладка «Способности»: переключатель героя + карточки + счётчик.
	# SIZE_EXPAND_FILL обязателен: без флага VBox-потомок получает МИНИМАЛЬНУЮ
	# высоту (~103 px), остаток окна (~476 px при 720p) пустел, и область
	# карточек (ScrollContainer с EXPAND внутри) сжималась до ~0 px — вкладка
	# выглядела пустой (ручная проверка M6C; у _achievements_view ниже флаг
	# был — отсюда асимметрия вкладок).
	_abilities_view = VBoxContainer.new()
	_abilities_view.add_theme_constant_override("separation", 10)
	_abilities_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_abilities_view)
	_hero_switcher = HBoxContainer.new()
	_hero_switcher.add_theme_constant_override("separation", 8)
	_abilities_view.add_child(_hero_switcher)
	for hero in XpSystem.HERO_ORDER:
		var hero_button := UiFactory.button(tr("HERO_" + str(hero).to_upper() + "_NAME"))
		hero_button.pressed.connect(_select_hero.bind(StringName(hero)))
		_hero_switcher.add_child(hero_button)
		_hero_buttons[hero] = hero_button
	var cards_scroll := ScrollContainer.new()
	cards_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_abilities_view.add_child(cards_scroll)
	_cards_box = VBoxContainer.new()
	_cards_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cards_box.add_theme_constant_override("separation", 8)
	cards_scroll.add_child(_cards_box)
	# Внизу — счётчик «Открыто Y из 30» и подсказка про черновики (11.8).
	_counter_label = UiFactory.label("")
	_counter_label.add_theme_color_override("font_color", UiTheme.GOLD)
	_abilities_view.add_child(_counter_label)
	var hint_label := UiFactory.label(tr("UI_ARSENAL_DRAFT_HINT"))
	hint_label.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	_abilities_view.add_child(hint_label)
	# Вкладка «Подвиги»: список всех 11 в фиксированном порядке 6.8.
	_achievements_view = ScrollContainer.new()
	_achievements_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_achievements_view.visible = false
	box.add_child(_achievements_view)
	_achievements_box = VBoxContainer.new()
	_achievements_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_achievements_box.add_theme_constant_override("separation", 8)
	_achievements_view.add_child(_achievements_box)


func _refresh_all() -> void:
	_refresh_top()
	_refresh_counter()
	_rebuild_cards()
	_rebuild_achievements()
	_update_hero_buttons()
	_update_tab_buttons()
	_rebuild_focus_list()


func _refresh_top() -> void:
	var stats: Dictionary = ProfileService.get_profile().stats
	_ach_label.text = tr("UI_ARSENAL_ACH_COUNT").format({
		"done": ProfileService.get_completed_achievements().size(),
		"total": ContentDB.achievements.size(),
	})
	_abl_label.text = tr("UI_ARSENAL_ABL_COUNT").format({
		"done": ProfileService.get_unlocked_abilities().size(),
		"total": ContentDB.abilities.size(),
	})
	_bosses_label.text = tr("UI_ARSENAL_BOSSES").format({"count": int(stats.get("bosses_defeated", 0))})
	_runs_label.text = tr("UI_ARSENAL_RUNS_FINISHED").format({"count": int(stats.get("runs_finished", 0))})


func _refresh_counter() -> void:
	_counter_label.text = tr("UI_ARSENAL_UNLOCKED_COUNTER").format({
		"unlocked": ProfileService.get_unlocked_abilities().size(),
		"total": ContentDB.abilities.size(),
	})


func _rebuild_cards() -> void:
	for child in _cards_box.get_children():
		child.queue_free()
	var heroes: Dictionary = ContentDB.heroes
	var hero_record: Dictionary = heroes[_current_hero]
	var abilities: Dictionary = ContentDB.abilities
	# Порядок — ability_pool героя (11.8).
	for ability_id in hero_record.get("ability_pool", []):
		var record: Dictionary = abilities[ability_id]
		var id := StringName(str(ability_id))
		var unlocked := ProfileService.is_ability_unlocked(id)
		var is_new := ProfileService.is_ability_new(id)
		var locked_text := "" if unlocked else _locked_text_for(id)
		var card := AbilityCard.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.setup(record, _current_hero, unlocked, is_new, locked_text)
		# Клик (мышь/Enter) или наведение — способность просмотрена:
		# бейдж «Новое» снят (11.8).
		card.card_clicked.connect(_on_card_viewed)
		card.card_viewed.connect(_on_card_viewed)
		card.locked_card_clicked.connect(_on_card_locked_clicked)
		_cards_box.add_child(card)


func _rebuild_achievements() -> void:
	for child in _achievements_box.get_children():
		child.queue_free()
	_achievement_rows.clear()
	var abilities: Dictionary = ContentDB.abilities
	for entry in ContentDB.achievements:
		var record: Dictionary = entry
		var achievement_id := StringName(str(record.get("id", "")))
		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel", UiTheme.row_style())
		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 12)
		row.add_child(hbox)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 4)
		hbox.add_child(info)
		var name_label := UiFactory.label(tr(str(record.get("name_key", ""))))
		name_label.add_theme_color_override("font_color", UiTheme.GOLD)
		info.add_child(name_label)
		var desc_label := UiFactory.label(tr(str(record.get("desc_key", ""))))
		desc_label.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
		info.add_child(desc_label)
		# Награда видна ВСЕГДА, даже до выполнения (11.8).
		var reward_box := HBoxContainer.new()
		reward_box.add_theme_constant_override("separation", 8)
		info.add_child(reward_box)
		var reward_label := UiFactory.label(tr("UI_ARSENAL_REWARD"))
		reward_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		reward_label.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
		reward_box.add_child(reward_label)
		for reward_id in record.get("reward_abilities", []):
			var ability_record: Dictionary = abilities.get(reward_id, {})
			var icon := TextureRect.new()
			icon.custom_minimum_size = Vector2(24, 24)
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.texture = AssetCatalog.texture_for(str(ability_record.get("icon", "")), UiTheme.PURPLE)
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			reward_box.add_child(icon)
			var ability_name := UiFactory.label(tr(str(ability_record.get("name_key", ""))))
			ability_name.autowrap_mode = TextServer.AUTOWRAP_OFF
			reward_box.add_child(ability_name)
		# Статус: золотая печать «Выполнено» или «Не выполнено» (11.8).
		var status_box := VBoxContainer.new()
		status_box.alignment = BoxContainer.ALIGNMENT_CENTER
		hbox.add_child(status_box)
		if ProfileService.is_achievement_completed(achievement_id):
			var seal := Label.new()
			seal.text = " " + tr("UI_ARSENAL_COMPLETED") + " "
			seal.add_theme_stylebox_override("normal", UiTheme.seal_style())
			seal.add_theme_color_override("font_color", UiTheme.BLACK_PIECE_SHADE)
			status_box.add_child(seal)
		else:
			var not_done := UiFactory.label(tr("UI_ARSENAL_NOT_COMPLETED"))
			not_done.autowrap_mode = TextServer.AUTOWRAP_OFF
			not_done.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
			status_box.add_child(not_done)
		_achievements_box.add_child(row)
		_achievement_rows[achievement_id] = row


func _locked_text_for(ability_id: StringName) -> String:
	var achievement_id := _achievement_for_ability(ability_id)
	if achievement_id == StringName():
		return ""
	for entry in ContentDB.achievements:
		var record: Dictionary = entry
		if StringName(str(record.get("id", ""))) != achievement_id:
			continue
		var ach_name := tr(str(record.get("name_key", "")))
		var ach_desc := tr(str(record.get("desc_key", "")))
		return tr("UI_ARSENAL_LOCKED_BY").format({"achievement": ach_name}) + "\n" + ach_desc
	return ""


func _achievement_for_ability(ability_id: StringName) -> StringName:
	for entry in ContentDB.achievements:
		var record: Dictionary = entry
		var rewards: Variant = record.get("reward_abilities", [])
		if rewards is Array and (rewards as Array).has(str(ability_id)):
			return StringName(str(record.get("id", "")))
	return StringName()


func _select_hero(hero: StringName) -> void:
	_current_hero = hero
	_update_hero_buttons()
	_rebuild_cards()
	_rebuild_focus_list()


func _update_hero_buttons() -> void:
	for hero in _hero_buttons.keys():
		var button: Button = _hero_buttons[hero]
		if StringName(hero) == _current_hero:
			button.add_theme_stylebox_override("normal", UiTheme.panel_style(UiTheme.PANEL.lightened(0.08), UiTheme.GOLD, 4, 2))
		else:
			button.remove_theme_stylebox_override("normal")


func _show_tab(index: int) -> void:
	_active_tab = index
	_abilities_view.visible = index == 0
	_achievements_view.visible = index == 1
	_update_tab_buttons()
	_rebuild_focus_list()


func _update_tab_buttons() -> void:
	for i in _tab_buttons.size():
		if i == _active_tab:
			_tab_buttons[i].add_theme_stylebox_override("normal", UiTheme.tab_style(true))
		else:
			_tab_buttons[i].add_theme_stylebox_override("normal", UiTheme.tab_style(false))


## Клик (мышь/Enter) или наведение на открытую карточку — способность
## просмотрена: бейдж «Новое» снят (11.8: бейдж активен, пока не просмотрен).
func _on_card_viewed(card: AbilityCard) -> void:
	ProfileService.mark_ability_seen(card.ability_id)


## Сигнал ProfileService: бейдж снят — живое обновление карточки без rebuild.
func _on_ability_seen(ability: StringName) -> void:
	for child in _cards_box.get_children():
		var card := child as AbilityCard
		if card != null and card.ability_id == ability:
			card.set_new(false)


func _on_card_locked_clicked(card: AbilityCard) -> void:
	# Клик по закрытой карте -> вкладка «Подвиги» с подсветкой (11.8).
	var achievement_id := _achievement_for_ability(card.ability_id)
	if achievement_id == StringName():
		return
	_show_tab(1)
	var row: Control = _achievement_rows.get(achievement_id)
	if row == null:
		return
	_achievements_view.ensure_control_visible(row)
	# Короткая подсветка 0,2 с без блокировки ввода.
	row.modulate = Color.WHITE
	var tween := create_tween()
	tween.tween_property(row, "modulate", UiTheme.GOLD, 0.1)
	tween.tween_property(row, "modulate", Color.WHITE, 0.1)


func _on_profile_loaded(_profile: Profile) -> void:
	_refresh_all()


func _on_unlocks_granted(_achievements: Array, abilities: Array) -> void:
	_refresh_all()
	_highlight_unlocked(abilities)


## M7 (12.3 строка 14): открытие способности в Арсенале — подсветка карточки
## (0.2 с) + ui_click; силуэт уже снят _refresh_all (карточки пересобраны
## открытыми). Без блокировки ввода.
func _highlight_unlocked(abilities: Array) -> void:
	if abilities.is_empty() or _cards_box == null:
		return
	UiFactory.play_ui_sound("ui_click")
	for ability_variant in abilities:
		var ability := StringName(str(ability_variant))
		for child in _cards_box.get_children():
			var card := child as AbilityCard
			if card != null and card.ability_id == ability:
				card.modulate = Color.WHITE
				var tween := create_tween()
				tween.tween_property(card, "modulate", UiTheme.GOLD, 0.1)
				tween.tween_property(card, "modulate", Color.WHITE, 0.1)


# --- Клавиатурная навигация (11.2/11.8): Tab (системный фокус), стрелки,
# Enter (Button/UI_ACCEPT в карточке), колесо (ScrollContainer). ------------

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match (event as InputEventKey).keycode:
		KEY_ESCAPE:
			App.back_or_menu()
		KEY_UP:
			_move_focus(-1)
		KEY_DOWN:
			_move_focus(1)


func _rebuild_focus_list() -> void:
	_focus_list.clear()
	_collect_focusables(_tab_row, _focus_list)
	var view: Control = _abilities_view if _active_tab == 0 else _achievements_view
	_collect_focusables(view, _focus_list)


func _collect_focusables(node: Node, into: Array) -> void:
	for child in node.get_children():
		if child is Control:
			var control := child as Control
			if control.focus_mode != Control.FOCUS_NONE and control.is_visible_in_tree():
				into.append(control)
		_collect_focusables(child, into)


func _move_focus(direction: int) -> void:
	if _focus_list.is_empty():
		return
	var owner := get_viewport().gui_get_focus_owner()
	var index := _focus_list.find(owner)
	var next_index: int
	if index == -1:
		next_index = 0 if direction > 0 else _focus_list.size() - 1
	else:
		next_index = wrapi(index + direction, 0, _focus_list.size())
	_focus_list[next_index].grab_focus()