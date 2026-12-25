# scenes/battle.gd
# Battle — экран боя (SPECIFICATION.md, 3.2, 11.3, 13.7; задачи M6B+M6C).
# Два состояния: БРИФИНГ (имя врага, силуэт-портрет, способности врага по
# целям, сложность AI, награда XP, «В бой»/«Назад») и БОЙ (доска 640 px в
# (40, 40) с рамкой, верхняя полоса, правая панель x≈720…1240, нижняя
# подсказка). Вход: {"node_id": ...} — новый узел (брифинг -> «В бой» ->
# enter_node + prepare_stage + снимок); {"resume": true} — восстановление
# стадии из battle_snapshot БЕЗ брифинга (сразу WAITING_INPUT, 13.7).
#
# M6C: логика боя — BattleController (13.7/16.4): ходы игрока -> события ->
# подвиги (UnlockOverlay FIFO) -> черновики (DraftOverlay по очереди) -> AI
# (AIService, «Противник думает…») -> исход стадии (фаза/итоги). Сцена —
# представление: рендер, звук событий (AudioService.play_sfx, базовая версия
# M7), оверлеи (черновик/уведомление/итоги/пауза/фаза/настройки/справка).
# Сцены не содержат правил: логика — core/ + presentation/.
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
# M7 фикс (11.2 «справка по фигуре»): панель способностей+остатков фигуры;
# hover_piece/info_requested раньше не были подключены к сцене боя.
var _piece_help: PieceHelp = null
## Закреплённая справка (ПКМ/F1): uid фигуры в _stage; -1 — не закреплена.
var _piece_help_uid := -1
# M7: контейнер доски (рамка+поле) — цель тряски (12.3: трясётся КОНТЕЙНЕР
# доски, не весь UI); рамка — палитра босс-фазы; слой «отдачи» (частицы/
# виньетка/вспышки/тряска/текст).
var _board_wrap: Control = null
var _board_frame: ColorRect = null
var _juice: Juice = null

var _briefing_root: Control = null
var _board_root: Control = null
var _turn_label: Label = null
var _moves_label: Label = null
var _status_label: Label = null
var _hint_label: Label = null
var _heroes_scroll: ScrollContainer = null
var _heroes_box: VBoxContainer = null
var _enemy_abilities_box: VBoxContainer = null
var _pause_button: Button = null
var _debug_overlay: Control = null

# M6C-оверлеи (создаются лениво, освобождаются по завершению очереди).
var _draft_overlay: DraftOverlay = null
var _unlock_overlay: UnlockOverlay = null
var _result_overlay: BattleResult = null
var _pause_menu: PauseMenu = null
## Оверлей-сцена настроек/справки (поверх боя — состояние боя не теряется).
var _overlay_scene: Control = null
var _phase_overlay: Control = null
## Исход последнего battle_finished (won/boss_won) — для «Продолжить».
var _finish_outcome := ""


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
	if _resume:
		# «Продолжить» (13.7): брифинг не обязателен — стадия уже начата.
		var content := ContentDB.get_content()
		_stage = _runner.restore_stage(_run, content)
		if _stage == null:
			App.goto_scene("map")
			return
		_start_battle()
	else:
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
	_start_battle()


# ============================================================================
# Бой: доска + HUD (11.3) + конвейер контроллера (13.7)
# ============================================================================

func _start_battle() -> void:
	if _briefing_root != null:
		_briefing_root.visible = false
	_board_root = Control.new()
	_board_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_board_root)
	# M7 (12.3/12.6): контейнер доски (рамка+поле) — ONLY он трясётся; HUD и
	# оверлеи живут ВНЕ контейнера (в _board_root) и не дрожат.
	_board_wrap = Control.new()
	_board_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board_root.add_child(_board_wrap)
	# Рамка доски #2A1F2D (11.3): 8 px вокруг поля 640; поле — в (40, 40).
	_board_frame = ColorRect.new()
	_board_frame.color = UiTheme.BOARD_FRAME
	_board_frame.position = Vector2(32, 32)
	_board_frame.size = Vector2(656, 656)
	_board_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board_wrap.add_child(_board_frame)
	_board = BoardView.new()
	_board.position = Vector2(40, 40)
	_board_wrap.add_child(_board)
	_board.render(_stage)
	# M7: слой «отдачи» — над доской, ПОД оверлеями (те добавляются позже).
	_juice = Juice.new()
	_board_root.add_child(_juice)
	_juice.shake_target = _board_wrap
	# Ввод: единый контроллер (drag + click-click + клавиатура, 11.4).
	# M6C: чёрные — AI; интерактивный цвет только БЕЛЫЕ (в свой ход).
	_board_input = BoardInputController.new()
	_board.add_child(_board_input)
	_board_input.setup(_board)
	_board_input.set_state(_stage)
	_board_input.set_interactive_color(C.WHITE)
	_board_input.move_requested.connect(_on_move_requested)
	_board_input.selection_changed.connect(_on_selection_changed)
	_board_input.set_input_enabled(true)
	# M7 фикс (11.2): справка по фигуре — наведение (временно) + ПКМ/F1
	# (закрепление). Панель над доской, под оверлеями (добавляются позже).
	_piece_help_uid = -1
	_piece_help = PieceHelp.new()
	_board_root.add_child(_piece_help)
	_board_input.hover_piece.connect(_on_hover_piece)
	_board_input.info_requested.connect(_on_piece_info_requested)
	# Контроллер боя (13.7; логика — presentation/, 16.4).
	_battle_controller = BattleController.new(ContentDB.get_content())
	_battle_controller.run_state = _run
	_battle_controller.encounter_runner = _runner
	_battle_controller.encounter_id = StringName(_encounter_id)
	_battle_controller.stage_index = _stage_index
	_battle_controller.stage = _stage
	_battle_controller.encounter = _encounter
	add_child(_battle_controller)
	_wire_controller()
	_build_hud()
	_refresh_hud()
	# Музыка боя (12.5): App.scene_changed уже включил «battle» — босс
	# переопределяет тему; boss_intro — звук интро.
	if str(_encounter.get("tier", "")) == "boss":
		AudioService.play_sfx("boss_intro")
		AudioService.play_music("boss")
	else:
		AudioService.play_music("battle")
	_battle_controller.enter_state(BattleController.State.WAITING_INPUT)


