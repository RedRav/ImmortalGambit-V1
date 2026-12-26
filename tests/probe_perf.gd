# tests/probe_perf.gd — пробник производительности (SPECIFICATION.md 15.7; M8).
# ЗАПУСКАТЬ В ОКОННОМ РЕЖИМЕ (headless-FPS не отражает рендер):
#   godot --path . res://tests/probe_perf.tscn
# Замеры: загрузка сцены боя (узел->брифинг; «В бой»->доска), отклик на взятие
# (клик->выделение), FPS в бою (простой + окно хода с поиском AI), статическая
# память, частицы <=64, голоса <=16. PID печатается сразу — для внешнего
# опроса RSS (15.7: <512 МБ; PowerShell: Get-Process -Id <pid>).
# Драйвер — вложенный Node на root (паттерн probe_ui_nav): переживает смену сцен.
extends Control


func _ready() -> void:
	SaveService.set_run_path_for_tests("user://test_perf_run.json")
	var dir := DirAccess.open("user://")
	if dir != null:
		dir.remove("test_perf_run.json")
	get_tree().root.add_child.call_deferred(Driver.new())


# ============================================================================
# Драйвер сценария (живёт на root, переживает смену сцен)
# ============================================================================

class Driver extends Node:
	## Бюджеты 15.7.
	const LOAD_BUDGET_MS := 500
	const RESPONSE_BUDGET_MS := 50
	const FPS_TARGET := 60
	const MEM_BUDGET_MB := 512
	var _failures: Array[String] = []
	## Прогресс-лог ФАЙЛОМ (user://perf_progress.log): stdio при редиректе
	# буферизуется движком — живой мониторинг зависаний невозможен; файл с
	# flush на строку — да. (M8: отладка оконного прогона.)
	var _log: FileAccess = null

	func _p(message: String) -> void:
		printerr(message)
		if _log == null:
			_log = FileAccess.open("user://perf_progress.log", FileAccess.WRITE)
		if _log != null:
			_log.store_line(message)
			_log.flush()

	func _ready() -> void:
		print("PERF PID: ", OS.get_process_id())
		run()

	func run() -> void:
		# HEADLESS: viewport по умолчанию 64×64 — ставим явно (паттерн
		# probe_ui_nav). ОКОННЫЙ режим: НЕ трогаем root.size — окно уже
		# 1280×720 (project.godot); принудительный resize в оконном режиме
		# асинхронен (WM) и гонится с координатами доски.
		if DisplayServer.get_name() == "headless":
			get_tree().root.size = Vector2i(1280, 720)
		_p("PP: start, display=%s window=%s scale=%s" % [
			DisplayServer.get_name(), str(get_tree().root.size),
			str(get_tree().root.content_scale_factor)])
		await _settle()
		App.goto_scene("boot")
		await _settle()
		_p("PP: menu reached: %s" % str(get_tree().current_scene))
		# Новый забег (фиксированный seed) -> map.
		var menu := get_tree().current_scene
		menu._seed_edit.text = "777"
		menu._refresh_seed_info()
		menu._on_new_run_pressed()
		await _settle()
		_p("PP: map reached")
		var map := get_tree().current_scene
		var available: Array = map._run.get_available_nodes()
		if available.is_empty():
			_failures.append("нет доступных узлов карты")
			_finish()
			return
		# Загрузка №1: активация узла -> брифинг (сцена боя с контентом).
		var t0 := Time.get_ticks_usec()
		map._on_node_activated(str(available[0]))
		await _settle()
		var load_briefing_ms := (Time.get_ticks_usec() - t0) / 1000.0
		var battle := get_tree().current_scene
		_p("PP: battle reached")
		_check(battle._briefing_root != null and battle._briefing_root.visible, "брифинг показан")
		# Загрузка №2: «В бой» -> доска готова.
		t0 = Time.get_ticks_usec()
		battle._on_to_battle_pressed()
		await _settle()
		var load_board_ms := (Time.get_ticks_usec() - t0) / 1000.0
		_check(battle._board != null and battle._stage != null, "доска и стадия загружены")
		print("PERF LOAD: узел->брифинг %.0f мс; «В бой»->доска %.0f мс (бюджет %d мс)" % [
			load_briefing_ms, load_board_ms, LOAD_BUDGET_MS])
		_check(load_briefing_ms < LOAD_BUDGET_MS,
			"загрузка узел->брифинг < %d мс (факт %.0f)" % [LOAD_BUDGET_MS, load_briefing_ms])
		_check(load_board_ms < LOAD_BUDGET_MS,
			"загрузка «В бой»->доска < %d мс (факт %.0f)" % [LOAD_BUDGET_MS, load_board_ms])
		await _wait_battle_state(battle, BattleController.State.WAITING_INPUT)
		# Отклик на взятие/выделение (15.7: <50 мс до визуального отклика):
		# клик по e2 — от инъекции события до выделения (опрос каждый кадр).
		var board_origin: Vector2 = battle._board.get_global_position()
		_p("PP: board_origin=%s window=%s" % [str(board_origin), str(get_tree().root.size)])
		var e2 := board_origin + BoardView.square_to_pos(12) + Vector2(40, 40)
		t0 = Time.get_ticks_usec()
		_mouse_button(e2, true)
		_mouse_button(e2, false)
		var response_guard := 0
		while not battle._board_input.has_selection() and response_guard < 100:
			response_guard += 1
			await get_tree().process_frame
		var response_ms := (Time.get_ticks_usec() - t0) / 1000.0
		_p("PP: selection after guard=%d ms=%.1f" % [response_guard, response_ms])
		print("PERF RESPONSE: клик->выделение %.0f мс (бюджет %d мс)" % [response_ms, RESPONSE_BUDGET_MS])
		_check(response_ms < RESPONSE_BUDGET_MS,
			"отклик клика < %d мс (факт %.0f)" % [RESPONSE_BUDGET_MS, response_ms])
		# Ход e2->e4 (завершает выделение; чёрные отвечают AI). Ждём РОСТА ply
		# (состояние WAITING_INPUT ещё несколько кадров после клика — гонка FSM).
		_click_at(board_origin + BoardView.square_to_pos(28) + Vector2(40, 40))
		for i in 200:
			if int(battle._stage.ply) >= 2:
				break
			await get_tree().create_timer(0.05).timeout
		_p("PP: e2e4 done, ply=%d" % int(battle._stage.ply))
		_check(int(battle._stage.ply) == 2, "ход e2->e4 исполнен (ply=2)")
		# FPS: простой бой (WAITING_INPUT, без поиска) — 4 c.
		var idle_fps := await _sample_fps(4.0)
		_p("PP: idle fps sampled")
		print("PERF FPS: простой %.1f (цель >= %d)" % [idle_fps, FPS_TARGET])
		_check(idle_fps >= FPS_TARGET, "FPS в бою (простой) >= %d (факт %.1f)" % [FPS_TARGET, idle_fps])
		# FPS: окно хода — анимации + поиск AI (WorkerThreadPool, main thread
		# не блокируется) — 2 c сразу после хода белых.
		_click_at(board_origin + BoardView.square_to_pos(6) + Vector2(40, 40))
		await get_tree().process_frame
		_click_at(board_origin + BoardView.square_to_pos(21) + Vector2(40, 40))
		var move_fps := await _sample_fps(2.0)
		print("PERF FPS: окно хода (анимации+AI) %.1f (цель >= %d)" % [move_fps, FPS_TARGET])
		_check(move_fps >= FPS_TARGET, "FPS в бою (окно хода) >= %d (факт %.1f)" % [FPS_TARGET, move_fps])
		await _wait_battle_state(battle, BattleController.State.WAITING_INPUT)
		# Память и пулы (12.5/12.6): статическая память Godot в бою; частицы,
		# голоса. RSS процесса — внешний опрос по PID (печатается в начале).
		var mem_mb := OS.get_static_memory_usage() / 1048576.0
		print("PERF MEM: статическая память %.0f МБ (бюджет %d МБ); RSS — внешний опрос PID" % [
			mem_mb, MEM_BUDGET_MB])
		_check(mem_mb < MEM_BUDGET_MB,
			"статическая память < %d МБ (факт %.0f)" % [MEM_BUDGET_MB, mem_mb])
		var particles: int = battle._juice.particle_count() if battle._juice != null else -1
		_check(particles >= 0 and particles <= 64, "частиц <= 64 (факт %d)" % particles)
		_check(AudioService.active_voice_count() <= 16,
			"активных голосов <= 16 (факт %d)" % AudioService.active_voice_count())
		# ТЁПЛАЯ загрузка (второй бой в том же процессе): холодная первая
		# включает разовую инициализацию (шрифты/шейдеры/GL-кэш) — 15.7-бюджет
		# относится к пользовательскому входу в бой; фиксируем оба числа.
		battle._debug_skip_battle()
		var result_guard := 0
		while battle._result_overlay == null and result_guard < 100:
			result_guard += 1
			await get_tree().create_timer(0.05).timeout
			if battle._unlock_overlay != null:
				battle._on_unlock_closed()
			elif battle._draft_overlay != null:
				var ids: Array = battle._draft_overlay.get_card_ids()
				battle._on_draft_picked(StringName(str(ids[0])) if not ids.is_empty() else StringName(""))
		if battle._result_overlay != null:
			battle._on_result_continue()
			await _settle()
			var map2 := get_tree().current_scene
			var available2: Array = map2._run.get_available_nodes()
			if not available2.is_empty():
				t0 = Time.get_ticks_usec()
				map2._on_node_activated(str(available2[0]))
				await _settle()
				var warm_ms := (Time.get_ticks_usec() - t0) / 1000.0
				print("PERF LOAD WARM: второй бой %.0f мс (холодный первый — выше)" % warm_ms)
				_check(warm_ms < LOAD_BUDGET_MS,
					"тёплая загрузка < %d мс (факт %.0f)" % [LOAD_BUDGET_MS, warm_ms])
		_finish()

	# Замер FPS: кадры за интервал реального времени (Engine.get_frames_drawn).
	func _sample_fps(seconds: float) -> float:
		var frames_before := Engine.get_frames_drawn()
		var t0 := Time.get_ticks_usec()
		while Time.get_ticks_usec() - t0 < int(seconds * 1000000.0):
			await get_tree().process_frame
		var elapsed := (Time.get_ticks_usec() - t0) / 1000000.0
		return float(Engine.get_frames_drawn() - frames_before) / elapsed

	# Ожидание состояния FSM по реальному времени (паттерн probe_ui_nav).
	func _wait_battle_state(battle: Node, wanted: int) -> void:
		for i in 100:
			if battle._battle_controller != null and int(battle._battle_controller.state) == wanted:
				return
			await get_tree().create_timer(0.05).timeout

	func _settle() -> void:
		for i in 2:
			await get_tree().process_frame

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

	func _finish() -> void:
		for failure in _failures:
			print("PERF FAIL: ", failure)
		print("PERF: %d failures" % _failures.size())
		var dir := DirAccess.open("user://")
		if dir != null:
			dir.remove("test_perf_run.json")
		get_tree().quit(0 if _failures.is_empty() else 1)

	func _check(condition: bool, message: String) -> void:
		if not condition:
			_failures.append(message)
			print("PERF FAIL: ", message)
		else:
			print("PERF OK: ", message)