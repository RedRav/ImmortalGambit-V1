# core/rules/xp_award.gd
# Надбавка XP герою за взятие (SPECIFICATION.md, 5.2, 13.6:
# AbilitySystem.on_capture_xp -> Array[XpAward]).
# hero — id героя = тип фигуры (king/queen/rook/bishop/knight/pawn);
# amount — сумма надбавок этого героя ЗА ДАННОЕ ВЗЯТИЕ (все сработавшие
# способности одного героя суммируются вызывающей стороной).
# В M2 apply_move XP не начисляет (XpSystem — M3B); хук и суммы тестируются.
class_name XpAward
extends RefCounted

var hero: StringName = &""
var amount: int = 0


func _init(hero_id: StringName = &"", value: int = 0) -> void:
	hero = hero_id
	amount = value


func _to_string() -> String:
	return "%s:+%d" % [hero, amount]