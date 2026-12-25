# scenes/battle.gd
# Battle — экран боя (SPECIFICATION.md, 3.2, 11.3; задача M6B).
# Два состояния: БРИФИНГ (имя врага, силуэт-портрет, способности врага по
# целям, сложность AI, награда XP, «В бой»/«Назад») и БОЙ (доска 640 px в
# (40, 40) с рамкой, верхняя полоса, правая панель x≈720…1240, нижняя
# подсказка). Вход: {"node_id": ...} — новый узел (enter_node + prepare_stage,
# узел отмечается ТОЛЬКО здесь — «В бой»); {"resume": true} / текущий узел —
# восстановление стадии (restore_stage из battle_snapshot).
#
# M6B: ходы игрока применяются локально (Rules.apply_move + after_move —
# XP/подвиги живут), полный цикл с AI/черновиками/уведомлениями — M6C
# (BattleController — каркас 13.7). Сцены не содержат правил: логика —
# core/ + presentation/.
extends Control

const C := preload("res://core/rules/constants.gd")

var _run: RunState = null
var _runner := EncounterRunner.new(ProfileService)
var _node_id := ""
var _encounter: Dictionary = {}
var _encounter_id := ""
var _stage_index := 0
var _resume := false

var _stage: GameState = null
var _board: BoardView = null
var _board_input: BoardInputController = null
var _battle_controller: BattleController = null
var _tooltip: AbilityTooltip = null

var _briefing_root: Control = null
var _board_root: Control = null
var _turn_label: Label = null
var _moves_label: Label = null
var _status_label: Label = null
var _hint_label: Label = null
var _heroes_scroll: ScrollContainer = null
var _heroes_box: VBoxContainer = null
var _enemy_abilities_box: VBoxContainer = null
var _pause_dialog: AcceptDialog = null
var _debug_overlay: Control = null


func _ready() -> void:
	add_child(UiFactory.background())
	_tooltip = AbilityTooltip.new()
	add_child(_tooltip)
	_run = SaveService.load_run()
	if _run == null or _run.finished:
		push_warning("Battle: нет активного забега — возврат на карту")
		App.goto_scene("map")
		return
	var params := App.take_params()
	if str(params.get("node_id", "")) != "":
		_resume = false
		_node_id = str(params.get("node_id", ""))
	else:
		_resume = true
		_node_id = _run.current_node_id
	if _node_id.is_empty() or not _run.nodes.has(_node_id):
		push_warning("Battle: узел '%s' не найден — возврат на карту" % _node_id)
		App.goto_scene("map")
		return
	if not _resume and not _run.is_node_available(_node_id):
		push_warning("Battle: узел '%s' недоступен — возврат на карту" % _node_id)
		App.goto_scene("map")
		return
	var node: Dictionary = _run.nodes[_node_id]
	_encounter_id = str(node.get("encounter_id", ""))
	_encounter = _find_encounter(_encounter_id)
	if _encounter.is_empty():
		push_warning("Battle: встреча '%s' не найдена — возврат на карту" % _encounter_id)
		App.goto_scene("map")
		return
	var phases: Array = _encounter.get("phases", [])
	if _resume:
		# Восстановление — с ТЕКУЩЕЙ фазы (14.3: battle_snapshot).
		_stage_index = clampi(int(_run.battle_snapshot.get("stage_index", 0)), 0, maxi(phases.size() - 1, 0))
	else:
		_stage_index = 0
	_build_briefing()


func _find_encounter(encounter_id: String) -> Dictionary:
	for entry in ContentDB.encounters:
		var record: Dictionary = entry
		if str(record.get("id", "")) == encounter_id:
			return record
	return {}


func _phase() -> Dictionary:
	var phases: Array = _encounter.get("phases", [])
	if _stage_index < phases.size():
		return phases[_stage_index]
	return {}


# ============================================================================
# Брифинг (3.2: имя врага, портрет/силуэт, способности, сложность AI, XP)
# ============================================================================

