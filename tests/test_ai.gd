# tests/test_ai.gd
# Тесты AI (SPECIFICATION.md, 8.5 + 15.5): детерминированный поиск на примитивах
# Rules, терминалы (мат/пат/повторение/лимит), Last Stand не считается матом,
# AI предпочитает пат взятию, мат в 1 (включая спецходы), не отдаёт ферзя на
# глубине 2, легальность+пределы на 20 позициях,Evaluator (материал/терминалы/
# симметрия), 10 позиций со способностями (без мутации состояния/черновиков/XP,
# пределы времени), AIService (поток == синхронный результат, повторный запрос).
# Группа: ai (фильтр --filter=test_ai).
extends "res://tests/assertions.gd"

const C := preload("res://core/rules/constants.gd")

## Флаг полного прогона (раннер устанавливает из --full): пределы времени мягче.
var full_run := false

## Node-экземпляры тестов (AIService) — освобождаются в _teardown.
var _services: Array = []


func _teardown() -> void:
	for svc in _services:
		if is_instance_valid(svc):
			(svc as Node).free()
	_services.clear()


## ---------------------------------------------------------------------------
## Вспомогательные
## ---------------------------------------------------------------------------

## Ключ хода для сравнений (из всех полей, влияющих на идентичность).
func _mv_key(move: Move) -> String:
	if move == null:
		return "null"
	return "%d|%d|%d|%s|%s" % [move.from, move.to, move.piece_uid, str(move.ability_id), str(move.promotion)]


func _find_move(moves: Array, from_sq: int, to_sq: int, ability: StringName = &"") -> Move:
	for m in moves:
		if m.from == from_sq and m.to == to_sq and m.ability_id == ability:
			return m
	return null


## Ход найден среди легальных РЕАЛЬНОГО состояния (критерий 8.1).
func _move_is_legal(state: GameState, move: Move) -> bool:
	for m in Rules.get_legal_moves(state):
		if m.from == move.from and m.to == move.to and m.piece_uid == move.piece_uid \
				and m.ability_id == move.ability_id and m.promotion == move.promotion:
			return true
	return false


## Отпечаток состояния: доска + все счётчики/триггерные поля + фигуры + герои.
## Поиск не должен мутировать боевое состояние (15.5) — отпечаток неизменен.
func _state_fp(state: GameState) -> String:
	var parts: Array[String] = []
	parts.append(str(state.board))
	parts.append(state.position_signature())
	parts.append(str(state.usage))
	parts.append(str(state.side_usage))
	parts.append(str(state.repetition_counts))
	parts.append("%d|%d|%d|%d|%d|%d|%s" % [
		state.side_to_move, state.castling, state.ep_square, state.ply,
		state.phoenix_queen_uid, state.pieces_with_abilities, str(state.phoenix_pending)])
	for uid in state.pieces.keys():
		var p: PieceState = state.pieces[uid]
		parts.append("%d:%d:%d:%s:%s" % [uid, int(p.alive), p.square, str(p.type), str(p.abilities)])
	parts.append(str(state.heroes))
	return "|".join(parts)


## Максимальный предел мс для замеров в тестах (CI мягче; 15.7).
func _time_cap() -> int:
	return 3000 if full_run else 1500


