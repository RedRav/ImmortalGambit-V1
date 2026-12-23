# core/rules/move_contribution.gd
# Вклад способности в генерацию ходов (SPECIFICATION.md, 13.6:
# AbilitySystem.get_move_contributions -> Array[MoveContribution]).
# Строится AbilitySystem-ом (кэш шаблонов там же); раскрывается в ходы
# MoveGenerator._apply_contribution. data-only, без логики.
class_name MoveContribution
extends RefCounted

enum Kind {
	LEAPER,   ## прыжок: pattern.offsets, без проверки пути (king_knight_escort и т.п.).
	SLIDER,   ## луч: направления/дальность/ignore_blockers (rook_ram, rook_ghost_step).
	SWAP,     ## обмен местами со своей фигурой (king_swap и т.п.).
	PAWN_STEP, ## пешечная геометрия: марш/штык/перестроение (direction-зависимые).
}

## Идентификатор способности-источника (Move.ability_id).
var ability_id: StringName = &""
## Kind.
var kind: int = Kind.LEAPER
## LEAPER/SLIDER: шаблон (offsets/max_range/ignore_blockers/can_move/can_capture).
var pattern: Pattern = null
## SWAP: "any" (любая своя, кроме короля), "any_incl_king" (любая своя),
## "line" (своя на той же вертикали/горизонтали), "knight" (своя на клетке хода коня).
var swap_mode: StringName = &""
## SWAP: проверка свободного пути между фигурами (rook_bastion).
var swap_path_free: bool = false
## PAWN_STEP: "march" (2 вперёд, обе пусты, double_step+ep, возможно превращение),
## "forward" (взятие прямо вперёд), "side" (1 влево/вправо/назад на пустую).
var pawn_mode: StringName = &""