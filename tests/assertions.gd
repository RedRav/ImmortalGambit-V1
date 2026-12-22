# tests/assertions.gd
# Базовый класс тестов без внешних плагинов (SPECIFICATION.md, 15.1).
# Проверки накапливают сообщения об ошибках; раннер читает их через get_failures().
# Файл намеренно НЕ называется test_*.gd, чтобы раннер не принимал его за тест.
extends RefCounted

var _failures: Array[String] = []


## Сброс накопленных ошибок (раннер вызывает перед каждым тестом).
func clear_failures() -> void:
	_failures.clear()


## Сообщения об ошибках текущего теста.
func get_failures() -> Array[String]:
	return _failures


## Явный провал сценария (использовать, когда код должен быть недостижим).
func fail(message: String) -> void:
	_failures.append(message)


func assert_true(condition: bool, message := "") -> void:
	if not condition:
		_failures.append(_format("assert_true: condition is false", message))


func assert_false(condition: bool, message := "") -> void:
	if condition:
		_failures.append(_format("assert_false: condition is true", message))


func assert_eq(actual: Variant, expected: Variant, message := "") -> void:
	if actual != expected:
		_failures.append(_format("assert_eq: expected %s, got %s" % [str(expected), str(actual)], message))


func assert_ne(actual: Variant, expected: Variant, message := "") -> void:
	if actual == expected:
		_failures.append(_format("assert_ne: value must differ from %s" % str(expected), message))


func assert_has(collection: Array, item: Variant, message := "") -> void:
	if not collection.has(item):
		_failures.append(_format("assert_has: collection does not contain %s" % str(item), message))


func assert_null(value: Variant, message := "") -> void:
	if value != null:
		_failures.append(_format("assert_null: expected null, got %s" % str(value), message))


func assert_not_null(value: Variant, message := "") -> void:
	if value == null:
		_failures.append(_format("assert_not_null: value is null", message))


func _format(base: String, message: String) -> String:
	if message.is_empty():
		return base
	return "%s — %s" % [base, message]