## Связка сигналов контроллера со сценой (13.7: сцена — представление).
func _wire_controller() -> void:
	_battle_controller.state_changed.connect(_on_controller_state)
	_battle_controller.move_applied.connect(_on_move_applied)
	_battle_controller.unlock_shown.connect(_on_unlock_shown)
	_battle_controller.unlock_queue_done.connect(_on_unlock_queue_done)
	_battle_controller.draft_ready.connect(_on_draft_ready)
	_battle_controller.draft_queue_done.connect(_on_draft_queue_done)
	_battle_controller.draft_resolved.connect(_on_draft_resolved)
	_battle_controller.phase_transition_ready.connect(_on_phase_transition)
	_battle_controller.battle_finished.connect(_on_battle_finished)
	_battle_controller.paused_changed.connect(_on_paused_changed)


func _on_controller_state(next: BattleController.State) -> void:
	if _battle_controller != null and _battle_controller.stage != null:
		_stage = _battle_controller.stage
	_set_turn_label(next == BattleController.State.AI_THINKING)
	_refresh_input_state()
	if _board != null and _stage != null:
		_board.render(_stage)
		if _board_input != null:
			_board_input.set_state(_stage)
	_refresh_hud()
	if _pause_button != null:
		_pause_button.disabled = not _can_pause()


## Ввод по доске: только WAITING_INPUT и не на паузе (13.7).
func _refresh_input_state() -> void:
	if _board_input == null or _battle_controller == null:
		return
	var can_play: bool = _battle_controller.state == BattleController.State.WAITING_INPUT and not _battle_controller.paused
	_board_input.set_input_enabled(can_play)


func _on_move_applied(move: Move, events: Array, _is_player: bool) -> void:
	_stage = _battle_controller.stage
	_board.render(_stage)
	_board_input.set_state(_stage)
	# M7 фикс (11.2): временная справка по наведению устарела после хода
	# (карта атак/остатки изменились) — скрыть; закреплённую обновит _refresh_hud.
	if _piece_help_uid < 0 and _piece_help != null:
		_piece_help.hide_help()
	_play_event_sounds(events, move)
	var duration := _animate_move(move, events, _board_input.last_move_was_drag)
	_schedule_anim_done(duration, events)


## Пауза темпа (12.3): длительность = максимум эффектов хода + зазор; мат —
## не менее 0.6 с (12.3 строка 9). Скорость анимаций (настройка) масштабирует
## паузу; Space (Engine.time_scale) ускоряет ТАЙМЕР — без изменения логики.
func _schedule_anim_done(duration: float, events: Array) -> void:
	var is_checkmate := _stage != null and _stage.status != C.STATUS_ONGOING \
			and _stage.end_reason == C.END_REASON_CHECKMATE
	var delay := maxf(duration + 0.06, 0.16)
	if is_checkmate:
		delay = maxf(delay, 0.62)
	var speed := int(Settings.get_setting(Settings.KEY_ANIMATION_SPEED))
	delay *= 100.0 / maxf(1.0, float(speed))
	await get_tree().create_timer(delay).timeout
	if is_inside_tree() and is_instance_valid(_battle_controller):
		_battle_controller.move_animation_done()


