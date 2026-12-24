# core/ai/ai_service.gd
# Сервис хода AI (SPECIFICATION.md, 8.4): клонирует состояние, запускает поиск
# в WorkerThreadPool, результат опрашивается в _process (без await внутри
# потока и без get_tree() из потока). Создаётся сценой боя — НЕ autoload.
# core/ai не импортирует сцены/autoload-ы; поиск не мутирует боевое состояние
# (15.5: хеш GameState до/после поиска совпадает) и не обращается к сцене.
class_name AIService
extends Node

const C := preload("res://core/rules/constants.gd")

## Сигнал: поиск завершён (result — {move, eval, depth, nodes, elapsed_ms, ...}).
signal move_ready(result: Dictionary)

## busy: идёт поиск; _task_id — идентификатор задачи WorkerThreadPool.
var _busy := false
var _task_id := -1
var _result: Dictionary = {}
## Флаг отмены (общий с поиском: проверяется каждые CHECK_INTERVAL узлов).
## Dictionary — мутабельная ссылка, передаётся в поток как есть.
var _cancel := {"value": false}
var _debug := OS.is_debug_build()


## Запрос хода AI. state_snapshot — БОЕВОЕ состояние (клонируется внутри —
## поиск его не мутирует); profile_name — recruit/regular/veteran/elite/boss;
## rng_seed — сид детерминизма; overrides — {time_limit_ms (фаза:
## ai_time_limit_ms), max_depth/node_budget/quiescence (переопределение
## параметров профиля), encounter_id (в сид RNG)}. Повторный запрос во время
## поиска — предупреждение и no-op (вызывающий дожидается poll()/сигнала).
func request_move(state_snapshot: GameState, profile_name: StringName, rng_seed: int, overrides: Dictionary = {}) -> void:
	if _busy:
		push_warning("AIService.request_move: поиск уже выполняется — запрос пропущен")
		return
	var params := AIProfiles.params_for(profile_name)
	var limits := {"time_limit_ms": AIProfiles.DEFAULT_TIME_LIMIT_MS}
	limits.merge(overrides, true)
	# Переопределение параметров профиля (глубина/бюджет/quiescence — M4 prompt).
	for key in ["max_depth", "node_budget", "quiescence"]:
		if overrides.has(key):
			params[key] = overrides[key]
	var work := state_snapshot.clone()
	# Прогрев статических кэшей правил в ГЛАВНОМ потоке: рабочий поток не должен
	# гониться за первой сборкой реестра способностей/шаблонов (иначе гонка).
	MoveGenerator.generate_pseudo_moves(work)
	AbilitySystem.get_ability_meta(&"queen_phoenix")
	AttackMap.is_square_attacked(work, work.get_king_square(C.WHITE), C.BLACK)
	_cancel = {"value": false}
	_result = {}
	_busy = true
	# add_task(action, high_priority, description) — 4.8: третьего bool-параметра
	# НЕТ (description: String). Очистка ресурсов — wait_for_task_completion в poll().
	_task_id = WorkerThreadPool.add_task(_search_task.bind(work, params, rng_seed, limits), true)
	if _debug:
		print("AIService: запрос хода (профиль=%s, seed=%d)" % [str(profile_name), rng_seed])


## Задача рабочего потока: поиск на КЛОНЕ состояния (без сцены/get_tree/await).
func _search_task(work: GameState, params: Dictionary, rng_seed: int, limits: Dictionary) -> void:
	limits["cancel_flag"] = _cancel
	_result = Search.find_best_move(work, params, rng_seed, limits)


## Опрос завершения (вызывается из _process в дереве; тесты — вручную).
## true — результат готов (в _result, emitted в move_ready).
func poll() -> bool:
	if not _busy:
		return false
	if not WorkerThreadPool.is_task_completed(_task_id):
		return false
	# Задача завершена: wait_for_task_completion освобождает ресурсы задачи
	# (Callable и привязанные аргументы); уже завершённая — возвращает мгновенно.
	WorkerThreadPool.wait_for_task_completion(_task_id)
	_busy = false
	if _debug:
		print("AIService: ход готов — %s" % _result_summary())
	move_ready.emit(_result)
	return true


## Результат последнего завершённого поиска (пустой, если поиска не было).
func get_result() -> Dictionary:
	return _result


## Идёт ли поиск.
func is_busy() -> bool:
	return _busy


## Отмена поиска (выход из боя/закрытие — 8.4): флаг проверяется поиском
## каждые CHECK_INTERVAL узлов; возвращается лучший ход последнего полного уровня.
func cancel() -> void:
	_cancel["value"] = true


func _process(_delta: float) -> void:
	poll()


func _result_summary() -> String:
	var move: Move = _result.get("move", null)
	var move_text := "null"
	if move != null:
		move_text = "%d->%d ability=%s promo=%s" % [move.from, move.to, str(move.ability_id), str(move.promotion)]
	return "move=%s eval=%s depth=%s nodes=%s elapsed_ms=%s" % [
		move_text, str(_result.get("eval", 0)), str(_result.get("depth", 0)),
		str(_result.get("nodes", 0)), str(_result.get("elapsed_ms", 0)),
	]
