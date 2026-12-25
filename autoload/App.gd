# autoload/App.gd
# App — каркас приложения (SPECIFICATION.md, 13.2; задача M6A): тема на root,
# навигация goto_scene/go_back с передачей параметров, новый забег/продолжение.
# App._ready выполняется ПЕРВЫМ (порядок автозагрузок 13.2): в _ready не
# обращаться к другим автозагрузкам. Логическое состояние забега здесь не
# хранится (16.4): только навигация (бейдж «Новое» — в ProfileService).
extends Node

## Короткие имена сцен (goto_scene принимает и полный путь).
const SCENE_PATHS := {
	"boot": "res://scenes/boot.tscn",
	"main_menu": "res://scenes/main_menu.tscn",
	"map": "res://scenes/map.tscn",
	"battle": "res://scenes/battle.tscn",
	"run_result": "res://scenes/run_result.tscn",
	"arsenal": "res://scenes/arsenal.tscn",
	"settings": "res://scenes/settings.tscn",
	"help": "res://scenes/help.tscn",
}

## Сцена переключена (аргумент — имя из SCENE_PATHS или путь).
signal scene_changed(scene: String)

## Путь предыдущей сцены (go_back — возврат «туда, откуда пришли», 11.8).
var last_scene_path := ""
## Параметры следующей сцены (одноразово: take_params() в _ready сцены).
var pending_params: Dictionary = {}


func _ready() -> void:
	get_tree().root.theme = UiTheme.build_theme()


## Переход по короткому имени (SCENE_PATHS) или полному пути. Параметры —
## одноразовые: сцена читает take_params() в своём _ready.
## Смена сцены ОТЛОЖЕНА (call_deferred): goto_scene может вызываться из _ready
## текущей сцены (boot -> menu), когда root «занят» добавлением — немедленный
## remove_child(current) в этот момент падает с ошибкой busy (проверено).
func goto_scene(scene: String, params: Dictionary = {}) -> void:
	var path := _resolve_scene_path(scene)
	if path.is_empty():
		push_error("App: неизвестная сцена '%s'" % scene)
		return
	var current := get_tree().current_scene
	if current != null and current.scene_file_path != path:
		last_scene_path = current.scene_file_path
	pending_params = params.duplicate(true)
	_switch_scene.call_deferred(path, scene)


## Возврат на предыдущую сцену (Арсенал/Настройки/Справка, 11.8).
func go_back() -> void:
	if last_scene_path.is_empty():
		push_warning("App: go_back — предыдущая сцена неизвестна")
		return
	var path := last_scene_path
	last_scene_path = ""
	_switch_scene.call_deferred(path, path)


## Фактическая смена сцены (вызывается отложенно из goto_scene/go_back).
func _switch_scene(path: String, scene_label: String) -> void:
	var error := get_tree().change_scene_to_file(path)
	if error != OK:
		push_error("App: не удалось загрузить сцену %s (код %d)" % [path, error])
		return
	scene_changed.emit(scene_label)


## Назад или в меню (кнопки «Назад»/«В меню» заглушек и экранов).
func back_or_menu() -> void:
	if last_scene_path.is_empty():
		goto_scene("main_menu")
	else:
		go_back()


## Одноразовое чтение параметров текущей сцены.
func take_params() -> Dictionary:
	var result := pending_params
	pending_params = {}
	return result


## Seed (11.1): пусто — случайный; целое число — как введено; строка — hash.
func parse_seed(text: String) -> int:
	var trimmed := text.strip_edges()
	if trimmed.is_empty():
		return randi()
	if trimmed.is_valid_int():
		return trimmed.to_int()
	return trimmed.hash()


## Новый забег (11.1): RunState.new_run (карта и встречи внутри) → сохранение
## → runs_started++ → карта. Возвращает использованный seed (для меню).
func start_new_run(seed_text: String = "") -> int:
	var seed_value := parse_seed(seed_text)
	var run := RunState.new_run(seed_value)
	SaveService.save_run(run)
	ProfileService.update_stats({"runs_started": 1})
	goto_scene("map", {"seed": seed_value})
	return seed_value


## Продолжить (11.1, 13.7/M6C): активна только при валидном Незавершённом
## сохранении. Если есть battle_snapshot (бой начат, не завершён) — СРАЗУ в
## бой (восстановление стадии из снимка, без брифинга); иначе — на карту.
func continue_run() -> bool:
	var run := SaveService.load_run()
	if run == null:
		push_warning("App: continue — нет валидного сохранения")
		return false
	if not run.finished and not run.battle_snapshot.is_empty() and run.current_node_id != "":
		goto_scene("battle", {"resume": true})
	else:
		goto_scene("map", {"continue": true})
	return true


## Есть ли незавершённый забег («Продолжить» и подтверждение перезаписи).
func has_unfinished_run() -> bool:
	var run := SaveService.load_run()
	return run != null and not run.is_finished()


func _resolve_scene_path(scene: String) -> String:
	if scene.begins_with("res://") or scene.begins_with("user://"):
		return scene
	return str(SCENE_PATHS.get(scene, ""))


## Горячие клавиши отладки (14.4): F9 — открыть все подвиги/способности в
## профиле. Только debug-сборка (OS.is_debug_build()); работает на любом экране.
func _unhandled_input(event: InputEvent) -> void:
	if not OS.is_debug_build():
		return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if (event as InputEventKey).keycode == KEY_F9:
		var result := ProfileService.debug_unlock_all()
		var new_achievements: Array = result["new_achievements"]
		var new_abilities: Array = result["new_abilities"]
		print("Debug F9: открыто подвигов: %d, новых способностей: %d" % [new_achievements.size(), new_abilities.size()])