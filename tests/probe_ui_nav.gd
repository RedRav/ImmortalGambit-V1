# tests/probe_ui_nav.gd — пробник ручного сценария навигации (обычный режим,
# headless): boot -> menu -> новый забег (seed) -> map -> назад -> «Продолжить»
# активна -> подтверждение перезаписи -> Арсенал -> Настройки -> Справка
# (30 карточек) -> M6B: map -> брифинг -> «В бой» -> доска -> M6C: ход белых
# -> ответ AI (ожидание WAITING_INPUT) -> пауза -> F5 (черновики) -> F6
# (победа -> BattleResult -> «Продолжить» -> map, узел visited) -> «В меню»
# -> F8 (перегенерация с тем же seed). Песочница: user://test_nav_run.json.
#
# Драйвер — вложенный класс Node, добавленный на root (не в сцену): сцена
# меняется, драйвер переживает переходы и может ждать кадры (coroutine на
# живом объекте). Сцены переключаются ОТЛОЖЕННО (App._switch_scene) — каждый
# шаг ждёт settling-кадры. Ожидание AI/анимаций — по РЕАЛЬНОМУ времени
# (create_timer): headless-кадры могут идти быстрее реального времени.
extends Control


func _ready() -> void:
	SaveService.set_run_path_for_tests("user://test_nav_run.json")
	var dir := DirAccess.open("user://")
	if dir != null:
		dir.remove("test_nav_run.json")
	# add_child отложен: root «занят» добавлением этой сцены прямо сейчас.
	get_tree().root.add_child.call_deferred(Driver.new())


# ============================================================================
# Драйвер сценария (живёт на root, переживает смену сцен)
# ============================================================================