## Расстановка способностей для тест-позиций (setup-метка из таблиц ниже).
func _apply_setup(state: GameState, setup: String) -> void:
	match setup:
		"white_full":
			state.set_hero_abilities(&"king", [&"king_last_stand"])
			state.set_hero_abilities(&"queen", [&"queen_phoenix", &"queen_knight_star"])
			state.set_hero_abilities(&"rook", [&"rook_ram", &"rook_ghost_step"])
			state.set_hero_abilities(&"bishop", [&"bishop_glide", &"bishop_crosscut"])
			state.set_hero_abilities(&"knight", [&"knight_gambit", &"knight_circus"])
			state.set_hero_abilities(&"pawn", [&"pawn_bayonet", &"pawn_forced_march", &"pawn_reform"])
		"black_full":
			# Имитация фазы 2 босса: способности чёрных (клетки исходной расстановки).
			state.set_piece_abilities(60, [&"king_double_step", &"king_swap"])
			state.set_piece_abilities(59, [&"queen_knight_star", &"queen_mirror_swap"])
			state.set_piece_abilities(56, [&"rook_bastion"])
			state.set_piece_abilities(63, [&"rook_ram", &"rook_ghost_step"])
			state.set_piece_abilities(57, [&"bishop_glide"])
			state.set_piece_abilities(62, [&"bishop_leap"])
			state.set_piece_abilities(58, [&"knight_gambit"])
			state.set_piece_abilities(61, [&"knight_circus"])
			for file in range(8):
				state.set_piece_abilities((6 << 3) | file, [&"pawn_bayonet"])
		"rook_ghost":
			state.set_hero_abilities(&"rook", [&"rook_ghost_step"])
		"king_ls":
			state.set_hero_abilities(&"king", [&"king_last_stand"])
		"queen_ph":
			state.set_hero_abilities(&"queen", [&"queen_phoenix", &"queen_knight_star"])
		"knight_circus":
			state.set_hero_abilities(&"knight", [&"knight_circus"])
		"pawn_reform":
			state.set_hero_abilities(&"pawn", [&"pawn_reform"])
		"pawn_bayonet_reform":
			state.set_hero_abilities(&"pawn", [&"pawn_bayonet", &"pawn_reform"])


## ---------------------------------------------------------------------------
## 7.2: параметры профилей
## ---------------------------------------------------------------------------

func test_profiles_match_spec() -> void:
	var expected := {
		&"recruit": {"max_depth": 1, "iterative": false, "quiescence": 0, "node_budget": 3000, "margin_cp": 80, "noise_max": 10},
		&"regular": {"max_depth": 2, "iterative": false, "quiescence": 4, "node_budget": 25000, "margin_cp": 15, "noise_max": 10},
		# M8: veteran iterative true + глубина 3 — баланс-подстройка
		# (balance_report M8): уровень 2 не завершался в позициях боя
		# (потолок ~17-20% даже против «чистого» босса — диагностика с пустыми
		# enemy_upgrades); итеративные уровни 1..3 дают конвертацию эндшпилей
		# как у elite (35% vs 0-5% при глубине 2).
		&"veteran": {"max_depth": 3, "iterative": true, "quiescence": 6, "node_budget": 40000, "margin_cp": 0, "noise_max": 0},
		&"elite": {"max_depth": 3, "iterative": true, "quiescence": 6, "node_budget": 80000, "margin_cp": 0, "noise_max": 0},
		# M8: босс ослаблен двумя замерами (balance_report M8.5, финал после
		# 7 раундов): quiescence 8->2 (в бою обе стороны ~глубина 1+q;
		# кривая q8~15/q2~30/q1~10/q0~95 — q2 лучшая точка, рычаг исчерпан),
		# бюджет 150k->800 (7.2 «основное ограничение — бюджет узлов»; 150k
		# был МЁРТВ — таймер раньше; попытка 400+margin15 — промах шага 7).
		&"boss": {"max_depth": 3, "iterative": true, "quiescence": 2, "node_budget": 800, "margin_cp": 0, "noise_max": 0},
	}
	for name in expected:
		var params := AIProfiles.params_for(name)
		var want: Dictionary = expected[name]
		for key in want:
			assert_eq(params.get(key), want[key], "профиль %s: %s" % [str(name), str(key)])
	assert_eq(AIProfiles.DEFAULT_TIME_LIMIT_MS, 1500, "аварийный таймер по умолчанию")
	# Неизвестный профиль — fallback regular (ошибка в лог ожидается).
	assert_eq(AIProfiles.params_for(&"no_such_profile"), expected[&"regular"], "неизвестный профиль -> regular")


## ---------------------------------------------------------------------------
## 8.5: мат в 1 (обычный и спецходом) на глубине 1
## ---------------------------------------------------------------------------

func test_mate_in_one_depth1() -> void:
	# Ra8#: ладья a1 -> a8 по открытому a-файлу... 8-я горизонталь, король g8,
	# пешки f7/g7/h7 — мат. Recruit (глубина 1) обязан его найти.
	var state := GameState.from_fen("6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 1")
	var res := Search.find_best_move(state, AIProfiles.params_for(&"recruit"), 42, {"time_limit_ms": 0})
	var move: Move = res.get("move")
	assert_not_null(move, "найден ход")
	if move != null:
		assert_eq(int(move.from), 0, "мат в 1: from a1")
		assert_eq(int(move.to), 56, "мат в 1: to a8")
	assert_true(int(res.get("eval", 0)) >= 99999, "оценка мата >= 99999 (получено %d)" % int(res.get("eval", 0)))
	assert_false(bool(res.get("fallback", true)), "без fallback")


