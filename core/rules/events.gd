# core/rules/events.gd
# Доменные события ядра (SPECIFICATION.md, 13.1 п.5, 13.5).
# Формат: Dictionary с обязательным ключом "type" (StringName, константы ниже)
# и полями, достаточными для презентации (uid фигур, клетки, причина исхода).
# Ядро не вызывает звук/анимацию напрямую — сцену читает BattleController.
# M1: MoveApplied, PieceCaptured, Check, Castled, Promoted, EnPassant,
#     StageWon, Stalemate, RepetitionDraw, MoveLimitReached.
# M2: SpecialMove (любой спецход способностью), SwapApplied (обмен местами),
#     PhoenixArmed (ферзь взят, возврат запланирован), PhoenixReturned (ферзь
#     вернулся на первую горизонталь), LastStandTriggered (сняты атакующие).
# M3 добавит: XpGained, LevelUp, DraftOpened, BossPhaseChanged.
class_name GameEvents
extends RefCounted

const MOVE_APPLIED := &"MoveApplied"
const PIECE_CAPTURED := &"PieceCaptured"
const CHECK := &"Check"
const CASTLED := &"Castled"
const PROMOTED := &"Promoted"
const EN_PASSANT := &"EnPassant"
const STAGE_WON := &"StageWon"
const STALEMATE := &"Stalemate"
const REPETITION_DRAW := &"RepetitionDraw"
const MOVE_LIMIT_REACHED := &"MoveLimitReached"
const SPECIAL_MOVE := &"SpecialMove"
const SWAP_APPLIED := &"SwapApplied"
const PHOENIX_ARMED := &"PhoenixArmed"
const PHOENIX_RETURNED := &"PhoenixReturned"
const LAST_STAND_TRIGGERED := &"LastStandTriggered"
