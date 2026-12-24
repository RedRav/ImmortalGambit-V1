# tools/measure_ai.gd
# Замеры производительности AI (SPECIFICATION.md 7.2/15.7; задача M4): набор
# позиций × 5 профилей, таблица (позиция, профиль, глубина, узлы, мс) для
# docs/balance_report.md. Таймер ВЫКЛ (естественная стоимость depth/бюджета);
# бюджет узлов — как в профилях. Запуск:
#   godot --headless --path . --script res://tools/measure_ai.gd
extends SceneTree

const C := preload("res://core/rules/constants.gd")

## Позиции: [имя, FEN, "none"|"white_ab"|"black_ab"]. FEN — из тестов/встреч
## (заведомо валидные); ability-варианты стартовой позиции имитируют бой.
const POSITIONS: Array = [
	["start", "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1", "none"],
	["start_b", "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR b KQkq - 0 1", "none"],
	["start_white_ab", "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1", "white_ab"],
	["start_black_ab", "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR b KQkq - 0 1", "black_ab"],
	["mate_w", "6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 1", "none"],
	["last_stand", "k2q4/8/8/8/8/8/6PP/7K b - - 0 1", "white_ab"],
	["opening_w", "rnbqkbnr/pp1ppppp/8/2p5/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1", "none"],
	["opening_b", "r1bqkbnr/pppp1ppp/2n5/4p3/2B1P3/5N2/PPPP1PPP/RNBQK2R b KQkq - 0 1", "none"],
	["castle", "r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1", "none"],
	["queen_end", "4k3/8/8/8/3Q4/8/8/4K3 w - - 0 1", "none"],
	["rook_end", "4k3/8/8/8/8/8/8/R3K3 w - - 0 1", "none"],
	["pawn_end", "8/3kP3/8/8/8/8/8/4K3 w - - 0 1", "none"],
	["q_vs_q", "3qk3/8/8/8/8/8/6PP/3Q3K b - - 0 1", "none"],
	["middlegame", "r1bq1rk1/pppp1ppp/2n2n2/4p3/2B1P3/2NP1N2/PPP2PPP/R1BQ1RK1 w - - 0 1", "none"],
]

var _profiles: Array[StringName] = [&"recruit", &"regular", &"veteran", &"elite", &"boss"]


func _initialize() -> void:
	print("| Позиция | Профиль | Глубина | Заверш. | Узлы | мс | Ход |")
	print("|---|---|---|---|---|---|---|")
	for entry in POSITIONS:
		var name: String = entry[0]
		var state := _build_state(String(entry[1]), String(entry[2]))
		if state == null:
			print("| %s | (все) | - | - | - | - | FEN ERROR |" % name)
			continue
		for profile in _profiles:
			_measure(state, name, profile)
	print("=== measure done ===")
	quit(0)


func _measure(state: GameState, name: String, profile: StringName) -> void:
	var params := AIProfiles.params_for(profile)
	var res := Search.find_best_move(state, params, 12345, {"time_limit_ms": 0})
	var move: Move = res.get("move", null)
	var move_text := "null"
	if move != null:
		move_text = "%d->%d%s%s" % [move.from, move.to,
			(" ab=" + str(move.ability_id)) if move.ability_id != &"" else "",
			(" pr=" + str(move.promotion)) if move.promotion != &"" else ""]
	print("| %s | %s | %s | %s | %s | %s | %s |" % [
		name, str(profile), str(res.get("depth", 0)), str(res.get("completed_depth", 0)),
		str(res.get("nodes", 0)), str(res.get("elapsed_ms", 0)), move_text])


func _build_state(fen: String, setup: String) -> GameState:
	var state := GameState.from_fen(fen)
	if state == null:
		return null
	match setup:
		"white_ab":
			state.set_hero_abilities(&"king", [&"king_last_stand"])
			state.set_hero_abilities(&"queen", [&"queen_phoenix", &"queen_knight_star"])
			state.set_hero_abilities(&"rook", [&"rook_ram", &"rook_ghost_step"])
			state.set_hero_abilities(&"bishop", [&"bishop_glide", &"bishop_crosscut"])
			state.set_hero_abilities(&"knight", [&"knight_gambit", &"knight_circus"])
			state.set_hero_abilities(&"pawn", [&"pawn_bayonet", &"pawn_forced_march", &"pawn_reform"])
		"black_ab":
			# Имитация фазы 2 босса: способности чёрных на исходных клетках.
			state.set_piece_abilities(60, [&"king_double_step", &"king_swap"])  # e8
			state.set_piece_abilities(59, [&"queen_knight_star", &"queen_mirror_swap"])  # d8
			state.set_piece_abilities(56, [&"rook_bastion"])  # a8
			state.set_piece_abilities(63, [&"rook_ram", &"rook_ghost_step"])  # h8
			state.set_piece_abilities(57, [&"bishop_glide"])  # b8
			state.set_piece_abilities(62, [&"bishop_leap"])  # g8
			state.set_piece_abilities(58, [&"knight_gambit"])  # c8
			state.set_piece_abilities(61, [&"knight_circus"])  # f8
			for file in range(8):
				state.set_piece_abilities((6 << 3) | file, [&"pawn_bayonet"])  # 7-й горизонтали
	return state