func test_mate_in_one_special_move() -> void:
	# Тот же мат, но пешка a3 блокирует обычный луч a1-a8: мат ТОЛЬКО тенью
	# (rook_ghost_step — прыжок через блокнер). Спецход обязан быть найден.
	var state := GameState.from_fen("6k1/5ppp/8/8/8/P7/8/R5K1 w - - 0 1")
	state.set_hero_abilities(&"rook", [&"rook_ghost_step"])
	var legal := Rules.get_legal_moves(state)
	assert_null(_find_move(legal, 0, 56, &""), "обычная Ra1-a8 заблокирована пешкой a3")
	assert_not_null(_find_move(legal, 0, 56, &"rook_ghost_step"), "тень a1->a8 доступна")
	var res := Search.find_best_move(state, AIProfiles.params_for(&"recruit"), 42, {"time_limit_ms": 0})
	var move: Move = res.get("move")
	assert_not_null(move, "найден ход")
	if move != null:
		assert_eq(int(move.from), 0, "спец-мат: from a1")
		assert_eq(int(move.to), 56, "спец-мат: to a8")
		assert_eq(str(move.ability_id), "rook_ghost_step", "спец-мат: ability rook_ghost_step")
	assert_true(int(res.get("eval", 0)) >= 99999, "оценка спец-мата >= 99999")


## ---------------------------------------------------------------------------
## 8.5: не отдаёт ферзя на глубине 2
## ---------------------------------------------------------------------------

func test_no_queen_hang_depth2() -> void:
	# Чёрные ходят. Qd5xf5?? (35->37) после gxf5 — ферзь (900) за коня (320).
	# Глубина 2 видит ответ gxf5 -> откат/другой ход должен быть лучше.
	var state := GameState.from_fen("4k3/8/8/3q1N2/6P1/8/8/4K3 b - - 0 1")
	var legal := Rules.get_legal_moves(state)
	assert_not_null(_find_move(legal, 35, 37, &""), "Qxf5 (35->37) доступен — размен возможен")
	var res := Search.find_best_move(state, AIProfiles.params_for(&"veteran"), 7, {"time_limit_ms": 0})
	var move: Move = res.get("move")
	assert_not_null(move, "найден ход")
	if move != null:
		var is_hang := int(move.from) == 35 and int(move.to) == 37
		assert_false(is_hang, "ферзь не должен отдаваться за коня (Qxf5 выбран: %s)" % _mv_key(move))
		assert_true(_move_is_legal(state, move), "выбранный ход легален")


## ---------------------------------------------------------------------------
## 8.5: Last Stand не считается матом
## ---------------------------------------------------------------------------

func test_last_stand_not_counted_as_mate() -> void:
	# Qd8-d1 (59->3) — мат белым (король h1, пешки g2/h2, ферзь давит горизонталь 1).
	var fen := "k2q4/8/8/8/8/8/6PP/7K b - - 0 1"
	# БЕЗ Последнего Рубежа: Qd1 — настоящий мат; recruit (глубина 1) обязан его найти.
	var plain := GameState.from_fen(fen)
	var r1 := Search.find_best_move(plain, AIProfiles.params_for(&"recruit"), 7, {"time_limit_ms": 0})
	var m1: Move = r1.get("move")
	assert_not_null(m1, "найден ход")
	if m1 != null:
		assert_eq(int(m1.from), 59, "без LS: Qd8")
		assert_eq(int(m1.to), 3, "без LS: мат Qd1")
	assert_true(int(r1.get("eval", 0)) >= 99999, "без LS: оценка мата")
	# С Last Stand: Qd1 НЕ мат (ферзь-атакующий снимается, у белых есть ходы) —
	# ветеран (глубина 2) не должен выбираять Qd1 как лучший.
	var with_ls := GameState.from_fen(fen)
	with_ls.set_hero_abilities(&"king", [&"king_last_stand"])
	var r2 := Search.find_best_move(with_ls, AIProfiles.params_for(&"veteran"), 7, {"time_limit_ms": 0})
	var m2: Move = r2.get("move")
	assert_not_null(m2, "найден ход (с LS)")
	if m2 != null:
		var is_qd1 := int(m2.from) == 59 and int(m2.to) == 3
		assert_false(is_qd1, "с LS Qd1 не мат — не должен выбираться (получено %s)" % _mv_key(m2))
		assert_true(_move_is_legal(with_ls, m2), "ход легален (с LS)")