## Звуки событий хода (12.5). Спецход С взятием — звук capture (12.3 строка 8:
## «не перекрывать capture»); drop играет аниматор при приземлении.
func _play_event_sounds(events: Array, move: Move) -> void:
	for event_variant in events:
		var event: Dictionary = event_variant
		match StringName(str(event.get("type", ""))):
			GameEvents.PIECE_CAPTURED:
				var captured_type := StringName(str(event.get("captured_type", "")))
				var heavy: bool = captured_type == C.TYPE_QUEEN or captured_type == C.TYPE_ROOK
				AudioService.play_sfx("capture_heavy" if heavy else "capture")
			GameEvents.CHECK:
				AudioService.play_sfx("check")
			GameEvents.PROMOTED:
				AudioService.play_sfx("promote")
			GameEvents.CASTLED, GameEvents.PHOENIX_ARMED, \
			GameEvents.PHOENIX_RETURNED, GameEvents.LAST_STAND_TRIGGERED:
				AudioService.play_sfx("special_move")
			GameEvents.SPECIAL_MOVE:
				var captured := move != null and bool(move.flags.get("capture", false))
				AudioService.play_sfx("capture" if captured else "special_move")
			GameEvents.SWAP_APPLIED:
				AudioService.play_sfx("swap")
			_:
				pass
	if _stage != null and _stage.status != C.STATUS_ONGOING and _stage.end_reason == C.END_REASON_CHECKMATE:
		AudioService.play_sfx("checkmate")


# ============================================================================
# Анимация хода (M7; 12.3/12.4): слайды/приземления/частицы/тряска/виньетка
# ============================================================================

## Центр клетки в координатах сцены (поле 640 в (40, 40); клетка 80).
func _board_center(square: int) -> Vector2:
	return Vector2(40, 40) + BoardView.square_to_pos(square) + Vector2(40, 40)


## Анимация хода: возвращает МАКСИМАЛЬНУЮ длительность эффектов (с) —
## _schedule_anim_done ждёт её. Логика от длительностей НЕ зависит (12.6).
func _animate_move(move: Move, events: Array, was_drag: bool) -> float:
	var max_duration := 0.0
	var is_checkmate := _stage != null and _stage.status != C.STATUS_ONGOING \
			and _stage.end_reason == C.END_REASON_CHECKMATE
	for event_variant in events:
		var event: Dictionary = event_variant
		match StringName(str(event.get("type", ""))):
			GameEvents.PIECE_CAPTURED:
				max_duration = maxf(max_duration, _animate_capture(event))
			GameEvents.CHECK:
				_animate_check(event)
			GameEvents.PROMOTED:
				var to := int(event.get("to", -1))
				if to >= 0 and _juice != null:
					_juice.flash_at(_board_center(to), UiTheme.GOLD, 80.0)
					max_duration = maxf(max_duration, 0.18)
			GameEvents.CASTLED:
				max_duration = maxf(max_duration, _animate_castle_rook(event))
			GameEvents.SPECIAL_MOVE:
				max_duration = maxf(max_duration, _animate_special_trail(move, event))
			GameEvents.SWAP_APPLIED:
				max_duration = maxf(max_duration, _animate_swap(event))
	if is_checkmate:
		_animate_checkmate()
		max_duration = maxf(max_duration, 0.6)
	if _board != null and move != null:
		max_duration = maxf(max_duration, _animate_moved_piece(move, was_drag))
	return max_duration


