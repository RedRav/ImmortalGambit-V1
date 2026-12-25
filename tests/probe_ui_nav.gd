# tests/probe_ui_nav.gd — пробник ручного сценария навигации (обычный режим,
# headless): boot -> menu -> новый забег (seed) -> map -> назад -> «Продолжить»
# активна -> подтверждение перезаписи -> Арсенал -> Настройки -> Справка
# (30 карточек) -> M6B: map -> брифинг -> «В бой» -> доска -> ход -> «В меню»
# -> F8 (перегенерация с тем же seed). Песочница: user://test_nav_run.json.
#
# Драйвер — вложенный класс Node, добавленный на root (не в сцену): сцена
# меняется, драйвер переживает переходы и может ждать кадры (coroutine на
# живом объекте). Сцены переключаются ОТЛОЖЕННО (App._switch_scene) — каждый
# шаг ждёт settling-кадры.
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

	# M6B: карта -> брифинг -> «В бой» -> доска -> ход -> «В меню» -> F8.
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
		# Мышь через GUI-пайплайн (не прямой вызов): клик-клик e2 -> e4.
		var board_origin: Vector2 = battle._board.get_global_position()
		await _click_at(board_origin + BoardView.square_to_pos(12) + Vector2(40, 40))
		_check(battle._board_input.has_selection(), "мышь: клик по e2 выбирает фигуру")
		await _click_at(board_origin + BoardView.square_to_pos(28) + Vector2(40, 40))
		_check(int(battle._stage.ply) == 1, "мышь: клик-клик e2->e4 исполнен")
		# Мышь: drag e7 -> e5 (зажать, потянуть, отпустить; M6B: ходят обе
		# стороны — интерактивный цвет следует за side_to_move).
		await _drag_between(board_origin + BoardView.square_to_pos(52) + Vector2(40, 40), board_origin + BoardView.square_to_pos(36) + Vector2(40, 40))
		_check(int(battle._stage.ply) == 2, "мышь: drag e7->e5 исполнен")
		_check(battle._moves_label.text.contains("1/50"), "счётчик ходов: 1/50")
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
		battle._on_to_menu_pressed()
		await _settle()
		_check(_current_is("res://scenes/map.tscn"), "«В меню» -> map")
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