## ---------------------------------------------------------------------------
## 8.5: AI предпочитает пат взятию
## ---------------------------------------------------------------------------

func test_prefers_stalemate_over_capture() -> void:
	# Чёрные ходят. Белые Ka1+Pb2 (пешка заблокирована Pb3, король зажат:
	# a2 — Pb3, b1 — Bd3). ЛЮБОЙ ход чёрных кроме Qxb2 -> пат белых (+99999);
	# Qd2xb2 (11->9) — единственное взятие и НЕ пат (Kxb2). Пат должен победить.
	var state := GameState.from_fen("8/8/8/7k/8/1p1b4/1P1q4/K7 b - - 0 1")
	var legal := Rules.get_legal_moves(state)
	assert_not_null(_find_move(legal, 11, 9, &""), "взятие Qxb2 (11->9) доступно")
	var res := Search.find_best_move(state, AIProfiles.params_for(&"veteran"), 7, {"time_limit_ms": 0})
	var move: Move = res.get("move")
	assert_not_null(move, "найден ход")
	assert_true(int(res.get("eval", 0)) >= 99000, "пат выбран: eval >= 99000 (получено %d)" % int(res.get("eval", 0)))
	if move != null:
		var is_capture := int(move.from) == 11 and int(move.to) == 9
		assert_false(is_capture, "пат предпочтён взятию (Qxb2 выбран: %s)" % _mv_key(move))
		# Контроль: после выбранного хода белые в пате.
		var applied := Rules.apply_move(state, move)
		assert_eq(Rules.get_legal_moves(applied.state).size(), 0, "после хода белых нет ходов")
		assert_eq(int(applied.state.status), C.STATUS_BLACK_WON, "ничья = поражение белых")


## ---------------------------------------------------------------------------
## 8.5: легальность + пределы на 20 позициях (спецходы/обмены/Феникс/ЛР)
## ---------------------------------------------------------------------------

func test_legal_and_limits_20_positions() -> void:
	var positions: Array = [
		["start_w", "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1", "none"],
		["start_b", "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR b KQkq - 0 1", "none"],
		["italian_w", "r1bqkbnr/pppp1ppp/2n5/4p3/2B1P3/5N2/PPPP1PPP/RNBQK2R w KQkq - 0 1", "none"],
		["italian_b", "r1bqkbnr/pppp1ppp/2n5/4p3/2B1P3/5N2/PPPP1PPP/RNBQK2R b KQkq - 0 1", "none"],
		["mate_w", "6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 1", "none"],
		["ghost_mate", "6k1/5ppp/8/8/8/P7/8/R5K1 w - - 0 1", "rook_ghost"],
		["queen_end", "4k3/8/8/8/3Q4/8/8/4K3 w - - 0 1", "none"],
		["rook_end", "4k3/8/8/8/8/8/8/R3K3 w - - 0 1", "none"],
		["pawn_end", "8/3kP3/8/8/8/8/8/4K3 w - - 0 1", "none"],
		["castle", "r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1", "none"],
		["stalemate", "8/8/8/7k/8/1p1b4/1P1q4/K7 b - - 0 1", "none"],
		["last_stand", "k2q4/8/8/8/8/8/6PP/7K b - - 0 1", "king_ls"],
		["queen_hang", "4k3/8/8/3q1N2/6P1/8/8/4K3 b - - 0 1", "none"],
		["promotion", "8/P6k/8/8/8/8/8/7K w - - 0 1", "none"],
		["start_white_ab", "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1", "white_full"],
		["start_black_ab", "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR b KQkq - 0 1", "black_full"],
		["phoenix_start", "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1", "queen_ph"],
		["circus_swap", "4k3/8/8/8/8/8/1P6/R2NK3 w - - 0 1", "knight_circus"],
		["bayonet_reform", "4k3/8/8/4n3/4P3/8/8/4K3 w - - 0 1", "pawn_bayonet_reform"],
		["move_limit", "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1", "none"],
	]
	assert_eq(positions.size(), 20, "20 позиций")
	for entry in positions:
		var label: String = entry[0]
		var state := GameState.from_fen(String(entry[1]))
		assert_not_null(state, "FEN загружен: %s" % label)
		if state == null:
			continue
		_apply_setup(state, String(entry[2]))
		if label == "move_limit":
			state.move_limit_plies = 1  # лимит срабатывает после первого хода.
		var res := Search.find_best_move(state, AIProfiles.params_for(&"recruit"), 123, {"time_limit_ms": 1500})
		var move: Move = res.get("move")
		assert_not_null(move, "%s: ход найден" % label)
		if move == null:
			continue
		assert_true(_move_is_legal(state, move), "%s: ход легален в реальном состоянии" % label)
		assert_true(int(res.get("nodes", 0)) <= 3000, "%s: узлы <= бюджета recruit (3000)" % label)
		assert_true(int(res.get("elapsed_ms", 0)) <= 2000, "%s: время <= 1500+зазор (получено %d)" % [label, int(res.get("elapsed_ms", 0))])
		assert_false(bool(res.get("fallback", true)), "%s: без fallback" % label)