## Взятие (12.3 строка 5): призрак рассыпается (8-12 частиц), вспышка, тряска
## 2 px (ферзь/ладья — 3-4 px); 0.2-0.26 с.
func _animate_capture(event: Dictionary) -> float:
	var square := int(event.get("square", -1))
	if square < 0 or _board == null:
		return 0.0
	var captured_type := StringName(str(event.get("captured_type", "")))
	var captured_color := int(event.get("captured_color", C.WHITE))
	var center := _board_center(square)
	# Призрак взятой фигуры: сжатие + растворение (фонд — отдельно от _pieces,
	# переживает render до завершения твина).
	var ghost := TextureRect.new()
	ghost.texture = AssetCatalog.piece_texture(captured_type, captured_color == C.WHITE)
	ghost.size = Vector2(80, 80)
	ghost.position = BoardView.square_to_pos(square)
	ghost.pivot_offset = ghost.size * 0.5
	ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ghost.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_board.add_child(ghost)
	var heavy := captured_type == C.TYPE_QUEEN or captured_type == C.TYPE_ROOK
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(ghost, "scale", Vector2.ONE * 0.8, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(ghost, "modulate:a", 0.0, 0.24)
	tween.chain().tween_callback(ghost.queue_free)
	if _juice != null:
		var colors := [UiTheme.WHITE_PIECE, UiTheme.WHITE_PIECE_GOLD] if captured_color == C.WHITE \
				else [UiTheme.BLACK_PIECE.lightened(0.25), UiTheme.BLACK_PIECE_ACCENT]
		_juice.burst_colors(center, "debris", 10, colors)
		_juice.flash_at(center, Color.WHITE, 96.0)
		# Ферзь/ладья — 3-4 px, остальные — 2 px (12.3 строка 5).
		_juice.shake(3.5 if heavy else 2.0, 0.22)
	return 0.26


## Шах (12.3 строка 7): виньетка-пульс 0.35 с + всплывающий текст; красная
## рамка короля рисуется BoardView (render), звук — _play_event_sounds.
func _animate_check(event: Dictionary) -> void:
	if _juice == null:
		return
	_juice.vignette_pulse(0.35)
	var square := int(event.get("square", -1))
	if square >= 0:
		_juice.float_text(tr("UI_STATUS_CHECK"), _board_center(square) + Vector2(0, -24), UiTheme.DANGER, 26)


## Мат (12.3 строка 9): усиленная вспышка + тряска 4-6 px + затемнение доски;
## 0.6 с (пауза темпа не короче).
func _animate_checkmate() -> void:
	if _juice == null:
		return
	_juice.flash(Color.WHITE, 0.6, 0.5)
	_juice.shake(5.0, 0.5)
	_juice.darken(0.45, 0.5)
	_juice.float_text(tr("UI_CHECKMATE"), Vector2(360, 340), UiTheme.GOLD, 40)


## Спецход (12.3 строка 8): след-искры цвета способности вдоль пути
## (дуга — для прыжков/способность-ходов); 0.2 с.
func _animate_special_trail(move: Move, event: Dictionary) -> float:
	if move == null or _juice == null:
		return 0.0
	var start := _board_center(move.from)
	var end := _board_center(move.to)
	var color := _ability_trail_color(StringName(str(event.get("ability_id", ""))))
	var jump := _is_jump_move(move)
	for i in range(1, 6):
		var t := float(i) / 6.0
		var pos := start.lerp(end, t)
		if jump:
			pos += Vector2(0, -28.0) * sin(t * PI)
		_juice.burst(pos, "spark", 2, color)
	return 0.2


## Обмен (12.3 строка 9): две дуги навстречу + лёгкая вспышка; 0.22 с.
## После render: Moving-piece на клетке `to`, цель — на клетке `from`.
func _animate_swap(event: Dictionary) -> float:
	var from := int(event.get("from", -1))
	var to := int(event.get("to", -1))
	if from < 0 or to < 0 or _board == null:
		return 0.0
	var duration := 0.22
	var mover := _board.piece_view_at(to)
	var target := _board.piece_view_at(from)
	if mover != null:
		mover.position = BoardView.square_to_pos(from)
		_tween_arc(mover, mover.base_position, duration, -20.0)
	if target != null:
		target.position = BoardView.square_to_pos(to)
		_tween_arc(target, target.base_position, duration, 20.0)
	if _juice != null:
		_juice.flash_at(_board_center(from), UiTheme.PURPLE, 72.0, 0.15)
		_juice.flash_at(_board_center(to), UiTheme.PURPLE, 72.0, 0.15)
	return duration


## Рокировка: ладья скользит из старого угла (король — _animate_moved_piece).
func _animate_castle_rook(event: Dictionary) -> float:
	var color := int(event.get("color", C.WHITE))
	var side := str(event.get("side", "K"))
	var home_rank := 0 if color == C.WHITE else 7
	var rook_from := (home_rank << 3) | (7 if side == "K" else 0)
	var rook_to := (home_rank << 3) | (5 if side == "K" else 3)
	if _board == null:
		return 0.0
	var view := _board.piece_view_at(rook_to)
	if view == null:
		return 0.0
	view.position = BoardView.square_to_pos(rook_from)
	var tween := create_tween()
	tween.tween_property(view, "position", view.base_position, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_callback(func():
		AudioService.play_sfx("drop")
		if _juice != null:
			_juice.burst(_board_center(rook_to), "dust", 3, UiTheme.WHITE_PIECE_SHADE))
	return 0.18


## Фигура, сделавшая ход (12.3 строки 2/4, 12.4): drag — приземление с
## overshoot + пыль (0.12-0.18 с); click-click — скольжение/дуга from->to
## (0.14-0.22 с), наклон по вектору в первые 60% полёта, затем к нулю.
func _animate_moved_piece(move: Move, was_drag: bool) -> float:
	var view := _board.piece_view_at(move.to)
	if view == null:
		return 0.0
	var dist_cells := maxi(absi(C.file_of(move.to) - C.file_of(move.from)), absi(C.rank_of(move.to) - C.rank_of(move.from)))
	if was_drag:
		view.position = view.base_position + Vector2(0, -10.0)
		var duration := 0.12 + clampf(float(dist_cells) * 0.008, 0.0, 0.06)
		var tween := create_tween()
		tween.tween_property(view, "position", view.base_position, duration).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_callback(func():
			AudioService.play_sfx("drop")
			if _juice != null:
				_juice.burst(_board_center(move.to), "dust", 4, UiTheme.WHITE_PIECE_SHADE))
		return duration
	# Click-click: скольжение (прыжок — дуга).
	var src := BoardView.square_to_pos(move.from)
	var dst := view.base_position
	var duration := clampf(0.14 + float(dist_cells) * 0.012, 0.14, 0.22)
	view.position = src
	var tween := create_tween()
	if _is_jump_move(move):
		var mid := (src + dst) * 0.5 + Vector2(0, -28.0)
		tween.tween_property(view, "position", mid, duration * 0.5).set_trans(Tween.TRANS_SINE)
		tween.tween_property(view, "position", dst, duration * 0.5).set_trans(Tween.TRANS_SINE)
	else:
		tween.tween_property(view, "position", dst, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	# Наклон по вектору движения: до 60% полёта — наклон, затем к нулю (12.4).
	var lean := clampf(float(C.file_of(move.to) - C.file_of(move.from)) * 0.05, -0.10, 0.10)
	if _reduce_motion():
		lean = 0.0
	if lean != 0.0:
		var rot := create_tween()
		rot.tween_property(view, "rotation", lean, duration * 0.3)
		rot.tween_property(view, "rotation", 0.0, duration * 0.4).set_delay(duration * 0.3)
	tween.tween_callback(func():
		AudioService.play_sfx("drop")
		if _juice != null:
			_juice.burst(_board_center(move.to), "dust", 3, UiTheme.WHITE_PIECE_SHADE))
	return duration


## Дуга: середина со смещением arc_offset, затем к цели (обмен/прыжок).
func _tween_arc(view: Control, dest: Vector2, duration: float, arc_offset: float) -> void:
	var start := view.position
	var mid := (start + dest) * 0.5 + Vector2(0, arc_offset)
	var tween := create_tween()
	tween.tween_property(view, "position", mid, duration * 0.5).set_trans(Tween.TRANS_SINE)
	tween.tween_property(view, "position", dest, duration * 0.5).set_trans(Tween.TRANS_SINE)


## Прыжковый ход (дуга): конь / спецход / рокировка.
func _is_jump_move(move: Move) -> bool:
	if move == null or _stage == null:
		return false
	if move.flags.has("castle_side"):
		return true
	if move.ability_id != &"":
		return true
	var piece: PieceState = _stage.pieces.get(move.piece_uid)
	return piece != null and piece.type == C.TYPE_KNIGHT


## Цвет следа спецхода — цвет типа способности (активная/пассивная/триггер).
func _ability_trail_color(ability: StringName) -> Color:
	var record: Dictionary = ContentDB.abilities.get(ability, {})
	return AbilityCard.kind_color(str(record.get("kind", "")))


func _reduce_motion() -> bool:
	var loop := Engine.get_main_loop()
	if loop is SceneTree:
		var settings: Node = (loop as SceneTree).root.get_node_or_null("Settings")
		if settings != null:
			return bool(settings.get_setting(Settings.KEY_REDUCE_MOTION))
	return false


# ============================================================================
# Оверлеи контроллера: уведомления / черновики / фаза / итоги
# ============================================================================

func _on_unlock_shown(notification: Dictionary) -> void:
	if _unlock_overlay == null:
		_unlock_overlay = UnlockOverlay.new()
		_unlock_overlay.closed.connect(_on_unlock_closed)
		_board_root.add_child(_unlock_overlay)
	_unlock_overlay.setup(notification)
	_spawn_unlock_sparks()


## M7 (12.3 строка 13): искры вокруг карточек подвига (золотая рамка и вспышка
## — в UnlockOverlay; звук — там же; БЕЗ тряски). Позиции карточек валидны
## после кадра раскладки.
func _spawn_unlock_sparks() -> void:
	if _unlock_overlay == null or _juice == null:
		return
	await get_tree().process_frame
	if not is_inside_tree() or _unlock_overlay == null:
		return
	for center in _unlock_overlay.card_centers():
		_juice.burst(center, "spark", 6, UiTheme.GOLD)


func _on_unlock_closed() -> void:
	if _battle_controller != null:
		_battle_controller.unlock_closed()


func _on_unlock_queue_done() -> void:
	if _unlock_overlay != null:
		_unlock_overlay.queue_free()
		_unlock_overlay = null


func _on_draft_ready(payload: Dictionary) -> void:
	if _draft_overlay == null:
		_draft_overlay = DraftOverlay.new()
		_draft_overlay.draft_picked.connect(_on_draft_picked)
		_board_root.add_child(_draft_overlay)
	_draft_overlay.setup(payload)
	# M7 (12.3 строка 11): level_up + вспышка карточки героя в правой панели.
	AudioService.play_sfx("level_up")
	_flash_hero_card(StringName(str(payload.get("hero", ""))))


## Вспышка карточки героя (12.3 строка 11: 0.25 с) — панель героев справа.
func _flash_hero_card(hero: StringName) -> void:
	if _heroes_box == null or hero == StringName():
		return
	for child in _heroes_box.get_children():
		var card := child as HeroCard
		if card != null and card.hero_id == hero:
			card.modulate = Color(1.6, 1.5, 1.2)
			var tween := create_tween()
			tween.tween_property(card, "modulate", Color.WHITE, 0.25)


func _on_draft_picked(ability_id: StringName) -> void:
	if _battle_controller != null:
		_battle_controller.draft_chosen(ability_id)


func _on_draft_queue_done() -> void:
	if _draft_overlay != null:
		_draft_overlay.queue_free()
		_draft_overlay = null


func _on_draft_resolved(_pick_result: Dictionary) -> void:
	# Способность выдана живым фигурам героя — перерисовать доску (пипсы) + HUD.
	if _battle_controller != null:
		_stage = _battle_controller.stage
	if _board != null:
		_board.render(_stage)
	_refresh_hud()


func _on_phase_transition(next_stage_index: int) -> void:
	_stage_index = next_stage_index
	_stage = _battle_controller.stage
	# M7 фикс: новая фаза = новое состояние стадии — uid фигур начинаются
	# заново, закреплённая панель может указать на «тот же» uid другой фигуры
	# — снять закрепление.
	_piece_help_uid = -1
	if _piece_help != null:
		_piece_help.hide_help()
	_board.render(_stage)
	_board_input.set_state(_stage)
	_refresh_hud()
	# Фаза босса (12.3 строка 15): белая вспышка + тряска 6 px + смена палитры
	# (рамка -> босс-оттенок); 0.8 с, ввод заблокирован FSM (PHASE_TRANSITION).
	AudioService.play_sfx("boss_phase")
	if _juice != null:
		_juice.flash(Color.WHITE, 0.8, 0.7)
		_juice.shake(6.0, 0.6)
	if _board_frame != null:
		_board_frame.color = UiTheme.BOARD_FRAME.lerp(UiTheme.BOSS_ACCENT, 0.22)
	_show_phase_overlay()


## Интро фазы босса (9.1): экран/оверлей -> «Продолжить» -> WAITING_INPUT.
func _show_phase_overlay() -> void:
	var phase := _phase()
	var overlay := Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_board_root.add_child(overlay)
	# Anchors после add_child (ВНУТРИ дерева) — грабли M6B.
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.55)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(bg)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.frame_style())
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	var header := UiFactory.label(tr("UI_PHASE_HEADER").format({"n": _stage_index + 1}))
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	box.add_child(header)
	var title := UiFactory.title_label(tr(str(phase.get("name_key", ""))))
	box.add_child(title)
	var intro := UiFactory.label(tr(str(phase.get("intro_key", ""))))
	intro.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	intro.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	intro.custom_minimum_size = Vector2(480, 0)
	box.add_child(intro)
	var button := UiFactory.button(tr("UI_CONTINUE"))
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(func():
		overlay.queue_free()
		if _phase_overlay == overlay:
			_phase_overlay = null
		if _battle_controller != null:
			_battle_controller.phase_done())
	box.add_child(button)
	_phase_overlay = overlay
	if button.is_inside_tree():
		button.grab_focus()


func _on_battle_finished(payload: Dictionary) -> void:
	_finish_outcome = str(payload.get("outcome", "won"))
	if _finish_outcome == "lost":
		# Поражение (12.3 строка 16): затемнение + заголовок + частицы, затем
		# RunResult (0.8-1.2 с) — раньше переход был мгновенным.
		AudioService.play_sfx("defeat")
		_show_defeat_overlay()
		return
	# won/boss_won — BattleResult; «Продолжить» -> карта или RunResult (босс).
	if _result_overlay == null:
		_result_overlay = BattleResult.new()
		_result_overlay.continue_pressed.connect(_on_result_continue)
		_board_root.add_child(_result_overlay)
	_result_overlay.setup(payload, _run)
	# M7 (12.3 строка 16): победа — конфетти ПОВЕРХ затемнения (слой «отдачи»
	# поднимается по z_index; бой завершён — порядок больше не важен).
	if _juice != null:
		_juice.undarken(0.3)
		_juice.z_index = 10
		_juice.burst_colors(Vector2(360, 200), "confetti", 24,
				[UiTheme.GOLD, UiTheme.PURPLE, UiTheme.WHITE_PIECE])


## Поражение: затемнение + заголовок + частицы, автопереход к RunResult (~1 с).
func _show_defeat_overlay() -> void:
	var overlay := Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_board_root.add_child(overlay)
	# Anchors после add_child (ВНУТРИ дерева) — грабли M6B.
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(bg)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	center.add_child(box)
	var title := UiFactory.title_label(tr("UI_RUN_LOST_TITLE"))
	box.add_child(title)
	var bg_tween := create_tween()
	bg_tween.tween_property(bg, "color:a", 0.6, 0.4)
	if _juice != null:
		_juice.z_index = 10
		_juice.burst_colors(Vector2(360, 240), "confetti", 12,
				[UiTheme.TEXT_DIM, UiTheme.PURPLE.darkened(0.3)])
	await get_tree().create_timer(1.0).timeout
	if is_inside_tree():
		App.goto_scene("run_result")


func _on_result_continue() -> void:
	if _battle_controller != null:
		# complete_node + очистка снимка + сохранение run.json на состояние карты.
		_battle_controller.finalize_encounter()
	if _finish_outcome == "boss_won":
		App.goto_scene("run_result")
	else:
		App.goto_scene("map")


# ============================================================================
# HUD (11.3)
# ============================================================================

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
	# M6C: справка — оверлей поверх боя (состояние боя не теряется).
	help_button.pressed.connect(func(): _open_overlay_scene("help"))
	bottom.add_child(help_button)
	_pause_button = UiFactory.button(tr("UI_PAUSE"))
	_pause_button.pressed.connect(_on_pause_pressed)
	bottom.add_child(_pause_button)
	# Нижняя контекстная подсказка (11.3).
	_hint_label = UiFactory.label("")
	_hint_label.position = Vector2(40, 688)
	_hint_label.size = Vector2(640, 28)
	_hint_label.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	_board_root.add_child(_hint_label)


func _on_to_menu_pressed() -> void:
	# Забег сохраняется на начало текущего боя (снимок записан в начале
	# стадии); «Продолжить» перезапустит стадию (13.7 prompt).
	SaveService.save_run(_run)
	App.goto_scene("map")


# ============================================================================
# Пауза (13.7: ортогональный оверлей) + оверлеи настроек/справки
# ============================================================================

## Пауза доступна только в «игровых» состояниях: в черновике/уведомлении/
## итогах/переходе фазы/брифинге — недоступна (prompt M6C).
func _can_pause() -> bool:
	if _battle_controller == null:
		return false
	match _battle_controller.state:
		BattleController.State.WAITING_INPUT, BattleController.State.AI_THINKING, \
		BattleController.State.ANIMATING_PLAYER_MOVE, BattleController.State.ANIMATING_AI_MOVE:
			return true
		_:
			return false


func _on_pause_pressed() -> void:
	if not _can_pause():
		return
	if _pause_menu == null:
		_pause_menu = PauseMenu.new()
		_pause_menu.resume_requested.connect(_on_pause_resume)
		_pause_menu.settings_requested.connect(func(): _open_overlay_scene("settings"))
		_pause_menu.help_requested.connect(func(): _open_overlay_scene("help"))
		_pause_menu.exit_requested.connect(_on_pause_exit)
		_board_root.add_child(_pause_menu)
	_pause_menu.open()
	_battle_controller.set_paused(true)
	_refresh_input_state()


func _on_pause_resume() -> void:
	if _battle_controller != null:
		# set_paused(false) -> paused_changed: закрытие меню + ввод обратно
		# (отложенный результат AI применится контроллером — «не терять»).
		_battle_controller.set_paused(false)


func _on_paused_changed(paused: bool) -> void:
	if not paused and _pause_menu != null:
		_pause_menu.close()
	_refresh_input_state()
	if _pause_button != null:
		_pause_button.disabled = not _can_pause()


func _on_pause_exit() -> void:
	# Забег сохраняется на начало текущего боя (снимок уже записан —
	# пересохраняем актуальное состояние; «Продолжить» перезапустит стадию).
	SaveService.save_run(_run)
	App.goto_scene("main_menu")


## Оверлей-сцена (настройки/справка) поверх боя: состояние боя не теряется
## (сцена не выгружается). Возврат — closed-сигнал сцены (кнопка/Esc).
func _open_overlay_scene(scene_name: String) -> void:
	if _overlay_scene != null:
		return
	var path: String = str(App.SCENE_PATHS.get(scene_name, ""))
	if path.is_empty():
		return
	var packed: PackedScene = load(path)
	if packed == null:
		return
	var instance := packed.instantiate()
	_overlay_scene = instance
	instance.closed.connect(_close_overlay_scene)
	_board_root.add_child(instance)


func _close_overlay_scene() -> void:
	if _overlay_scene == null:
		return
	var instance := _overlay_scene
	_overlay_scene = null
	instance.queue_free()


# ============================================================================
# Отладка (14.4; только OS.is_debug_build()): F5/F6/F7
# ============================================================================

func _unhandled_input(event: InputEvent) -> void:
	# M7 (11.6/12.6): Space — ускорение анимаций x3 (Engine.time_scale; таймеры
	# и твины ускоряются, ЛОГИКА хода не меняется — AI-бюджет в реальных мс).
	# Конфликт «Space = подтверждение» не возможен: если фокус на кнопке, Space
	# «съедается» ею (ui_accept) и сюда не доходит; UnlockOverlay закрывается
	# Space сам (дети получают ввод ПЕРВЫМИ) и помечает событие обработанным.
	if event is InputEventKey and (event as InputEventKey).keycode == KEY_SPACE:
		if event.pressed and not event.echo:
			Engine.time_scale = 3.0
		elif not event.pressed:
			Engine.time_scale = 1.0
		return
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
		KEY_ESCAPE:
			_on_esc_pressed()
		_:
			pass


func _exit_tree() -> void:
	# Space мог остаться зажатим при смене сцены — вернуть нормальную скорость.
	Engine.time_scale = 1.0


func _on_esc_pressed() -> void:
	if _overlay_scene != null:
		# Оверлей-сцены (настройки/справка) обрабатывают свой Esc сами (дети
		# получают ввод ПЕРВЫМИ — проверено пробником); сюда доходит «пустой»
		# Esc — закрыть оверлей.
		_close_overlay_scene()
		get_viewport().set_input_as_handled()
		return
	if _pause_menu != null and _pause_menu.visible:
		return  # меню паузы обрабатывает Esc само (скрыть подтверждение/продолжить)
	if _piece_help_uid >= 0:
		# M7 фикс (11.2): Esc сначала снимает закреплённую справку по фигуре,
		# пауза — на втором нажатии.
		_piece_help_uid = -1
		if _piece_help != null:
			_piece_help.hide_help()
		get_viewport().set_input_as_handled()
		return
	if _can_pause():
		_on_pause_pressed()
		get_viewport().set_input_as_handled()


## F5: +10 XP всем героям (черновики — через очереди контроллера; бой
## продолжается в WAITING_INPUT, без AI-хода). XP синхронизируется в run.
func _debug_add_xp() -> void:
	if _battle_controller == null or _battle_controller.state != BattleController.State.WAITING_INPUT:
		print("Debug F5: доступен только в WAITING_INPUT")
		return
	_battle_controller.debug_add_xp(10)
	_refresh_hud()
	print("Debug F5: +10 XP всем героям (pending_drafts: %d)" % [_stage.pending_drafts.size()])


## F6: пропустить бой — победа белых и полный конвейер исхода (XP-награда
## стадии, подвиги, черновики, итог встречи).
func _debug_skip_battle() -> void:
	if _battle_controller == null:
		return
	_battle_controller.debug_force_victory()
	print("Debug F6: бой пропущен — победа белых (конвейер исхода)")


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
		# M7: FPS для замера производительности в бою (12.6: 60 FPS при
		# 1280x720) — F7 оверлей.
		"fps": int(Engine.get_frames_per_second()),
	})