func _build_briefing() -> void:
	_briefing_root = Control.new()
	_briefing_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_briefing_root)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 48)
	margin.add_theme_constant_override("margin_right", 48)
	margin.add_theme_constant_override("margin_top", 32)
	margin.add_theme_constant_override("margin_bottom", 32)
	_briefing_root.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	margin.add_child(box)
	var title := UiFactory.title_label(tr(str(_encounter.get("name_key", ""))))
	box.add_child(title)
	var phase := _phase()
	if not phase.is_empty():
		var phase_name := UiFactory.label(tr(str(phase.get("name_key", ""))))
		phase_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		phase_name.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
		box.add_child(phase_name)
	# Портрет-силуэт + данные встречи.
	var content := HBoxContainer.new()
	content.add_theme_constant_override("separation", 24)
	box.add_child(content)
	var portrait_panel := UiFactory.panel(UiTheme.BOARD_FRAME, UiTheme.PURPLE)
	content.add_child(portrait_panel)
	var portrait := TextureRect.new()
	portrait.custom_minimum_size = Vector2(120, 120)
	portrait.stretch_mode = TextureRect.STRETCH_SCALE
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	portrait.texture = AssetCatalog.piece_texture(C.TYPE_KING, false)
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait_panel.add_child(portrait)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 8)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(info)
	var intro := UiFactory.label(tr(str(phase.get("intro_key", ""))))
	intro.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	info.add_child(intro)
	info.add_child(_make_line(tr("UI_AI_PROFILE").format({"profile": _ai_profile_text(str(_encounter.get("ai_profile", "")))})))
	var clear_xp := int(phase.get("clear_xp", XpSystem.DEFAULT_CLEAR_XP))
	info.add_child(_make_line(tr("UI_BATTLE_XP_REWARD").format({"xp": clear_xp})))
	var xp_bonus := int(_encounter.get("xp_bonus", 0))
	if xp_bonus > 0:
		info.add_child(_make_line(tr("UI_BATTLE_XP_BONUS").format({"bonus": xp_bonus})))
	# Способности врага по целям (11.3: иконка + название + тултип).
	var abilities_title := UiFactory.label(tr("UI_ENEMY_ABILITIES"))
	abilities_title.add_theme_color_override("font_color", UiTheme.GOLD)
	info.add_child(abilities_title)
	_enemy_abilities_box = VBoxContainer.new()
	_enemy_abilities_box.add_theme_constant_override("separation", 4)
	info.add_child(_enemy_abilities_box)
	_fill_enemy_abilities(_enemy_abilities_box, phase)
	# Кнопки (3.2: «В бой» / «Назад» — узел ещё не начат).
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(buttons)
	var fight_button := UiFactory.button(tr("UI_TO_BATTLE"))
	fight_button.pressed.connect(_on_to_battle_pressed)
	buttons.add_child(fight_button)
	var back_button := UiFactory.button(tr("UI_BACK"), "ui_back")
	back_button.pressed.connect(App.back_or_menu)
	buttons.add_child(back_button)


func _make_line(text: String) -> Label:
	var label := UiFactory.label(text)
	return label


## Способности врага: группировка по цели (11.3 «кто + что»): заголовок цели
## + строки «иконка + название» с тултипами. Цели all_* — группа фигур;
## клетки (c8/d8/e8/f8) — фигура из FEN фазы.
func _fill_enemy_abilities(box: VBoxContainer, phase: Dictionary) -> void:
	var upgrades: Array = phase.get("enemy_upgrades", [])
	if upgrades.is_empty():
		var none := UiFactory.label(tr("UI_ENEMY_NO_ABILITIES"))
		none.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
		box.add_child(none)
		return
	var stage_state := GameState.from_fen(str(phase.get("fen", "")))
	var groups: Dictionary = {}
	var group_order: Array[String] = []
	for upgrade_variant in upgrades:
		var upgrade: Dictionary = upgrade_variant
		var target := str(upgrade.get("target", ""))
		if not groups.has(target):
			groups[target] = []
			group_order.append(target)
		(groups[target] as Array).append(StringName(str(upgrade.get("ability", ""))))
	var abilities_db: Dictionary = ContentDB.abilities
	for target in group_order:
		var header := UiFactory.label(_target_label(str(target), stage_state))
		header.add_theme_color_override("font_color", UiTheme.PURPLE.lightened(0.15))
		box.add_child(header)
		for ability_id in groups[target] as Array:
			var record: Dictionary = abilities_db.get(ability_id, {})
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			box.add_child(row)
			var icon := TextureRect.new()
			icon.custom_minimum_size = Vector2(24, 24)
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.texture = AssetCatalog.texture_for(str(record.get("icon", "")), AbilityCard.kind_color(str(record.get("kind", ""))))
			icon.focus_mode = Control.FOCUS_ALL
			icon.mouse_filter = Control.MOUSE_FILTER_STOP
			row.add_child(icon)
			var name_label := UiFactory.label(tr(str(record.get("name_key", ""))))
			name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(name_label)
			icon.mouse_entered.connect(_tooltip.show_for.bind(record, icon))
			icon.mouse_exited.connect(_tooltip.hide_tooltip)
			icon.focus_entered.connect(_tooltip.show_for.bind(record, icon))
			icon.focus_exited.connect(_tooltip.hide_tooltip)