## ---------------------------------------------------------------------------
## 8.1/15.5: детерминизм (одинаковые state+seed+профиль -> одинаковый ход)
## ---------------------------------------------------------------------------

func test_determinism_same_seed() -> void:
	for profile in [&"recruit", &"veteran"]:
		var params := AIProfiles.params_for(profile)
		var state := GameState.from_standard()
		var r1 := Search.find_best_move(state, params, 20261224, {"time_limit_ms": 0})
		var r2 := Search.find_best_move(state.clone(), params, 20261224, {"time_limit_ms": 0})
		assert_eq(_mv_key(r1.get("move")), _mv_key(r2.get("move")), "профиль %s: тот же seed -> тот же ход" % str(profile))
		assert_eq(int(r1.get("eval")), int(r2.get("eval")), "профиль %s: eval детерминирован" % str(profile))
		assert_eq(int(r1.get("nodes")), int(r2.get("nodes")), "профиль %s: nodes детерминированы" % str(profile))


## ---------------------------------------------------------------------------
## 8.2: evaluator — материал, терминалы, симметрия
## ---------------------------------------------------------------------------

func test_evaluator_material_and_symmetry() -> void:
	# Стартовая позиция — полная симметрия: eval == 0 (материал/PST/мобильность/
	# безопасность/способности взаимно уничтожаются).
	var start := GameState.from_standard()
	assert_eq(Evaluator.evaluate(start), 0, "стартовая позиция: eval == 0")
	# Материал (8.2): значения из таблицы.
	assert_eq(int(Evaluator.MATERIAL.get(&"pawn")), 100, "пешка 100")
	assert_eq(int(Evaluator.MATERIAL.get(&"knight")), 320, "конь 320")
	assert_eq(int(Evaluator.MATERIAL.get(&"bishop")), 330, "слон 330")
	assert_eq(int(Evaluator.MATERIAL.get(&"rook")), 500, "ладья 500")
	assert_eq(int(Evaluator.MATERIAL.get(&"queen")), 900, "ферзь 900")
	# Ценность способностей: ферзь со [phoenix (per_side), knight_star (per_piece)]
	# -> +20 (за фигуру) + 30 (за сторону) = 50 пользы белым -> eval == -50.
	var ab := GameState.from_standard()
	ab.set_hero_abilities(&"queen", [&"queen_phoenix", &"queen_knight_star"])
	assert_eq(Evaluator.evaluate(ab), -50, " ability_value: -50")
	# Симметрия (8.2): отражённая позиция (цвета + вертикаль + сторона хода)
	# -> противоположная оценка. A: белым ферзь d2; зеркалирование -> чёрным Qd7.
	var a := GameState.from_fen("4k3/8/8/8/8/8/3Q4/4K3 w - - 0 1")
	var mirror := GameState.from_fen("4k3/3q4/8/8/8/8/8/4K3 b - - 0 1")
	var eval_a := Evaluator.evaluate(a)
	var eval_m := Evaluator.evaluate(mirror)
	assert_ne(eval_a, 0, "позиция асимметрична (eval != 0)")
	assert_eq(eval_a, -eval_m, "eval(A) == -eval(отражённая A)")


