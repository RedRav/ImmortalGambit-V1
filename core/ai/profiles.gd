# core/ai/profiles.gd
# Профили AI (SPECIFICATION.md, 7.2): параметры поиска по профилю.
# Значения — стартовые; подстраиваются по замерам (docs/balance_report.md).
# core/ai не импортирует autoload-ы и сцены; без глобального RNG.
class_name AIProfiles
extends RefCounted

## Поля параметров:
##   max_depth: int   — глубина основного поиска (полуходы);
##   iterative: bool  — итеративное углубление (elite/boss);
##   quiescence: int  — лимит глубины quiescence по взятиям (0 — нет);
##   node_budget: int — бюджет посещённых узлов (основной ограничитель, 7.2);
##   margin_cp: int   — случайный выбор из ходов в пределах margin от лучшего;
##   noise_max: int   — шум темпа 0..noise_max на корне (8.2; 0 — нет шума).
const PROFILES: Dictionary = {
	&"recruit": {"max_depth": 1, "iterative": false, "quiescence": 0, "node_budget": 3000, "margin_cp": 80, "noise_max": 10},
	&"regular": {"max_depth": 2, "iterative": false, "quiescence": 4, "node_budget": 25000, "margin_cp": 15, "noise_max": 10},
	&"veteran": {"max_depth": 2, "iterative": false, "quiescence": 6, "node_budget": 40000, "margin_cp": 0, "noise_max": 0},
	&"elite": {"max_depth": 3, "iterative": true, "quiescence": 6, "node_budget": 80000, "margin_cp": 0, "noise_max": 0},
	&"boss": {"max_depth": 3, "iterative": true, "quiescence": 8, "node_budget": 150000, "margin_cp": 0, "noise_max": 0},
}

## Аварийный таймер по умолчанию (мс; 15.7: жёсткий предел 1500). Фаза встречи
## может переопределить (ai_time_limit_ms, M3B) — через limits/time_limit_ms.
const DEFAULT_TIME_LIMIT_MS := 1500

## Параметры профиля (копия). Неизвестный профиль — ошибка в лог + fallback regular.
static func params_for(profile_name: StringName) -> Dictionary:
	var params: Dictionary = PROFILES.get(profile_name, {})
	if params.is_empty():
		push_error("AIProfiles.params_for: неизвестный профиль '%s' — fallback regular" % str(profile_name))
		return (PROFILES[&"regular"] as Dictionary).duplicate(true)
	return params.duplicate(true)
