# core/rules/xp_system.gd
# Прогрессия героев (SPECIFICATION.md, 5.1–5.3, 13.5 п.5, 14.1): уровни по
# порогам XP, начисление XP (взятие/победа), очередь черновиков pending_drafts.
# ЧИСТЫЙ ЛИСТ: зависит только от GameState/PieceState/GameEvents/constants; НЕ
# зависит от Rules (иначе цикл) и от AbilitySystem (надбавки за взятие считает
# AbilitySystem.on_capture_xp, их суммой управляет Rules.apply_move).
#
# XP не обнуляется при повышении; сверх MAX_XP (30) не накапливается («МАКС»).
# Уровень = максимальный порог <= XP (1–4). При пересечении порогов в
# pending_drafts добавляются записи {hero, level} (по одной на новый уровень,
# по возрастанию) + события XpGained/DraftOpened.
class_name XpSystem
extends RefCounted

const C := preload("res://core/rules/constants.gd")

## Порядок очереди черновиков при одновременном повышении (5.2).
const HERO_ORDER: Array[StringName] = [&"king", &"queen", &"rook", &"bishop", &"knight", &"pawn"]
## Пороги уровней (5.1; совпадает с data/heroes.json и ContentDB.XP_THRESHOLDS).
const XP_THRESHOLDS: Array[int] = [0, 6, 16, 30]
## Максимум XP (сверх — не накапливается; 5.1).
const MAX_XP := 30
## Базовое clear_xp за победу в стадии (5.2/14.1; переопределяется данными фазы).
const DEFAULT_CLEAR_XP := 3


## Уровень = максимальный порог <= XP (1..4; 5.1).
static func level_for_xp(xp: int) -> int:
	var level := 1
	for index in XP_THRESHOLDS.size():
		if xp >= XP_THRESHOLDS[index]:
			level = index + 1
	return clampi(level, 1, XP_THRESHOLDS.size())


## Начислить hero_id amount XP: увеличить (ограничив MAX_XP), вычислить уровень,
## добавить в pending_drafts записи {hero, level} за КАЖДЫЙ новый уровень (по
## возрастанию) + события XpGained (один раз, если XP реально прирос) и
## DraftOpened (по одному на уровень). state.heroes[hero] создаётся при
## необходимости. Возвращает {hero, gained, old_xp, new_xp, old_level,
## new_level, drafted}. amount <= 0 — no-op (запись героя не создаётся).
static func add_xp(state: GameState, hero_id: StringName, amount: int, events: Array) -> Dictionary:
	var hero := StringName(str(hero_id))
	var result := {
		"hero": hero, "gained": 0,
		"old_xp": 0, "new_xp": 0, "old_level": 1, "new_level": 1, "drafted": 0,
	}
	if amount <= 0:
		if state.heroes.has(hero):
			var existing: Dictionary = state.heroes[hero]
			result["old_xp"] = int(existing.get("xp", 0))
			result["new_xp"] = int(existing.get("xp", 0))
			result["old_level"] = int(existing.get("level", 1))
			result["new_level"] = int(existing.get("level", 1))
		return result
	if not state.heroes.has(hero):
		state.heroes[hero] = {"xp": 0, "level": 1, "abilities": []}
	var hero_data: Dictionary = state.heroes[hero]
	var old_xp := int(hero_data.get("xp", 0))
	var old_level := int(hero_data.get("level", 1))
	var new_xp := clampi(old_xp + amount, 0, MAX_XP)
	var gained := new_xp - old_xp
	var new_level := level_for_xp(new_xp)
	hero_data["xp"] = new_xp
	hero_data["level"] = new_level
	result["gained"] = gained
	result["old_xp"] = old_xp
	result["new_xp"] = new_xp
	result["old_level"] = old_level
	result["new_level"] = new_level
	if gained > 0:
		events.append({
			"type": GameEvents.XP_GAINED,
			"hero": str(hero), "amount": gained, "xp": new_xp, "level": new_level,
		})
	# Черновики за каждый новый уровень (по возрастанию; 5.3).
	var drafted := 0
	for level in range(old_level + 1, new_level + 1):
		state.pending_drafts.append({"hero": str(hero), "level": level})
		events.append({"type": GameEvents.DRAFT_OPENED, "hero": str(hero), "level": level})
		drafted += 1
	result["drafted"] = drafted
	return result


## XP за победу в стадии (5.2, 14.1): clear_xp всем героям + 1 бонус за
## выживание каждому герою, чья фигура на доске в момент мата + xp_bonus встречи
## (только если is_final_stage). ctx: clear_xp (по умолчанию DEFAULT_CLEAR_XP),
## xp_bonus (по умолчанию 0), is_final_stage (по умолчанию true). state —
## состояние ПОСЛЕ стадии (доска определяет выживших). Начисление — в порядке
## HERO_ORDER (черновики обрабатываются детерминированно).
static func award_victory(state: GameState, ctx: Dictionary, events: Array) -> void:
	var clear_xp := int(ctx.get("clear_xp", DEFAULT_CLEAR_XP))
	var xp_bonus := int(ctx.get("xp_bonus", 0))
	var is_final_stage := bool(ctx.get("is_final_stage", true))
	var survivors := surviving_heroes(state)
	for hero: StringName in HERO_ORDER:
		var amount := clear_xp
		if survivors.has(hero):
			amount += 1
		if is_final_stage:
			amount += xp_bonus
		add_xp(state, hero, amount, events)


## Герои, у которых есть хотя бы одна живая белая фигура на доске (5.2: бонус
## за выживание). Король всегда выживший (белый король на доске при победе).
static func surviving_heroes(state: GameState) -> Array[StringName]:
	var result: Array[StringName] = []
	for uid in state.pieces:
		var piece: PieceState = state.pieces[uid]
		if piece.alive and piece.color == C.WHITE and not result.has(piece.type):
			result.append(piece.type)
	return result