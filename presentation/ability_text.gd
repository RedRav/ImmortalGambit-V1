# presentation/ability_text.gd
# AbilityText — форматирование описаний с параметрами (SPECIFICATION.md,
# 14.2; задача M6A). Ручная замена {key}: неизвестный параметр ->
# push_warning и плейсхолдер остаётся видимым (баланс-числа живут в
# data/*.json "params" — одно место правки). Статический: TranslationServer
# вместо tr() (tr — метод объекта, в static-контексте недоступен).
class_name AbilityText
extends RefCounted


static func format_description(desc_key: String, params: Dictionary) -> String:
	# String(): translate() в Godot 4.8 возвращает StringName — subscript
	# по StringName недоступен, приводим явно.
	var text := String(TranslationServer.translate(desc_key))
	var result := ""
	var index := 0
	while index < text.length():
		var char := text[index]
		if char == "{":
			var close := text.find("}", index)
			if close > index:
				var param_name := text.substr(index + 1, close - index - 1)
				if params.has(param_name):
					result += str(params[param_name])
					index = close + 1
					continue
				push_warning("AbilityText: параметр '{%s}' не найден для ключа '%s'" % [param_name, desc_key])
		result += char
		index += 1
	return result