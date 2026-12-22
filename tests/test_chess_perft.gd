# tests/test_chess_perft.gd
# Perft-тесты (SPECIFICATION.md, 15.2): начальной позиция, Kiwipete, позиции
# 3–5 стандартного набора. Глубина 4 — только в полном прогоне (раннер с --full:
# godot --headless --path . --script res://tests/run_tests.gd -- --full).
# Группа: chess (фильтр --filter=perft).
extends "res://tests/assertions.gd"

## Раннер выставляет true при аргументе --full; без него глубокие perft пропускаются.
var full_run := false

const START := "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
const KIWIPETE := "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1"
const POS3 := "8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1"
const POS4 := "r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1"
const POS5 := "rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8"


func _perft(fen: String, depth: int, expected: int, label: String) -> void:
	var state := GameState.from_fen(fen)
	assert_not_null(state, "FEN должен разбираться: %s" % label)
	if state == null:
		return
	var start_ms := Time.get_ticks_msec()
	var actual := Rules.perft(state, depth)
	var elapsed_ms := Time.get_ticks_msec() - start_ms
	assert_eq(actual, expected, "%s perft(%d): ожидалось %d, получено %d (%d мс)" % [label, depth, expected, actual, elapsed_ms])


func test_perft_start() -> void:
	_perft(START, 1, 20, "начальная позиция")
	_perft(START, 2, 400, "начальная позиция")
	_perft(START, 3, 8902, "начальная позиция")
	if full_run:
		_perft(START, 4, 197281, "начальная позиция")
	else:
		print("       (глубина 4 пропущена; запустите с --full)")


func test_perft_kiwipete() -> void:
	_perft(KIWIPETE, 1, 48, "kiwipete")
	_perft(KIWIPETE, 2, 2039, "kiwipete")
	_perft(KIWIPETE, 3, 97862, "kiwipete")
	if full_run:
		_perft(KIWIPETE, 4, 4085603, "kiwipete")
	else:
		print("       (глубина 4 пропущена; запустите с --full)")


func test_perft_positions_3_4_5() -> void:
	_perft(POS3, 1, 14, "позиция 3")
	_perft(POS3, 2, 191, "позиция 3")
	_perft(POS3, 3, 2812, "позиция 3")
	_perft(POS4, 1, 6, "позиция 4")
	_perft(POS4, 2, 264, "позиция 4")
	_perft(POS4, 3, 9467, "позиция 4")
	_perft(POS5, 1, 44, "позиция 5")
	_perft(POS5, 2, 1486, "позиция 5")
	_perft(POS5, 3, 62379, "позиция 5")


func test_perft_state_not_mutated() -> void:
	# Внутренний make/unmake путь perft не должен мутировать входное состояние.
	var state := GameState.from_fen(START)
	var board_before := state.board.duplicate()
	Rules.perft(state, 3)
	assert_true(state.board == board_before, "perft не мутирует доску входного состояния")
	assert_eq(state.ply, 0, "perft не меняет ply")
	assert_eq(state.side_to_move, 0, "perft не меняет сторону хода")
