# tests/run_tests.gd
# Headless-раннер тестов без внешних плагинов (SPECIFICATION.md, 15.1).
# Запуск: godot --headless --path . --script res://tests/run_tests.gd
# Фильтр: godot --headless --path . --script res://tests/run_tests.gd -- --filter=<подстрока>
# (фильтр по имени файла или метода теста; аргументы передаются после `--`).
# Exit code: 0 — все тесты зелёные, 1 — есть провалы.
extends SceneTree

const TESTS_DIR := "res://tests"
const TEST_FILE_PREFIX := "test_"
const TEST_METHOD_PREFIX := "test_"
const FILTER_ARG_PREFIX := "--filter="

var _filter := ""
var _full_run := false
var _passed := 0
var _failed := 0


func _initialize() -> void:
	_parse_user_args()
	print("Immortal Gambit test runner (Godot %s)" % Engine.get_version_info().get("string", "?"))
	if _filter.is_empty():
		print("Filter: (none)")
	else:
		print("Filter: %s" % _filter)
	print("Full run (deep perft): %s" % ("yes" if _full_run else "no"))
	print("--------------------------------------------------")
	var files := _collect_test_files()
	if files.is_empty():
		print("ERROR: no test files (%stest_*.gd) found in %s" % [TEST_FILE_PREFIX, TESTS_DIR])
		_finish()
		return
	for file_path in files:
		_run_test_file(file_path)
	print("--------------------------------------------------")
	_finish()


## Завершение: сводка и exit code (0 — успех, 1 — любой провал).
func _finish() -> void:
	if _filter.is_empty():
		print("%d passed, %d failed" % [_passed, _failed])
	else:
		if _passed + _failed == 0:
			print("WARNING: no tests matched filter '%s'" % _filter)
		print("%d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _parse_user_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(FILTER_ARG_PREFIX):
			_filter = arg.substr(FILTER_ARG_PREFIX.length())
		elif arg == "--full":
			_full_run = true
		else:
			push_warning("Unknown test argument ignored: %s" % arg)


## Автопоиск res://tests/test_*.gd; порядок файлов детерминирован (сортировка).
func _collect_test_files() -> PackedStringArray:
	var result := PackedStringArray()
	var dir := DirAccess.open(TESTS_DIR)
	if dir == null:
		push_error("Cannot open directory: %s" % TESTS_DIR)
		return result
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not dir.current_is_dir() and entry.begins_with(TEST_FILE_PREFIX) and entry.ends_with(".gd"):
			result.append(TESTS_DIR + "/" + entry)
		entry = dir.get_next()
	dir.list_dir_end()
	result.sort()
	return result


func _run_test_file(file_path: String) -> void:
	var script := load(file_path)
	if script == null or not script is GDScript:
		print("[FAIL] %s (script failed to load)" % file_path)
		_failed += 1
		return
	var instance: Object = script.new()
	if instance == null:
		print("[FAIL] %s (cannot instantiate)" % file_path)
		_failed += 1
		return
	# Тесты, объявившие поле full_run, получают флаг полного прогона.
	if instance.get("full_run") != null:
		instance.full_run = _full_run
	var file_name: String = file_path.get_file()
	var methods := _collect_test_methods(instance)
	if methods.is_empty():
		print("[SKIP] %s (no %s* methods)" % [file_path, TEST_METHOD_PREFIX])
		return
	for method in methods:
		if not _test_matches_filter(file_name, method):
			continue
		_run_single_test(instance, file_path, method)
	# Опциональный хук завершения файла: тест освобождает созданные ресурсы
	# (Node-экземпляры и т.п.) — иначе утечки ObjectDB при выходе.
	if instance.has_method("_teardown"):
		instance.call("_teardown")


## Имена методов теста из get_method_list(), отфильтрованные по префиксу;
## порядок детерминирован (сортировка).
func _collect_test_methods(instance: Object) -> PackedStringArray:
	var result := PackedStringArray()
	for method in instance.get_method_list():
		var method_name: String = method.get("name", "")
		if method_name.begins_with(TEST_METHOD_PREFIX):
			result.append(method_name)
	result.sort()
	return result


## Фильтр (если задан): файл или метод должны содержать подстроку _filter.
func _test_matches_filter(file_name: String, method: String) -> bool:
	if _filter.is_empty():
		return true
	return file_name.contains(_filter) or method.contains(_filter)


func _run_single_test(instance: Object, file_path: String, method: String) -> void:
	instance.clear_failures()
	instance.call(method)
	var failures: Array = instance.get_failures()
	if failures.is_empty():
		print("[PASS] %s::%s" % [file_path, method])
		_passed += 1
	else:
		print("[FAIL] %s::%s" % [file_path, method])
		for failure in failures:
			print("       %s" % failure)
		_failed += 1
