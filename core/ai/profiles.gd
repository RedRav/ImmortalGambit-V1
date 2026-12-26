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
	# M8 (баланс, balance_report): veteran — итеративное углубление до 2. В
	# позициях со способностями фиксированный уровень 2 обрывается таймером
	# с искажёнными оценками (0/20 побед vs boss при жёстком лимите 1500 мс);
	# итеративный режим даёт чистый завершённый/частичный уровень 1 (как elite —
	# 35%). Глубина «2 полухода» 7.2 соблюдена (уровни 1..2).
	# M8 добор (balance_report): глубина 2 — потолок ~17-20% даже против
	# «чистого» босса (диагностика: пустые enemy_upgrades — 1/6): уровень 2 не
	# завершается в бою, ветеран пасуется (stalemate/limit), тогда как elite
	# завершает уровень 3 в тихих/эндшпильных позициях и конвертирует ничьи
	# (35%, мат×7). Глубина 3 (итеративная, уровни 1..3) — уточнение по замерам
	# (7.2: «значения стартовые, уточняются замерами»); бюджет 40k сохранён —
	# при скорости GDScript ограничителем остаётся таймер (~1000 узлов/1500 мс).
	&"veteran": {"max_depth": 3, "iterative": true, "quiescence": 6, "node_budget": 40000, "margin_cp": 0, "noise_max": 0},
	&"elite": {"max_depth": 3, "iterative": true, "quiescence": 6, "node_budget": 80000, "margin_cp": 0, "noise_max": 0},
	# M8 (баланс; полная история — balance_report M8.3/M8.5, решения —
	# DECISIONS): финальная точка после 7 замеров (9.2: «ослабляются ... или
	# профиль»; 7.2 стр.403 «значения стартовые»):
	# - quiescence 8->2: в позициях боя обе стороны играют ~глубину 1+q — q
	#   был главным тактическим козырем босса; кривая НЕмонотонна (замеры):
	#   q8~15%, q2~30% (лучшая точка), q1~10% (жадные взятия в ловушку
	#   контрвзятия), q0~95% (тактическая слепота — перебор) — рычаг q
	#   ИСЧЕРПАН на q2;
	# - node_budget 150k->800: 7.2 «основное ограничение — бюджет узлов», но
	#   узел боя ~4.7 мс (медиана ~300 узлов/1500 мс) — 150k был МЁРТВ (таймер
	#   всегда раньше); 800 связывает босса в тихих позициях и острых моментах
	#   (p95 ~650 узлов), медианные позиции не тронуты;
	# - margin_cp 0: попытка финального раунда (бюджет 400 + margin 15) —
	#   ПРОМАХ (elite 15%, veteran 0%: бюджет связал 25-27% ходов, но
	#   move_limit×14 у ветерана — стена стала ПРОЧНЕЕ; парадокс задокументирован
	#   в balance_report M8.5 шаг 7) — откат к замеренной базе шага 3.
	# Состав способностей 9.1 НЕ тронут (проба удаления марша фазы 2: без него
	# wall босса плотнее — -22 п.п. белым; марш возвращён).
	&"boss": {"max_depth": 3, "iterative": true, "quiescence": 2, "node_budget": 800, "margin_cp": 0, "noise_max": 0},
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