## Подпись цели способности: all_* — группа (литералы ключей для валидатора);
## клетка — фигура из FEN фазы («Король (e8)»).
func _target_label(target: String, stage_state: GameState) -> String:
	if target.begins_with("all_"):
		match target.substr(4):
			"rooks":
				return tr("UI_TARGET_ALL_ROOKS")
			"pawns":
				return tr("UI_TARGET_ALL_PAWNS")
			"knights":
				return tr("UI_TARGET_ALL_KNIGHTS")
			"bishops":
				return tr("UI_TARGET_ALL_BISHOPS")
			"queens":
				return tr("UI_TARGET_ALL_QUEENS")
			"kings":
				return tr("UI_TARGET_ALL_KINGS")
		return target
	# Клетка вида "e8".
	if target.length() >= 2:
		var file := target.substr(0, 1).to_lower().unicode_at(0) - 97
		var rank := target.substr(1, 1).to_int() - 1
		if file >= 0 and file < 8 and rank >= 0 and rank < 8 and stage_state != null:
			var piece := stage_state.piece_at(C.square(file, rank))
			if piece != null:
				return tr("UI_TARGET_SQUARE").format({
					"piece": tr("HERO_" + str(piece.type).to_upper() + "_NAME"),
					"square": target,
				})
	return target


## Читаемое имя профиля AI (7.2; литералы — для валидатора ключей).
func _ai_profile_text(profile: String) -> String:
	match profile:
		"recruit":
			return tr("UI_AI_RECRUIT")
		"regular":
			return tr("UI_AI_REGULAR")
		"veteran":
			return tr("UI_AI_VETERAN")
		"elite":
			return tr("UI_AI_ELITE")
		"boss":
			return tr("UI_AI_BOSS")
	return profile


func _on_to_battle_pressed() -> void:
	if not _resume:
		# Узел отмечается ТОЛЬКО здесь (промпт M6B: «В бой» — enter_node).
		if not _run.enter_node(_node_id):
			App.goto_scene("map")
			return
	var content := ContentDB.get_content()
	if _resume:
		_stage = _runner.restore_stage(_run, content)
	else:
		_stage = _runner.prepare_stage(_run, _encounter_id, _stage_index, content)
	if _stage == null:
		App.goto_scene("map")
		return
	SaveService.save_run(_run)
	_show_board()


# ============================================================================
# Бой: доска + HUD (11.3)
# ============================================================================

func _show_board() -> void:
	_briefing_root.visible = false
	_board_root = Control.new()
	_board_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_board_root)
	# Рамка доски #2A1F2D (11.3): 8 px вокруг поля 640; поле — в (40, 40).
	var frame := ColorRect.new()
	frame.color = UiTheme.BOARD_FRAME
	frame.position = Vector2(32, 32)
	frame.size = Vector2(656, 656)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board_root.add_child(frame)
	_board = BoardView.new()
	_board.position = Vector2(40, 40)
	_board_root.add_child(_board)
	_board.render(_stage)
	# Ввод: единый контроллер (drag + click-click + клавиатура, 11.4).
	_board_input = BoardInputController.new()
	_board.add_child(_board_input)
	_board_input.setup(_board)
	_board_input.set_state(_stage)
	_board_input.set_interactive_color(_stage.side_to_move)
	_board_input.move_requested.connect(_on_move_requested)
	_board_input.selection_changed.connect(_on_selection_changed)
	_board_input.set_input_enabled(true)
	# Каркас FSM боя (13.7; поведение — M6C).
	_battle_controller = BattleController.new()
	_battle_controller.run_state = _run
	_battle_controller.encounter_runner = _runner
	_battle_controller.encounter_id = StringName(_encounter_id)
	_battle_controller.stage_index = _stage_index
	_battle_controller.stage = _stage
	add_child(_battle_controller)
	_battle_controller.enter_state(BattleController.State.WAITING_INPUT)
	_build_hud()
	_refresh_hud()


