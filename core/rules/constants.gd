# core/rules/constants.gd
# Базовые константы правил (SPECIFICATION.md, 13.3).
# Ядро (core/) не зависит от сцен, autoload-ов и глобального RNG.
# Коды клеток: 0 = a1 … 63 = h8; индекс = ранг * 8 + файл (файл — младшие биты).
extends RefCounted

## Стороны (13.3: WHITE = 0, BLACK = 1).
const WHITE := 0
const BLACK := 1

## Типы фигур (PieceState.type — StringName, см. 13.3).
const TYPE_KING := &"king"
const TYPE_QUEEN := &"queen"
const TYPE_ROOK := &"rook"
const TYPE_BISHOP := &"bishop"
const TYPE_KNIGHT := &"knight"
const TYPE_PAWN := &"pawn"

## Доска (13.3: board: Array[int], -1 = пусто).
const BOARD_SIZE := 64
const FILE_COUNT := 8
const RANK_COUNT := 8
const EMPTY := -1

## Права рокировки — битовая маска wK/wQ/bK/bQ (13.3: castling: int).
const CASTLE_WHITE_KING := 1
const CASTLE_WHITE_QUEEN := 2
const CASTLE_BLACK_KING := 4
const CASTLE_BLACK_QUEEN := 8
const CASTLE_NONE := 0
const CASTLE_ALL := 15

## Статус стадии (13.3: status: int; ничьи = BLACK_WON с причиной).
const STATUS_ONGOING := 0
const STATUS_WHITE_WON := 1
const STATUS_BLACK_WON := 2

## Причины окончания стадии (13.3: end_reason: StringName).
const END_REASON_NONE := &""
const END_REASON_CHECKMATE := &"checkmate"
const END_REASON_STALEMATE := &"stalemate"
const END_REASON_REPETITION := &"repetition"
const END_REASON_MOVE_LIMIT := &"move_limit"



## Код клетки по файлу (0 = a … 7 = h) и горизонтали (0 = ряд 1 … 7 = ряд 8):
## square(0, 0) = a1 = 0, square(7, 7) = h8 = 63.
static func square(file: int, rank: int) -> int:
	return (rank << 3) | file


## Файл клетки (0 = a1 … 7 = h1).
static func file_of(sq: int) -> int:
	return sq & 7


## Горизонталь клетки (0 = ряд 1 … 7 = ряд 8).
static func rank_of(sq: int) -> int:
	return sq >> 3