# ============================================================================
# Ходы: BoardInputController -> BattleController.submit_move (13.7)
# ============================================================================

func _on_move_requested(from: int, to: int, ability_id: StringName, promotion: StringName) -> void:
	if _battle_controller == null:
		return
	var move := _board_input.resolve_move(from, to, ability_id, promotion)
	if move == null:
		push_warning("Battle: ход (%d->%d) не найден среди легальных" % [from, to])
		return
	_battle_controller.submit_move(move)


func _on_selection_changed(_from_square: int) -> void:
	_refresh_hint()


## Наведение на фигуру на доске (11.2 «справка по фигуре», M7 фикс): панель
## способностей + остатки использований (ЛЮБОЙ фигуры, не только белых —
## израсходованную способность противника видно). При уходе курсора — скрыть
## (если не закреплена). Пока закреплена — панель не следует за наведением.
func _on_hover_piece(uid: int) -> void:
	if _piece_help == null or _stage == null:
		return
	if uid < 0:
		if _piece_help_uid < 0:
			_piece_help.hide_help()
		return
	if _piece_help_uid >= 0:
		return
	var piece: PieceState = _stage.pieces.get(uid)
	if piece == null or not piece.alive:
		return
	_show_piece_help(piece)


## ПКМ/F1 по фигуре (11.2): закрепить/открепить панель справки. Повторный
## ПКМ по той же фигуре — открепить; Esc — открепить; новый бой/фаза — открепить.
func _on_piece_info_requested(piece: PieceState) -> void:
	if _piece_help == null or piece == null:
		return
	if _piece_help_uid == piece.uid:
		_piece_help_uid = -1
		_piece_help.hide_help()
		return
	_piece_help_uid = piece.uid
	_show_piece_help(piece)