func _build_hud() -> void:
	# Верхняя полоса (11.3): название встречи/фазы + очередь хода + «В меню».
	var top := HBoxContainer.new()
	top.position = Vector2(40, 2)
	top.size = Vector2(1200, 30)
	top.add_theme_constant_override("separation", 16)
	_board_root.add_child(top)
	var phase_text := tr(str(_encounter.get("name_key", "")))
	var phase := _phase()
	if not phase.is_empty():
		phase_text += " · " + tr(str(phase.get("name_key", "")))
	var phase_label := UiFactory.label(phase_text)
	# В HBox-строке autowrap сжимает лейбл до ~1 символа (столбик + взрыв
	# высоты) — см. комментарий в map.gd.
	phase_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	phase_label.add_theme_color_override("font_color", UiTheme.GOLD)
	phase_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(phase_label)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	_turn_label = UiFactory.label("")
	_turn_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_turn_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_turn_label)
	var menu_button := UiFactory.button(tr("UI_TO_MENU"), "ui_back")
	menu_button.pressed.connect(_on_to_menu_pressed)
	top.add_child(menu_button)
	# Правая панель x≈720…1240 (11.3).
	var panel := UiFactory.panel()
	panel.position = Vector2(716, 40)
	panel.size = Vector2(528, 640)
	_board_root.add_child(panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)
	var enemy_name := UiFactory.label(tr("UI_ENEMY") + ": " + tr(str(_encounter.get("name_key", ""))))
	enemy_name.add_theme_color_override("font_color", UiTheme.GOLD)
	vbox.add_child(enemy_name)
	var ai_label := UiFactory.label(tr("UI_AI_PROFILE").format({"profile": _ai_profile_text(str(_encounter.get("ai_profile", "")))}))
	ai_label.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	vbox.add_child(ai_label)
	var abilities_title := UiFactory.label(tr("UI_ENEMY_ABILITIES"))
	abilities_title.add_theme_color_override("font_color", UiTheme.PURPLE.lightened(0.15))
	vbox.add_child(abilities_title)
	var abilities_box := VBoxContainer.new()
	abilities_box.add_theme_constant_override("separation", 4)
	vbox.add_child(abilities_box)
	_fill_enemy_abilities(abilities_box, phase)
	# Герои: прокрутка на случай длинного списка способностей врага.
	_heroes_scroll = ScrollContainer.new()
	_heroes_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_heroes_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(_heroes_scroll)
	_heroes_box = VBoxContainer.new()
	_heroes_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_heroes_box.add_theme_constant_override("separation", 6)
	_heroes_scroll.add_child(_heroes_box)
	# Низ панели: ходы, статус, кнопки.
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 16)
	vbox.add_child(bottom)
	_moves_label = UiFactory.label("")
	_moves_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_moves_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bottom.add_child(_moves_label)
	_status_label = UiFactory.label("")
	_status_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_status_label.add_theme_color_override("font_color", UiTheme.DANGER)
	_status_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bottom.add_child(_status_label)
	var spacer2 := Control.new()
	spacer2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(spacer2)
	var help_button := UiFactory.button(tr("UI_HELP"))
	help_button.pressed.connect(func(): App.goto_scene("help"))
	bottom.add_child(help_button)
	var pause_button := UiFactory.button(tr("UI_PAUSE"))
	pause_button.pressed.connect(_on_pause_pressed)
	bottom.add_child(pause_button)
	# Нижняя контекстная подсказка (11.3).
	_hint_label = UiFactory.label("")
	_hint_label.position = Vector2(40, 688)
	_hint_label.size = Vector2(640, 28)
	_hint_label.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	_board_root.add_child(_hint_label)
	# Пауза — меню M6C; здесь заглушка.
	_pause_dialog = AcceptDialog.new()
	_pause_dialog.title = tr("UI_PAUSE")
	_pause_dialog.dialog_text = tr("UI_PAUSE_STUB")
	_pause_dialog.ok_button_text = tr("UI_OK")
	add_child(_pause_dialog)