func test_search_terminals() -> void:
	# Терминал в поиске (8.2/8.3): нет легальных ходов -> move == null.
	# Чёрные матованы: белый ладья a8 (шах по 8-й), король g8, пешки f7/g7/h7 —
	# ни king-уход (f8/h8 под ударом), ни ход пешки не снимает шах. Чёрные ходят.
	var mated := GameState.from_fen("R5k1/5ppp/8/8/8/8/8/6K1 b - - 0 1")
	var r := Search.find_best_move(mated, AIProfiles.params_for(&"recruit"), 7, {"time_limit_ms": 0})
	assert_null(r.get("move"), "матированная позиция: ходов нет")
	# Лимит ходов (4.3): ply >= move_limit_plies -> ничья = поражение белых.
	# Чёрные ходят: после любого хода белых срабатывает лимит -> +99999 чёрным.
	var limited := GameState.from_fen("rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR b KQkq - 0 1")
	limited.move_limit_plies = 1
	var rl := Search.find_best_move(limited, AIProfiles.params_for(&"recruit"), 7, {"time_limit_ms": 0})
	assert_not_null(rl.get("move"), "лимит: ход найден")
	assert_true(int(rl.get("eval", 0)) >= 99000, "лимит: любой ход = ничья в пользу чёрных (eval >= 99000)")


## ---------------------------------------------------------------------------
## 15.5: 10 позиций со способностями — легальность, без мутации состояния,
## без черновиков/XP, пределы времени
## ---------------------------------------------------------------------------

func test_ability_positions_no_illegal_no_hang() -> void:
	var positions: Array = [
		["start_white_ab", "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1", "white_full"],
		["start_black_ab", "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR b KQkq - 0 1", "black_full"],
		["ghost_mate", "6k1/5ppp/8/8/8/P7/8/R5K1 w - - 0 1", "rook_ghost"],
		["last_stand", "k2q4/8/8/8/8/8/6PP/7K b - - 0 1", "king_ls"],
		["phoenix_start", "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1", "queen_ph"],
		["circus_swap", "4k3/8/8/8/8/8/1P6/R2NK3 w - - 0 1", "knight_circus"],
		["reform", "4k3/8/8/8/4P3/8/8/4K3 w - - 0 1", "pawn_reform"],
		["bayonet_reform", "4k3/8/8/4n3/4P3/8/8/4K3 w - - 0 1", "pawn_bayonet_reform"],
		["castle_full", "r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1", "white_full"],
		["stalemate_ls", "8/8/8/7k/8/1p1b4/1P1q4/K7 b - - 0 1", "king_ls"],
	]
	assert_eq(positions.size(), 10, "10 позиций")
	var cap := _time_cap() + 500
	for entry in positions:
		var label: String = entry[0]
		var state := GameState.from_fen(String(entry[1]))
		assert_not_null(state, "FEN загружен: %s" % label)
		if state == null:
			continue
		_apply_setup(state, String(entry[2]))
		var fp_before := _state_fp(state)
		var res := Search.find_best_move(state, AIProfiles.params_for(&"recruit"), 99, {"time_limit_ms": _time_cap()})
		var move: Move = res.get("move")
		assert_not_null(move, "%s: ход найден" % label)
		if move == null:
			continue
		assert_true(_move_is_legal(state, move), "%s: ход легален" % label)
		assert_true(int(res.get("elapsed_ms", 0)) <= cap, "%s: время <= предел" % label)
		# 15.5: процессинг не создаёт черновиков и не меняет XP/героев.
		assert_eq(state.pending_drafts.size(), 0, "%s: без черновиков (process_progression=false)" % label)
		assert_eq(_state_fp(state), fp_before, "%s: состояние не мутировано поиском" % label)
	# Глубина 2 на позиции со способностями (Феникс): легальность + время.
	var deep := GameState.from_fen("rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1")
	deep.set_hero_abilities(&"queen", [&"queen_phoenix", &"queen_knight_star"])
	var fp2 := _state_fp(deep)
	var rd := Search.find_best_move(deep, AIProfiles.params_for(&"veteran"), 99, {"time_limit_ms": _time_cap()})
	assert_not_null(rd.get("move"), "veteran+abilities: ход найден")
	if rd.get("move") != null:
		assert_true(_move_is_legal(deep, rd.move), "veteran+abilities: ход легален")
	assert_true(int(rd.get("elapsed_ms", 0)) <= cap, "veteran+abilities: время <= предел")
	assert_eq(_state_fp(deep), fp2, "veteran+abilities: состояние не мутировано")


