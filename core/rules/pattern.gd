# core/rules/pattern.gd
# Шаблоны ходов фигур (SPECIFICATION.md, 13.4 п.1).
# Базовые паттерны: leaper (конь, король), slider (ладья, слон, ферзь);
# пешка описана геометрическими константами ниже (её логика direction-зависима
# и живёт в move_generator.gd).
# Кодирование смещений: enc = ((df + 4) << 3) | (dr + 4), где df — изменение
# файла, dr — изменение горизонтали (∈ [-4..3]). Декодирование: df_of/dr_of.
# Заготовка M2: Kind.SWAP/REFORM и поля ignore_blockers/targets_empty_only/
# can_capture — под шаблоны способностей (slider с ignore_blockers, leaper,
# swap, reform). Реализация способностей — в M2 через AbilitySystem.
class_name Pattern
extends RefCounted

enum Kind { LEAPER, SLIDER, SWAP, REFORM }

## Кодировка смещения (df, dr) в целое.
static func enc(df: int, dr: int) -> int:
	return ((df + 4) << 3) | (dr + 4)


static func df_of(e: int) -> int:
	return (e >> 3) - 4


static func dr_of(e: int) -> int:
	return (e & 7) - 4


## Kind: тип шаблона.
var kind: int = Kind.LEAPER
## LEAPER/SLIDER: закодированные смещения (df, dr); SLIDER — направления лучей.
var offsets: PackedInt32Array = PackedInt32Array()
## SLIDER: максимальная дальность в клетках; 0 = без ограничения. LEAPER игнорирует.
var max_range: int = 0
## M2 (TODO): игнорировать блокирующие фигуры (роок_ghost_step и т.п.).
var ignore_blockers: bool = false
## M2 (TODO): только пустые клетки, без взятий (reform, ghost_step, pawn_reform).
var targets_empty_only: bool = false
## M2 (TODO): может ли шаблон завершаться взятием (иначе — только ходы).
var can_capture: bool = true


static func _leaper(offsets: PackedInt32Array) -> Pattern:
	var p := Pattern.new()
	p.kind = Kind.LEAPER
	p.offsets = offsets
	return p


static func _slider(offsets: PackedInt32Array) -> Pattern:
	var p := Pattern.new()
	p.kind = Kind.SLIDER
	p.offsets = offsets
	p.max_range = 0
	return p


## Конь: 8 прыжков (2+1).
static func knight() -> Pattern:
	return _leaper(PackedInt32Array([
		enc(1, 2), enc(2, 1), enc(-1, 2), enc(-2, 1), enc(1, -2), enc(2, -1), enc(-1, -2), enc(-2, -1),
	]))


## Король: 8 смежных клеток (без рокировки — она отдельная проверка).
static func king() -> Pattern:
	return _leaper(PackedInt32Array([
		enc(1, 0), enc(1, 1), enc(0, 1), enc(-1, 1), enc(-1, 0), enc(-1, -1), enc(0, -1), enc(1, -1),
	]))


## Ладья: 4 ортогональных луча.
static func rook() -> Pattern:
	return _slider(PackedInt32Array([enc(1, 0), enc(-1, 0), enc(0, 1), enc(0, -1)]))


## Слон: 4 диагональных луча.
static func bishop() -> Pattern:
	return _slider(PackedInt32Array([enc(1, 1), enc(-1, 1), enc(-1, -1), enc(1, -1)]))


## Ферзь: 8 лучей.
static func queen() -> Pattern:
	return _slider(PackedInt32Array([
		enc(1, 0), enc(-1, 0), enc(0, 1), enc(0, -1), enc(1, 1), enc(-1, 1), enc(-1, -1), enc(1, -1),
	]))


## Геометрия пешки (используется move_generator.gd):
## ход вперёд на 1; двойной ход только со стартовой горизонтали;
## взятия по диагонали вперёд; взятие на проходе; превращение на последней горизонтали.
const PAWN_FORWARD_WHITE := 8
const PAWN_FORWARD_BLACK := -8
const PAWN_DOUBLE_DELTA_WHITE := 16
const PAWN_DOUBLE_DELTA_BLACK := -16
const PAWN_START_RANK_WHITE := 1
const PAWN_START_RANK_BLACK := 6
const PAWN_PROMOTION_RANK_WHITE := 7
const PAWN_PROMOTION_RANK_BLACK := 0