func _on_pause_pressed() -> void:
	_pause_dialog.popup_centered()


func _on_to_menu_pressed() -> void:
	SaveService.save_run(_run)
	App.goto_scene("map")


# ============================================================================
# Отладка (14.4; только OS.is_debug_build()): F5/F6/F7
# ============================================================================

func _unhandled_input(event: InputEvent) -> void:
	if not OS.is_debug_build():
		return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match (event as InputEventKey).keycode:
		KEY_F5:
			_debug_add_xp()
		KEY_F6:
			_debug_skip_battle()
		KEY_F7:
			_toggle_debug_overlay()
		_:
			pass


## F5: +10 XP всем героям (черновики за уровни — в pending_drafts; разрешение
## оверлеев — M6C). XP синхронизируется в run и сохраняется.
func _debug_add_xp() -> void:
	var events: Array = []
	for hero: StringName in XpSystem.HERO_ORDER:
		XpSystem.add_xp(_stage, hero, 10, events)
	_runner._sync_heroes_from_state(_run, _stage)
	SaveService.save_run(_run)
	_refresh_hud()
	print("Debug F5: +10 XP всем героям (событий: %d, pending_drafts: %d)" % [events.size(), _stage.pending_drafts.size()])


## F6: пропустить бой (победа белых). Полный finish_stage (XP-награда стадии,
## подвиги, черновики, complete_node) — M6C (CHECKING_OUTCOME/RESULT).
func _debug_skip_battle() -> void:
	_stage.status = C.STATUS_WHITE_WON
	_board.render(_stage)
	_refresh_hud()
	print("Debug F6: бой пропущен — победа белых (полный finish_stage — M6C)")