## ---------------------------------------------------------------------------
## 15.5: хеш боевого GameState не меняется поиском (отдельно, глубокий профиль)
## ---------------------------------------------------------------------------

func test_search_does_not_mutate_state() -> void:
	var start := GameState.from_standard()
	var fp_start := _state_fp(start)
	Search.find_best_move(start, AIProfiles.params_for(&"veteran"), 5, {"time_limit_ms": 0})
	assert_eq(_state_fp(start), fp_start, "veteran/startpos: состояние не мутировано")
	var ab := GameState.from_standard()
	ab.set_hero_abilities(&"king", [&"king_last_stand"])
	ab.set_hero_abilities(&"queen", [&"queen_phoenix", &"queen_knight_star"])
	ab.set_hero_abilities(&"rook", [&"rook_ram", &"rook_ghost_step"])
	ab.set_hero_abilities(&"knight", [&"knight_gambit", &"knight_circus"])
	var fp_ab := _state_fp(ab)
	Search.find_best_move(ab, AIProfiles.params_for(&"boss"), 5, {"time_limit_ms": 0})
	assert_eq(_state_fp(ab), fp_ab, "boss/abilities: состояние не мутировано")


## ---------------------------------------------------------------------------
## 8.4: AIService — поток == синхронный результат; повторный запрос
## ---------------------------------------------------------------------------

func test_ai_service_threaded_matches_sync() -> void:
	var svc := AIService.new()
	_services.append(svc)
	var state := GameState.from_standard()
	var seed := 777
	var overrides := {"time_limit_ms": 0}
	svc.request_move(state, &"regular", seed, overrides)
	# Повторный запрос во время поиска — no-op (предупреждение в лог).
	svc.request_move(state, &"regular", seed, overrides)
	assert_true(svc.is_busy(), "поиск выполняется")
	var finished := _poll_until_done(svc)
	assert_true(finished, "поиск завершился за отведённое время")
	var threaded: Dictionary = svc.get_result()
	assert_not_null(threaded.get("move"), "поточный результат: ход есть")
	# Синхронный запуск с ТЕМИ ЖЕ seed/параметрами/таймером-выкл.
	var sync := Search.find_best_move(GameState.from_standard(), AIProfiles.params_for(&"regular"), seed, overrides)
	assert_eq(_mv_key(threaded.get("move")), _mv_key(sync.get("move")), "поток == синхронный: ход")
	assert_eq(int(threaded.get("eval", -1)), int(sync.get("eval", -2)), "поток == синхронный: eval")
	assert_eq(int(threaded.get("depth", -1)), int(sync.get("depth", -2)), "поток == синхронный: depth")
	assert_eq(int(threaded.get("nodes", -1)), int(sync.get("nodes", -2)), "поток == синхронный: nodes")
	# Повторный запрос ПОСЛЕ завершения работает.
	svc.request_move(state, &"regular", seed, overrides)
	finished = _poll_until_done(svc)
	assert_true(finished, "повторный поиск завершился")
	var second: Dictionary = svc.get_result()
	assert_eq(_mv_key(second.get("move")), _mv_key(threaded.get("move")), "повторный запрос: тот же ход")
	assert_false(svc.is_busy(), "после завершения свободен")


func _poll_until_done(svc: AIService) -> bool:
	var frames := 0
	while svc.is_busy() and frames < 2400:
		OS.delay_msec(5)
		svc.poll()
		frames += 1
	return not svc.is_busy()