func _show_piece_help(piece: PieceState) -> void:
	if _piece_help == null or _stage == null or _board == null:
		return
	var anchor := _board.global_position + _board.square_to_pos(piece.square) + Vector2(84.0, -6.0)
	_piece_help.show_for(piece, _stage, ContentDB.abilities, anchor, _tooltip)


## Обновить закреплённую панель (после каждого хода/траты способности:
## остатки пересчитываются; фигура пропала/взята — открепить). Из _refresh_hud.
func _refresh_piece_help() -> void:
	if _piece_help == null or _piece_help_uid < 0 or _stage == null:
		return
	var piece: PieceState = _stage.pieces.get(_piece_help_uid)
	if piece == null or not piece.alive:
		_piece_help_uid = -1
		_piece_help.hide_help()
		return
	_piece_help.refresh(piece, _stage, ContentDB.abilities)


func _refresh_hud() -> void:
	_moves_label.text = tr("UI_MOVE_COUNTER").format({"done": int(_stage.ply / 2), "max": int(_stage.move_limit_plies / 2)})
	_refresh_status()
	_refresh_heroes()
	_refresh_hint()
	_refresh_piece_help()


## Индикатор очереди хода (11.3): «Ваш ход» / «Противник думает…» (AI_THINKING).
func _set_turn_label(thinking: bool) -> void:
	if _turn_label != null:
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