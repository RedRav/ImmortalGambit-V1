# core/ai/search.gd
# Поиск (SPECIFICATION.md, 8.1/8.3): детерминированный negamax alpha-beta на
# ТЕХ ЖЕ примитивах, что и Rules (MoveGenerator/AttackMap/_apply_in_place/
# _undo_in_place/_legal_moves_in_place), без клонирования состояния на узел.
#
# Узел = позиция ПОСЛЕ хода. Полный конвейер исходов (зеркало Rules.apply_move
# с process_progression=false, process_triggers=true, record_repetition=true):
#   Последний рубеж -> сигнатура/повторение -> легальные ходы -> мат/пат/
#   повторение/лимит. Триггеры «Феникса» — в _make/_undo (snapshot/restore для
#   точного отката). Отдельной упрощённой реализации правил НЕТ (8.1).
#
# Детерминизм (8.1/15.5): одинаковые state + seed + профиль + отключённый таймер
# -> одинаковый ход. RNG локальный (RandomNumberGenerator от hash(seed,
# encounter_id, stage_index, ply)); глобальный randi() запрещён; системное время
# — только аварийный таймер и метрика elapsed_ms (16.4). Без TT (MVP, 8.3 п.6).
class_name Search
extends RefCounted

const C := preload("res://core/rules/constants.gd")

const INF_SCORE := 1000000
const MATE_BASE := 100000