class Driver extends Node:
	var _failures: Array[String] = []

	func _ready() -> void:
		run()

	func run() -> void:
		# HEADLESS: viewport по умолчанию 64×64 (проектный размер окна не
		# применяется) — synthetic-клики мыши вне (64,64) не доходят до GUI
		# (доходят только до _input). Ставим размер окна явно (см. также
		# грабли в PROGRESS.md).
		get_tree().root.size = Vector2i(1280, 720)
		await _settle()
		await _step_boot_to_menu()
		await _step_new_run()
		await _step_continue_and_overwrite()
		await _step_arsenal()
		await _step_settings_help()
		await _step_map_battle()
		_finish()

	# Отложенные смены сцены (включая вложенные: boot._ready -> menu) отрабатывают
	# к концу кадра; два кадра — с запасом.
	func _settle() -> void:
		for i in 2:
			await get_tree().process_frame

	func _step_boot_to_menu() -> void:
		App.goto_scene("boot")
		await _settle()
		_check(_current_is("res://scenes/main_menu.tscn"), "boot -> main_menu")

	func _step_new_run() -> void:
		var menu := get_tree().current_scene
		# «Случайный seed»: программная установка .text + явный refresh внутри
		# обработчика (text_changed при программной установке НЕ эмитит — Godot 4.8).
		menu._on_random_seed_pressed()
		_check(menu._seed_info_label.text.begins_with("Seed:"), "кнопка «Случайный seed» обновляет метку")
		# Введённый seed (эмуляция ввода: программно + refresh).
		menu._seed_edit.text = "12345"
		menu._refresh_seed_info()
		_check(menu._seed_info_label.text.contains("12345"), "seed показан как число")
		# Сводку проверяем ДО перехода (меню будет освобождено на map).
		_check(menu._summary_label.text.begins_with("Подвиги"), "сводка профиля отрисована")
		menu._on_new_run_pressed()
		await _settle()
		_check(_current_is("res://scenes/map.tscn"), "новый забег -> map")
		_check(FileAccess.file_exists("user://test_nav_run.json"), "run.json создан")
		var run := SaveService.load_run()
		_check(run != null and run.seed_value == 12345, "seed 12345 сохранён")
		_check(App.last_scene_path == "res://scenes/main_menu.tscn", "last_scene = меню")

	func _step_continue_and_overwrite() -> void:
		App.go_back()
		await _settle()
		var menu := get_tree().current_scene
		_check(not menu._continue_button.disabled, "«Продолжить» активна при сохранении")
		menu._on_continue_pressed()
		await _settle()
		_check(_current_is("res://scenes/map.tscn"), "«Продолжить» -> map")
		App.go_back()
		await _settle()
		menu = get_tree().current_scene
		menu._on_new_run_pressed()
		_check(menu._overwrite_dialog.visible, "существующий забег -> подтверждение перезаписи")
		menu._overwrite_dialog.hide()

	func _step_arsenal() -> void:
		App.goto_scene("arsenal")
		await _settle()
		var arsenal := get_tree().current_scene
		_check(_current_is("res://scenes/arsenal.tscn"), "Арсенал открыт")
		_check(arsenal._cards_box.get_child_count() == 5, "5 карточек героя (ability_pool)")
		_check(not arsenal._ach_label.text.is_empty(), "верхняя панель заполнена")
		_check(arsenal._counter_label.text.contains("из"), "счётчик «Открыто Y из 30»")
		# M6C-фикс: РАСКЛАДКА вкладки «Способности» — без SIZE_EXPAND_FILL
		# VBox схлопывался к минимуму (~103 px при 720p), область карточек
		# (~0 px) — вкладка выглядела пустой (ручная проверка M6C).
		var cards_scroll := arsenal._cards_box.get_parent() as Control
		_check(arsenal._abilities_view.size.y > 300,
			"вкладка «Способности» заполняет высоту (size=%s)" % str(arsenal._abilities_view.size))
		_check(cards_scroll != null and cards_scroll.size.y > 200,
			"область карточек видима (size=%s)" % str(cards_scroll.size if cards_scroll != null else Vector2.ZERO))
		# Закрытая карта -> вкладка «Подвиги» с подсветкой.
		var locked_found := false
		for card in arsenal._cards_box.get_children():
			if not card.unlocked:
				locked_found = true
				card.locked_card_clicked.emit(card)
				break
		_check(locked_found, "среди карт king есть закрытая")
		_check(arsenal._active_tab == 1, "клик по закрытой -> вкладка «Подвиги»")

	func _step_settings_help() -> void:
		App.goto_scene("settings")
		await _settle()
		_check(_current_is("res://scenes/settings.tscn"), "Настройки открыты")
		App.goto_scene("help")
		await _settle()
		_check(_current_is("res://scenes/help.tscn"), "Справка открыта")
		_check(_count_type(get_tree().current_scene, "AbilityCard") == 30, "30 карточек в справке")

	# M6C: карта -> брифинг -> «В бой» -> доска -> ход белых -> ответ AI ->
	# пауза -> F5 (черновики) -> F6 (победа -> итоги -> map) -> «В меню» -> F8.
	func _step_map_battle() -> void:
		App.goto_scene("map")
		await _settle()
		var map := get_tree().current_scene
		_check(_current_is("res://scenes/map.tscn"), "map открыт")
		_check(map._canvas != null, "холст карты построен")
		var available: Array = map._run.get_available_nodes()
		_check(not available.is_empty(), "есть доступные узлы")
		if available.is_empty():
			return
		var node_id := str(available[0])
		_check(str(map._run.nodes[node_id]["state"]) == RunState.NODE_AVAILABLE, "узел доступен до «В бой»")
		map._on_node_activated(node_id)
		await _settle()
		_check(_current_is("res://scenes/battle.tscn"), "узел -> бой (брифинг)")
		var battle := get_tree().current_scene
		_check(battle._briefing_root != null and battle._briefing_root.visible, "брифинг показан")
		_check(str(battle._run.nodes[node_id]["state"]) == RunState.NODE_AVAILABLE, "узел НЕ отмечен до «В бой»")
		battle._on_to_battle_pressed()
		await _settle()
		_check(str(battle._run.nodes[node_id]["state"]) == RunState.NODE_CURRENT, "«В бой» отмечает узел")
		_check(battle._board != null and battle._board_root != null, "доска показана")
		_check(battle._stage != null, "стадия загружена")
		# M7: звук боя — тема музыки + пул голосов <= 16 (12.5/12.6).
		_check(AudioService.current_music() == "battle" or AudioService.current_music() == "boss",
			"звук: тема боя играет (%s)" % AudioService.current_music())
		_check(AudioService.voice_count() <= 16, "звук: пул голосов <= 16")
		# Мышь через GUI-пайплайн (не прямой вызов): клик-клик e2 -> e4.
		var board_origin: Vector2 = battle._board.get_global_position()
		await _click_at(board_origin + BoardView.square_to_pos(12) + Vector2(40, 40))
		_check(battle._board_input.has_selection(), "мышь: клик по e2 выбирает фигуру")
		await _click_at(board_origin + BoardView.square_to_pos(28) + Vector2(40, 40))
		_check(int(battle._stage.ply) == 1, "мышь: клик-клик e2->e4 исполнен")
		# M6C: чёрные — AI. Ждём завершения конвейера (анимация -> AI-поиск
		# -> анимация) возврата в WAITING_INPUT по РЕАЛЬНОМУ времени.
		await _wait_battle_state(battle, BattleController.State.WAITING_INPUT)
		_check(int(battle._stage.ply) == 2, "AI: ответ чёрных исполнен (ply=2)")
		_check(battle._battle_controller.state == BattleController.State.WAITING_INPUT, "AI: конвейер вернулся в WAITING_INPUT")
		_check(battle._turn_label.text.contains("Ваш ход") or battle._turn_label.text.contains("ход"), "индикатор: «Ваш ход» после ответа AI")
		_check(battle._moves_label.text.contains("1/50"), "счётчик ходов: 1/50")
		# M7: серия звуков за ход не растит пул (<= 16 активных, 12.5/12.6).
		_check(AudioService.active_voice_count() <= 16, "звук: активных голосов <= 16 после хода")
		_check(battle._juice != null and battle._juice.particle_count() <= 64, "отдача: частиц <= 64 после хода")
		# M6C: drag белых коня g1 -> f3 (основной способ ввода; чёрные — AI).
		await _drag_between(board_origin + BoardView.square_to_pos(6) + Vector2(40, 40), board_origin + BoardView.square_to_pos(21) + Vector2(40, 40))
		await _wait_battle_state(battle, BattleController.State.WAITING_INPUT)
		_check(int(battle._stage.ply) == 4, "мышь: drag g1->f3 исполнен (после ответа AI)")
		# M6C: пауза — оверлей + ввод выключен + результат AI не теряется.
		battle._on_pause_pressed()
		await _settle()
		_check(battle._pause_menu != null and battle._pause_menu.visible, "пауза: меню показано")
		_check(battle._battle_controller.paused, "пауза: контроллер на паузе")
		battle._on_pause_resume()
		await _settle()
		_check(not battle._battle_controller.paused, "пауза: снята")
		_check(battle._pause_menu != null and not battle._pause_menu.visible, "пауза: меню скрыто")
		# Оверлей превращения: раскладка (регрессия M6B — anchors ВНЕ дерева
		# раздували rect на размер уровня: панель уезжала за окно, bg темнил
		# весь экран; теперь явный size без anchors).
		var promo_moves: Array = []
		for promotion: StringName in [&"queen", &"rook", &"bishop", &"knight"]:
			var promo_move := Move.new()
			promo_move.from = 52
			promo_move.to = 60
			promo_move.promotion = promotion
			promo_moves.append(promo_move)
		battle._board_input._open_promotion(promo_moves)
		await _settle()
		var promo_overlay: Control = battle._board_input._promotion_overlay
		var board_px := Vector2(BoardView.BOARD_PX, BoardView.BOARD_PX)
		_check(promo_overlay.size == board_px, "превращение: оверлей 640×640")
		_check(battle._board_input._promotion_bg.size == board_px, "превращение: фон 640×640 (только доска)")
		var promo_panel: Control = promo_overlay.get_child(1).get_child(0)
		var board_rect := Rect2(board_origin, board_px)
		_check(board_rect.has_point(promo_panel.global_position) and board_rect.has_point(promo_panel.global_position + promo_panel.size), "превращение: панель карточек внутри доски")
		battle._board_input._close_promotion()
		# M6C: F5 — +10 XP всем героям -> очередь черновиков (6 героев).
		battle._debug_add_xp()
		await _settle()
		_check(battle._draft_overlay != null and battle._draft_overlay.visible, "F5: оверлей черновика показан")
		_check(battle._draft_overlay != null and battle._draft_overlay._counter_label.text.contains("из 6"), "F5: счётчик «Черновик 1 из 6»")
		var guard := 0
		while battle._draft_overlay != null and guard < 20:
			guard += 1
			var ids: Array = battle._draft_overlay.get_card_ids()
			if guard == 1:
				_check(not ids.is_empty(), "F5: черновик имеет карточки (открытые способности)")
			battle._on_draft_picked(StringName(str(ids[0])) if not ids.is_empty() else StringName(""))
			await _settle()
		_check(battle._draft_overlay == null, "F5: очередь черновиков разрешена")
		_check(battle._battle_controller.state == BattleController.State.WAITING_INPUT, "F5: бой вернулся в WAITING_INPUT")
		_check(int(battle._run.draft_counter) == 6, "F5: draft_counter += 6")
		var king_data: Dictionary = battle._run.heroes.get("king", {})
		_check(not king_data.is_empty(), "F5: герои в run")
		# M6C: F6 — принудительная победа: XP -> подвиги (оверлеи) -> черновики
		# -> BattleResult -> «Продолжить» -> map (узел visited, снимок очищен).
		battle._debug_skip_battle()
		var result_guard := 0
		while battle._result_overlay == null and result_guard < 60:
			result_guard += 1
			await get_tree().create_timer(0.05).timeout
			if battle._unlock_overlay != null:
				battle._on_unlock_closed()
			elif battle._draft_overlay != null:
				var ids: Array = battle._draft_overlay.get_card_ids()
				battle._on_draft_picked(StringName(str(ids[0])) if not ids.is_empty() else StringName(""))
		_check(battle._result_overlay != null, "F6: BattleResult показан")
		_check(battle._result_overlay != null and battle._result_overlay.visible, "F6: оверлей итогов видим")
		battle._on_result_continue()
		await _settle()
		_check(_current_is("res://scenes/map.tscn"), "F6: «Продолжить» -> map")
		var saved: RunState = SaveService.load_run()
		_check(saved != null and str(saved.nodes.get(node_id, {}).get("state", "")) == RunState.NODE_VISITED, "F6: узел visited после итогов")
		_check(saved != null and saved.battle_snapshot.is_empty(), "F6: battle_snapshot очищен")
		_check(saved != null and saved.current_node_id == "", "F6: current_node_id очищен")
		# Возврат в бой через «В меню» не needed (итог уже сохранён) — F8.
		# F8: перегенерация с тем же seed — тот же набор узлов.
		map = get_tree().current_scene
		var ids_before: Array = map._run.nodes.keys()
		map._debug_regenerate_map()
		var same: bool = ids_before.size() == map._run.nodes.size()
		for id in ids_before:
			if not map._run.nodes.has(id):
				same = false
		_check(same, "F8: тот же seed -> тот же набор узлов")
		var start_state := str(map._run.nodes[str(ids_before[0])]["state"])
		_check(start_state == RunState.NODE_UNVISITED or start_state == RunState.NODE_AVAILABLE, "F8: состояния узлов сброшены")
		# M6C-фикс ручной проверки: RunResult — раскладка. ScrollContainer —
		# ПРЯМОЙ ребёнок корня (внутри CenterContainer якоря игнорируются —
		# scroll получал 319×0 и весь контент был невидим: «пустое окно»).
		var finished_run: RunState = SaveService.load_run()
		_check(finished_run != null, "RunResult: забег загружен")
		if finished_run != null:
			finished_run.mark_finished(RunState.RESULT_LOST)
			SaveService.save_run(finished_run)
			App.goto_scene("run_result")
			await _settle()
			_check(_current_is("res://scenes/run_result.tscn"), "RunResult открыт (завершённый забег)")
			var rr := get_tree().current_scene
			var rr_scroll: ScrollContainer = null
			for child: Node in rr.get_children():
				if child is ScrollContainer:
					rr_scroll = child as ScrollContainer
			_check(rr_scroll != null and rr_scroll.size.y > 300,
				"RunResult: область прокрутки видимой (size=%s)" % str(rr_scroll.size if rr_scroll != null else Vector2.ZERO))
			var rr_buttons: Array[Button] = []
			_collect_buttons(rr, rr_buttons)
			_check(rr_buttons.size() >= 2, "RunResult: кнопки видимы (найдено: %d)" % rr_buttons.size())

	# Ожидание состояния FSM по РЕАЛЬНОМУ времени (headless-кадры быстрее
	# реальных; AI-поиск ограничен таймером мс, анимации — таймерами сцены).
	func _wait_battle_state(battle: Node, wanted: int) -> void:
		for i in 100:
			if battle._battle_controller != null and int(battle._battle_controller.state) == wanted:
				return
			await get_tree().create_timer(0.05).timeout

	# Рекурсивный сбор кнопок (проверки содержимого экранов).
	func _collect_buttons(node: Node, into: Array[Button]) -> void:
		if node is Button:
			into.append(node as Button)
		for child: Node in node.get_children():
			_collect_buttons(child, into)

	func _finish() -> void:
		for failure in _failures:
			print("PROBE FAIL: ", failure)
		print("PROBE: %d failures" % _failures.size())
		var dir := DirAccess.open("user://")
		if dir != null:
			dir.remove("test_nav_run.json")
		get_tree().quit(0 if _failures.is_empty() else 1)

	func _current_is(path: String) -> bool:
		var scene := get_tree().current_scene
		return scene != null and scene.scene_file_path == path

	# Синтетический клик (press+release) через Input.parse_input_event —
	# путь _gui_input/_input контроллера, как у настоящей мыши.
	func _click_at(pos: Vector2) -> void:
		_mouse_button(pos, true)
		await get_tree().process_frame
		_mouse_button(pos, false)
		await get_tree().process_frame

	func _mouse_button(pos: Vector2, pressed: bool) -> void:
		var ev := InputEventMouseButton.new()
		ev.position = pos
		ev.global_position = pos
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		Input.parse_input_event(ev)

	# Drag: зажать, несколько шагов мыши (порог захвата + сглаживание 12.4),
	# отпустить на цели.
	func _drag_between(from: Vector2, to: Vector2) -> void:
		_mouse_button(from, true)
		await get_tree().process_frame
		for t: float in [0.25, 0.5, 0.75, 1.0]:
			var ev := InputEventMouseMotion.new()
			ev.position = from.lerp(to, t)
			ev.global_position = ev.position
			Input.parse_input_event(ev)
			await get_tree().process_frame
		_mouse_button(to, false)
		await get_tree().process_frame

	func _count_type(node: Node, type_name: String) -> int:
		var count := 0
		var script: Script = node.get_script()
		if script != null and script.get_global_name() == type_name:
			count += 1
		for child in node.get_children():
			count += _count_type(child, type_name)
		return count

	func _check(condition: bool, message: String) -> void:
		if not condition:
			_failures.append(message)
			print("PROBE FAIL: ", message)
		else:
			print("PROBE OK: ", message)