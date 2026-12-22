# tests/test_constants.gd
# Тривиальный тест каркаса (M0): коды клеток, цвета сторон, file/rank-хелперы.
extends "res://tests/assertions.gd"

const C := preload("res://core/rules/constants.gd")


func test_square_codes() -> void:
	# a1 = 0, h1 = 7, a8 = 56, h8 = 63 (SPECIFICATION.md, 13.3).
	assert_eq(C.square(0, 0), 0, "a1 must be 0")
	assert_eq(C.square(7, 0), 7, "h1 must be 7")
	assert_eq(C.square(0, 7), 56, "a8 must be 56")
	assert_eq(C.square(7, 7), 63, "h8 must be 63")


func test_colors() -> void:
	assert_eq(C.WHITE, 0, "WHITE must be 0")
	assert_eq(C.BLACK, 1, "BLACK must be 1")
	assert_ne(C.WHITE, C.BLACK, "colors must differ")


func test_file_rank_helpers() -> void:
	for sq in range(C.BOARD_SIZE):
		var file: int = C.file_of(sq)
		var rank: int = C.rank_of(sq)
		assert_eq(C.square(file, rank), sq, "roundtrip failed for square %d" % sq)
		assert_true(file >= 0 and file < C.FILE_COUNT, "file out of range for %d" % sq)
		assert_true(rank >= 0 and rank < C.RANK_COUNT, "rank out of range for %d" % sq)


func test_castling_mask() -> void:
	assert_eq(C.CASTLE_NONE, 0, "CASTLE_NONE must be 0")
	assert_eq(C.CASTLE_ALL, 15, "CASTLE_ALL must be 15")
	var all_rights: int = C.CASTLE_WHITE_KING | C.CASTLE_WHITE_QUEEN | C.CASTLE_BLACK_KING | C.CASTLE_BLACK_QUEEN
	assert_eq(all_rights, C.CASTLE_ALL, "rights bits must sum to CASTLE_ALL")