## Поиск лучшего хода. Возвращает {move, eval, depth, completed_depth, nodes,
## elapsed_ms, fallback} (8.4 + служебные поля). move — легальный ход из
## Rules.get_legal_moves(state) реального состояния (или null, если ходов нет);
## eval — оценка выбранного хода с точки зрения стороны хода (с корневым шумом);
## depth — глубина использованного уровня; completed_depth — последний полностью
## завершённый уровень итеративного углубления; fallback — true, если сработал
## запасной ход (первый легальный). params — параметры профиля (AIProfiles);
## limits — {time_limit_ms, cancel_flag, encounter_id} (0/пусто — таймер выкл).
static func find_best_move(state: GameState, params: Dictionary, rng_seed: int, limits: Dictionary = {}) -> Dictionary:
	var start_ms := Time.get_ticks_msec()
	var result := {
		"move": null,
		"eval": 0,
		"depth": 0,
		"completed_depth": 0,
		"nodes": 0,
		"elapsed_ms": 0,
		"fallback": false,
	}
	var legal_root := Rules.get_legal_moves(state)
	if legal_root.is_empty():
		push_warning("Search.find_best_move: нет легальных ходов (status=%d, end_reason=%s)" % [state.status, str(state.end_reason)])
		result["elapsed_ms"] = Time.get_ticks_msec() - start_ms
		return result
	var timer_ms := int(limits.get("time_limit_ms", 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = _root_rng_seed(rng_seed, limits, state)
	var ctx := {
		"nodes": 0,
		"node_limit": int(params.get("node_budget", 3000)),
		"timer_ms": timer_ms,
		"deadline_ms": start_ms + timer_ms,
		"cancel_flag": limits.get("cancel_flag", {}),
		"stopped": false,
		"rng": rng,
		"params": params,
		"quiescence": int(params.get("quiescence", 0)),
	}
	var max_depth := int(params.get("max_depth", 1))
	var iterative := bool(params.get("iterative", false))
	var noise_max := int(params.get("noise_max", 0))
	var margin := int(params.get("margin_cp", 0))
	var prev_best: Move = null
	var level_moves: Array[Move] = []
	var level_scores: Array[int] = []
	var used_depth := 0
	var completed_depth := 0
	# Фиксированная глубина (recruit/regular/veteran): один уровень на max_depth.
	# Итеративное углубление (elite/boss): уровни 1..max_depth с лучшим из-prev_best.
	var depth := 1
	if not iterative:
		depth = max_depth
	while depth <= max_depth:
		var ordered := _order_root(legal_root, state, prev_best)
		var cur_moves: Array[Move] = []
		var cur_scores: Array[int] = []
		var stopped_mid := false
		for move in ordered:
			var undo := _make(state, move, ctx)
			var score := -_node(state, depth - 1, int(ctx["quiescence"]), -INF_SCORE, INF_SCORE, ctx)
			_undo(state, undo)
			if noise_max > 0:
				score += int(ctx["rng"].randi_range(0, noise_max))
			cur_moves.append(move)
			cur_scores.append(score)
			if bool(ctx["stopped"]):
				stopped_mid = true
				break
		var usable := false
		if not stopped_mid:
			usable = true
		elif not cur_moves.is_empty():
			if not iterative:
				# Фиксированная глубина: частичный уровень лучше, чем ничего.
				usable = true
			elif level_moves.is_empty():
				# Итеративное углубление (M8): ни одного завершённого уровня —
				# таймер/бюджет оборвал уровень 1. Частичный уровень лучше
				# fallback «первый легальный»: в тяжёлых позициях обе стороны
				# воспроизводили первый легальный -> детерминированный цикл ->
				# повтор позиции (elite vs boss: repetition за 23 ply, 0/20
				# побед при margin/noise 0 — balance_report M8).
				usable = true
		if usable:
			level_moves = cur_moves
			level_scores = cur_scores
			used_depth = depth
			var best_i := 0
			for i in range(1, cur_scores.size()):
				if cur_scores[i] > cur_scores[best_i]:
					best_i = i
			prev_best = cur_moves[best_i]
			if not stopped_mid:
				completed_depth = depth
		if stopped_mid or not iterative:
			break
		depth += 1
	var chosen: Move
	var chosen_score := 0
	var fallback := false
	if level_moves.is_empty():
		# Нет результатов (отмена/бюджет до первого корневого хода) — первый легальный.
		chosen = legal_root[0]
		fallback = true
	else:
		var idx := _select_index(level_moves, level_scores, margin, ctx)
		chosen = level_moves[idx]
		chosen_score = level_scores[idx]
	# 8.1: ход обязан быть легальным в РЕАЛЬНОМ состоянии; иначе ошибка + fallback.
	var final_legal := Rules.get_legal_moves(state)
	var valid := false
	for m in final_legal:
		if _same_move(m, chosen):
			valid = true
			break
	if not valid:
		push_error("Search.find_best_move: выбранный ход не найден среди легальных реального состояния — fallback на первый легальный")
		chosen = final_legal[0]
		fallback = true
	result["move"] = chosen
	result["eval"] = chosen_score
	result["depth"] = used_depth
	result["completed_depth"] = completed_depth
	result["nodes"] = int(ctx["nodes"])
	result["elapsed_ms"] = Time.get_ticks_msec() - start_ms
	result["fallback"] = fallback
	return result


## ---------------------------------------------------------------------------
## Узел поиска
## ---------------------------------------------------------------------------

## Узел negamax/quiescence. Счётчик узлов + бюджет/таймер/отмена (8.3 п.5),
## затем полный конвейер исходов. depth > 0 — основной цикл; depth <= 0 —
## quiescence (q_left — оставшиеся полуходы взятий; 0 — только stand-pat).
static func _node(state: GameState, depth: int, q_left: int, alpha: int, beta: int, ctx: Dictionary) -> int:
	ctx["nodes"] = int(ctx["nodes"]) + 1
	var nodes: int = int(ctx["nodes"])
	if nodes >= int(ctx["node_limit"]):
		ctx["stopped"] = true
	# M8 (8.3 п.5 / 15.7): отмена/аварийный таймер — ПРОВЕРКА КАЖДЫЙ узел
	# (было: каждые 256). Бенч Time.get_ticks_msec = 0.081 мкс/вызов —
	# overhead ≤0.3% даже в быстрых позициях; гранулярность 256 давала
	# overshoot таймера до ~2.5× в тяжёлых позициях со способностями
	# (~12 мс/узел: 2400–3687 мс при пределе 1500 мс) — balance_report M8.
	elif bool((ctx["cancel_flag"] as Dictionary).get("value", false)):
		ctx["stopped"] = true
	elif int(ctx["timer_ms"]) > 0 and Time.get_ticks_msec() >= int(ctx["deadline_ms"]):
		ctx["stopped"] = true
	if bool(ctx["stopped"]):
		return 0
	var side := state.side_to_move
	# -- Последний рубеж (13.5 п.9 часть 1): белые ходят, счётчик остался, король
	# под шахом и легальных ходов нет -> снять атакующих. Дешёвый гейт до скана.
	var legal: Array[Move] = []
	var legal_set := false
	var ls_fired := false
	var ls_snap: Dictionary = {}
	if side == C.WHITE and AbilitySystem.is_counter_available(state, C.WHITE, &"king_last_stand"):
		var wk_sq := state.get_king_square(C.WHITE)
		if wk_sq != -1 and AttackMap.is_square_attacked(state, wk_sq, C.BLACK):
			var pseudo0 := MoveGenerator.generate_pseudo_moves(state)
			var legal0 := Rules._legal_moves_in_place(state, pseudo0)
			if legal0.is_empty():
				var attackers := AttackMap.attacking_pieces(state, wk_sq, C.BLACK)
				if not attackers.is_empty():
					ls_snap = _ls_snapshot(state, attackers)
					AbilitySystem.after_move(state, {
						"phase": &"outcome",
						"attackers": attackers,
						"king_square": wk_sq,
						"events": [],
					})
					ls_fired = true
					var pseudo1 := MoveGenerator.generate_pseudo_moves(state)
					legal = Rules._legal_moves_in_place(state, pseudo1)
					legal_set = true
				else:
					legal = legal0
					legal_set = true
			else:
				legal = legal0
				legal_set = true
	if not legal_set:
		var pseudo := MoveGenerator.generate_pseudo_moves(state)
		legal = Rules._legal_moves_in_place(state, pseudo)
	# -- Сигнатура/повторение (13.5 п.9 часть 2): инкремент до проверки исходов.
	var sig := state.position_signature()
	var rep_before := int(state.repetition_counts.get(sig, 0))
	state.repetition_counts[sig] = rep_before + 1
	# -- Терминалы: мат/пат (порядок _evaluate_outcome: мат/пат -> повторение -> лимит).
	if legal.is_empty():
		var opponent := C.BLACK if side == C.WHITE else C.WHITE
		var king_sq := state.get_king_square(side)
		var score: int
		if AttackMap.is_square_attacked(state, king_sq, opponent):
			# Мат: ходящий проигрывает: -100000 + ply (8.2).
			score = -MATE_BASE + state.ply
		else:
			# Пат: ничья = поражение белых (чёрным +100000 - ply).
			score = _black_win_score(state, side)
		_node_exit(state, sig, rep_before, ls_fired, ls_snap)
		return score
	if int(state.repetition_counts.get(sig, 0)) >= 3:
		var draw_score := _black_win_score(state, side)
		_node_exit(state, sig, rep_before, ls_fired, ls_snap)
		return draw_score
	if state.ply >= state.move_limit_plies:
		var limit_score := _black_win_score(state, side)
		_node_exit(state, sig, rep_before, ls_fired, ls_snap)
		return limit_score
	# -- Основной цикл (depth > 0) или quiescence (depth <= 0).
	if depth > 0:
		var moves := _order_moves(legal, state)
		var best := -INF_SCORE
		var child_q := int(ctx["quiescence"])
		for move in moves:
			var undo := _make(state, move, ctx)
			var score := -_node(state, depth - 1, child_q, -beta, -alpha, ctx)
			_undo(state, undo)
			if bool(ctx["stopped"]):
				break
			if score > best:
				best = score
			if best > alpha:
				alpha = best
			if alpha >= beta:
				break
		_node_exit(state, sig, rep_before, ls_fired, ls_snap)
		return best
	var stand := _side_score(state)
	if q_left <= 0:
		_node_exit(state, sig, rep_before, ls_fired, ls_snap)
		return stand
	var best := stand
	var caps := _quiescence_moves(legal, state)
	for move in caps:
		var undo := _make(state, move, ctx)
		var score := -_node(state, -1, q_left - 1, -beta, -alpha, ctx)
		_undo(state, undo)
		if bool(ctx["stopped"]):
			break
		if score > best:
			best = score
		if best > alpha:
			alpha = best
		if alpha >= beta:
			break
	_node_exit(state, sig, rep_before, ls_fired, ls_snap)
	return best


## Выход из узла: точный откат сигнатуры и «Последнего рубежа» (в обратном
## порядке входа: сначала сигнатура, затем снятие фигур/прав/ep/счётчика).
static func _node_exit(state: GameState, sig: String, rep_before: int, ls_fired: bool, ls_snap: Dictionary) -> void:
	if rep_before == 0:
		state.repetition_counts.erase(sig)
	else:
		state.repetition_counts[sig] = rep_before
	if ls_fired:
		var removed: Array = ls_snap["removed"]
		for pair in removed:
			state.board[int(pair[1])] = int(pair[0])
			state.pieces[int(pair[0])].alive = true
		state.castling = int(ls_snap["castling"])
		state.ep_square = int(ls_snap["ep"])
		state.side_usage[C.WHITE] = ls_snap["side_usage"]


## Снимок для отката «Последнего рубежа»: снятые фигуры [uid, клетка], права,
## ep-клетка и счётчик стороны белых (триггер тратит king_last_stand).
static func _ls_snapshot(state: GameState, attackers: Array) -> Dictionary:
	var removed: Array = []
	for uid in attackers:
		var piece: PieceState = state.pieces[int(uid)]
		removed.append([int(uid), piece.square])
	return {
		"removed": removed,
		"castling": state.castling,
		"ep": state.ep_square,
		"side_usage": (state.side_usage.get(C.WHITE, {}) as Dictionary).duplicate(true),
	}


## Оценка с точки зрения стороны хода (eval — с точки зрения чёрных, 8.2).
static func _side_score(state: GameState) -> int:
	var eval_black := Evaluator.evaluate(state)
	return eval_black if state.side_to_move == C.BLACK else -eval_black


## Ничья/победа чёрных: +100000 - ply для чёрных (8.2: любая ничья — поражение
## белых); с точки зрения стороны хода — со знаком стороны.
static func _black_win_score(state: GameState, side: int) -> int:
	return (MATE_BASE - state.ply) if side == C.BLACK else (state.ply - MATE_BASE)


## ---------------------------------------------------------------------------
## Применение/откат хода (триггеры «Феникса»)
## ---------------------------------------------------------------------------

## Применение хода в поиске: Rules._apply_in_place + триггеры «Феникса»
## (capture -> arm, start -> возврат). Последний рубеж/сигнатура/терминалы —
## на входе _node (зеркало конвейера). Возвращает точную запись отката.
static func _make(state: GameState, move: Move, ctx: Dictionary) -> Dictionary:
	var undo := Rules._apply_in_place(state, move)
	var captured_uid: int = int(undo["captured_uid"])
	if captured_uid != -1:
		var captured: PieceState = state.pieces[captured_uid]
		# Феникс arm: взят белый ферзь и счётчик стороны остался (строго).
		if captured.type == C.TYPE_QUEEN and captured.color == C.WHITE \
				and AbilitySystem.is_counter_available(state, C.WHITE, &"queen_phoenix"):
			undo["ph_armed"] = true
			undo["ph_side_usage"] = (state.side_usage.get(C.WHITE, {}) as Dictionary).duplicate(true)
			undo["ph_pending_before"] = state.phoenix_pending
			undo["ph_queen_uid_before"] = state.phoenix_queen_uid
			AbilitySystem.after_move(state, {
				"phase": &"capture",
				"captured_uid": captured_uid,
				"events": [],
			})
			# Возврат (start): инвариант — на входе узла phoenix_pending == false,
			# поэтому возврат возможен только из только что взятого ферзя.
			if state.phoenix_pending:
				var queen: PieceState = state.pieces[captured_uid]
				undo["ph2_queen_uid"] = captured_uid
				undo["ph2_square_before"] = queen.square
				AbilitySystem.after_move(state, {"phase": &"start", "events": []})
				if queen.alive:
					undo["ph2_resurrected"] = true
					undo["ph2_square"] = queen.square
				else:
					undo["ph2_resurrected"] = false
	return undo


## Точный откат _make (порядок обратен: возврат, arm, базовый ход).
static func _undo(state: GameState, undo: Dictionary) -> void:
	if undo.has("ph2_queen_uid"):
		var queen: PieceState = state.pieces[int(undo["ph2_queen_uid"])]
		if bool(undo.get("ph2_resurrected", false)):
			state.board[int(undo["ph2_square"])] = -1
			queen.alive = false
			queen.square = int(undo["ph2_square_before"])
		state.phoenix_pending = bool(undo["ph_pending_before"])
		state.phoenix_queen_uid = int(undo["ph_queen_uid_before"])
	if undo.has("ph_armed"):
		state.side_usage[C.WHITE] = undo["ph_side_usage"]
	Rules._undo_in_place(state, undo)


## ---------------------------------------------------------------------------
## Упорядочивание и выбор
## ---------------------------------------------------------------------------

## Упорядочивание ходов (8.3 п.2): взятия по MVV-LVA (включая превращения и
## спецходы-взятия), затем не-взятия-превращения, затем спокойные по PST-выгоде
## (to - from). Детект шахов ПРОПУЩЕН — эвристика производительности (порядок не
## влияет на легальность/детерминизм). Полный порядок (score, from, to, ability,
## promotion) — без нестабильной сортировки (16.5).
static func _order_moves(moves: Array, state: GameState) -> Array:
	var scored: Array = []
	for move in moves:
		scored.append([_move_order_score(move, state), move])
	scored.sort_custom(func(a: Array, b: Array) -> bool:
		if int(a[0]) != int(b[0]):
			return int(a[0]) > int(b[0])
		var ma: Move = a[1]
		var mb: Move = b[1]
		if ma.from != mb.from:
			return ma.from < mb.from
		if ma.to != mb.to:
			return ma.to < mb.to
		if str(ma.ability_id) != str(mb.ability_id):
			return str(ma.ability_id) < str(mb.ability_id)
		return str(ma.promotion) < str(mb.promotion)
	)
	var result: Array = []
	for entry in scored:
		result.append(entry[1])
	return result


## Ходы quiescence: взятия + превращения (8.3 п.4), упорядочены как основные.
static func _quiescence_moves(legal: Array, state: GameState) -> Array:
	var result: Array = []
	for move in legal:
		if bool(move.flags.get("capture", false)) or move.promotion != &"":
			result.append(move)
	return _order_moves(result, state)


## Корневой порядок: эвристика + лучший ход предыдущей итерации первым (8.3 п.2).
static func _order_root(legal_root: Array, state: GameState, prev_best: Move) -> Array:
	var ordered := _order_moves(legal_root, state)
	if prev_best != null:
		for i in range(ordered.size()):
			var m: Move = ordered[i]
			if _same_move(m, prev_best):
				if i != 0:
					ordered.remove_at(i)
					ordered.insert(0, m)
				break
	return ordered


## Оценка порядка хода: взятия MVV-LVA (+бонус превращения) > превращения >
## спокойные по PST-выгоде. Значения разнесены по разрядам (1e6 / 5e5 / PST).
static func _move_order_score(move: Move, state: GameState) -> int:
	var is_capture := bool(move.flags.get("capture", false))
	var is_promotion := move.promotion != &""
	if is_capture:
		var victim_value := 100
		var victim_uid: int = state.board[move.to]
		if not bool(move.flags.get("en_passant", false)) and victim_uid != -1:
			var victim: PieceState = state.pieces[victim_uid]
			victim_value = int(Evaluator.MATERIAL.get(victim.type, 0))
		var attacker: PieceState = state.pieces[move.piece_uid]
		var attacker_value := int(Evaluator.MATERIAL.get(attacker.type, 0))
		var score := 1000000 + victim_value * 10 - attacker_value
		if is_promotion:
			score += int(Evaluator.MATERIAL.get(move.promotion, 0)) - 100
		return score
	if is_promotion:
		return 500000 + int(Evaluator.MATERIAL.get(move.promotion, 0))
	var piece: PieceState = state.pieces[move.piece_uid]
	return Evaluator.pst_value(piece.type, piece.color, move.to) - Evaluator.pst_value(piece.type, piece.color, move.from)


## Выбор хода (7.2): лучший; при margin > 0 — случайный из ходов в пределах
## margin от лучшего (RNG от корня — детерминизм). Возвращает индекс.
static func _select_index(moves: Array, scores: Array, margin: int, ctx: Dictionary) -> int:
	var best_i := 0
	for i in range(1, scores.size()):
		if int(scores[i]) > int(scores[best_i]):
			best_i = i
	if margin <= 0:
		return best_i
	var best_score := int(scores[best_i])
	var candidates: Array = []
	for i in range(scores.size()):
		if int(scores[i]) >= best_score - margin:
			candidates.append(i)
	if candidates.size() <= 1:
		return best_i
	var rng: RandomNumberGenerator = ctx["rng"]
	return int(candidates[rng.randi_range(0, candidates.size() - 1)])


## Сид RNG поиска (M4): hash(seed, encounter_id, stage_index, ply) — детерминирован,
## не зависит от глобального randi(). encounter_id — ответственность вызывающего (M5).
static func _root_rng_seed(rng_seed: int, limits: Dictionary, state: GameState) -> int:
	var encounter_id := str(limits.get("encounter_id", ""))
	return hash("%d|%s|%d|%d" % [rng_seed, encounter_id, state.stage_index, state.ply])


## Равенство ходов (валидация 8.1): from, to, uid, promotion, ability_id.
static func _same_move(a: Move, b: Move) -> bool:
	return a.from == b.from and a.to == b.to and a.piece_uid == b.piece_uid \
			and a.promotion == b.promotion and a.ability_id == b.ability_id