## F7: оверлей — способности врага (кто + что) + debug-состояние боя.
func _toggle_debug_overlay() -> void:
	if _debug_overlay != null:
		_debug_overlay.visible = not _debug_overlay.visible
		return
	_debug_overlay = Control.new()
	_debug_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_debug_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := UiFactory.panel()
	panel.position = Vector2(360, 90)
	panel.size = Vector2(520, 540)
	_debug_overlay.add_child(panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(vbox)
	var title := UiFactory.label(tr("UI_DEBUG_OVERLAY_TITLE"))
	title.add_theme_color_override("font_color", UiTheme.GOLD)
	vbox.add_child(title)
	var abilities_title := UiFactory.label(tr("UI_ENEMY_ABILITIES"))
	abilities_title.add_theme_color_override("font_color", UiTheme.PURPLE.lightened(0.15))
	vbox.add_child(abilities_title)
	var abilities_box := VBoxContainer.new()
	vbox.add_child(abilities_box)
	_fill_enemy_abilities(abilities_box, _phase())
	var state_label := UiFactory.label(_debug_state_text())
	state_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	state_label.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	vbox.add_child(state_label)
	_board_root.add_child(_debug_overlay)


## Debug-состояние для F7 (техзначения: id/числа — без ключей локализации).
func _debug_state_text() -> String:
	var phases: Array = _encounter.get("phases", [])
	var ai_seed: Variant = _run.battle_snapshot.get("ai_seed", "-")
	var fsm_name := "?"
	if _battle_controller != null:
		fsm_name = str(BattleController.State.keys()[int(_battle_controller.state)])
	return tr("UI_DEBUG_STATE").format({
		"node": _node_id,
		"encounter": _encounter_id,
		"stage": "%d/%d" % [_stage_index + 1, maxi(phases.size(), 1)],
		"seed": str(ai_seed),
		"ply": int(_stage.ply),
		"status": str(_stage.status),
		"fsm": fsm_name,
	})


# ============================================================================
# Ходы M6B: apply_move локально (полный цикл с AI — M6C)
# ============================================================================

func _on_move_requested(from: int, to: int, ability_id: StringName, promotion: StringName) -> void:
	var move := _board_input.resolve_move(from, to, ability_id, promotion)
	if move == null:
		push_warning("Battle: ход (%d->%d) не найден среди легальных" % [from, to])
		return
	var result := Rules.apply_move(_stage, move)
	_stage = result["state"]
	_runner.after_move(_run, _stage, result["events"])
	_board.render(_stage)
	_board_input.set_state(_stage)
	# M6B: ходят обе стороны без ИИ — интерактивный цвет = сторона хода.
	_board_input.set_interactive_color(_stage.side_to_move)
	if _battle_controller != null:
		_battle_controller.stage = _stage
	_refresh_hud()


func _on_selection_changed(_from_square: int) -> void:
	_refresh_hint()


func _refresh_hud() -> void:
	_set_turn_label(false)
	_moves_label.text = tr("UI_MOVE_COUNTER").format({"done": int(_stage.ply / 2), "max": int(_stage.move_limit_plies / 2)})
	_refresh_status()
	_refresh_heroes()
	_refresh_hint()


## Индикатор очереди хода (11.3). M6B: всегда «Ваш ход»; «Противник думает…»
## подключит M6C (AI_THINKING).
func _set_turn_label(thinking: bool) -> void:
	_turn_label.text = tr("UI_TURN_AI") if thinking else tr("UI_TURN_YOURS")


func _refresh_status() -> void:
	var parts: Array[String] = []
	if _stage.status == C.STATUS_ONGOING:
		var king_square := _stage.get_king_square(_stage.side_to_move)
		if king_square >= 0 and AttackMap.is_square_attacked(_stage, king_square, 1 - _stage.side_to_move):
			parts.append(tr("UI_STATUS_CHECK"))
	var max_repetition := 0
	for count_variant in _stage.repetition_counts.values():
		max_repetition = maxi(max_repetition, int(count_variant))
	if max_repetition >= 2:
		parts.append(tr("UI_STATUS_REPETITION").format({"n": max_repetition}))
	_status_label.text = " · ".join(parts)


func _refresh_heroes() -> void:
	for child in _heroes_box.get_children():
		child.queue_free()
	# Остаток per_side-способностей (per_piece виден пипсами на доске);
	# список способностей героя — stage.heroes[hero].abilities (set_hero_abilities).
	var side_counters: Dictionary = _stage.side_usage.get(C.WHITE, {})
	var remaining: Dictionary = {}
	for hero: StringName in XpSystem.HERO_ORDER:
		var hero_data: Dictionary = _stage.heroes.get(hero, {"xp": 0, "level": 1, "abilities": []})
		for ability_variant in hero_data.get("abilities", []):
			var ability := StringName(str(ability_variant))
			if AbilitySystem.get_scope(ability) == &"per_side":
				remaining[ability] = tr("UI_USES_SIDE").format({"n": int(side_counters.get(ability, 0))})
	for hero: StringName in XpSystem.HERO_ORDER:
		var data: Dictionary = _stage.heroes.get(hero, {"xp": 0, "level": 1, "abilities": []})
		var card := HeroCard.new()
		card.setup(hero, int(data.get("xp", 0)), int(data.get("level", 1)), data.get("abilities", []), _tooltip, remaining)
		_heroes_box.add_child(card)


## Контекстная подсказка (11.3): исход > шах > контекст ввода.
func _refresh_hint() -> void:
	var text := ""
	if _stage.status == C.STATUS_WHITE_WON:
		text = tr("UI_HINT_WHITE_WON")
	elif _stage.status == C.STATUS_BLACK_WON:
		match _stage.end_reason:
			C.END_REASON_STALEMATE:
				text = tr("UI_HINT_STALEMATE")
			C.END_REASON_REPETITION:
				text = tr("UI_HINT_REPETITION")
			C.END_REASON_MOVE_LIMIT:
				text = tr("UI_HINT_MOVE_LIMIT")
			_:
				text = tr("UI_HINT_BLACK_WON")
	else:
		var king_square := _stage.get_king_square(_stage.side_to_move)
		if king_square >= 0 and AttackMap.is_square_attacked(_stage, king_square, 1 - _stage.side_to_move):
			text = tr("UI_STATUS_CHECK")
		elif _board_input != null and _board_input.has_selection():
			text = tr("UI_HINT_SELECTED")
		else:
			text = tr("UI_HINT_SELECT")
	_hint_label.text = text
	# Завершённая стадия: ввод заблокирован (итог стадии/встречи — M6C).
	if _board_input != null:
		_board_input.set_input_enabled(_stage.status == C.STATUS_ONGOING)