# presentation/battle_controller.gd
# BattleController — конечный автомат боя (SPECIFICATION.md, 13.7; задача M6C).
# Цепочка: BRIEFING -> WAITING_INPUT -> ANIMATING_PLAYER_MOVE -> CHECKING_ACHIEVEMENTS
#   -> SHOWING_UNLOCK -> RESOLVING_DRAFTS -> AI_THINKING -> ANIMATING_AI_MOVE
#   -> CHECKING_ACHIEVEMENTS -> SHOWING_UNLOCK -> RESOLVING_DRAFTS
#   -> CHECKING_OUTCOME -> PHASE_TRANSITION / FINISHED.
# CHECKING_ACHIEVEMENTS/SHOWING_UNLOCK пропускаются, если новых подвигов нет;
# RESOLVING_DRAFTS — если очередь черновиков пуста. Ввод по доске разрешён
# только в WAITING_INPUT (сцена включает BoardInputController по state_changed).
#
# ЛОГИКА ЗДЕСЬ (16.4): состояние боя живёт в BattleController/GameState, НЕ в
# сценах/автозагрузках. Сцена (battle.gd) — представление: подписывается на
# сигналы (move_applied/unlock_shown/draft_ready/...), проигрывает события,
# показывает оверлеи и вызывает методы контроллера (submit_move,
# move_animation_done, unlock_closed, draft_chosen, phase_done, set_paused).
#
# Порядок завершения стадии реплицирует EncounterRunner.finish_stage (5.5/13.8),
# НО черновики разрешаются по одному с темпом UI (finish_stage — синхронно,
# остаётся для RunSimulator/тестов): XP -> encounter_won evaluate -> drain ->
# UnlockOverlay (FIFO) -> DraftOverlay (карточки ФОРМИРУЮТСЯ В МОМЕНТ ПОКАЗА:
# свежий get_unlocked_for_hero, сид draft_seed(run, node, stage, counter,
# unlocked); draft_counter++ на каждый черновик, включая пропуск) ->
# complete_node/FINISHED. После каждого выбора черновика — Rules.refresh_outcome
# (нюанс RunSimulator: черновик меняет карту атак/исход).
class_name BattleController
extends Node

const C := preload("res://core/rules/constants.gd")

## Состояния FSM (13.7; порядок — как в цепочке перехода).
enum State {
	BRIEFING,
	WAITING_INPUT,
	ANIMATING_PLAYER_MOVE,
	CHECKING_ACHIEVEMENTS,
	SHOWING_UNLOCK,
	RESOLVING_DRAFTS,
	AI_THINKING,
	ANIMATING_AI_MOVE,
	CHECKING_OUTCOME,
	PHASE_TRANSITION,
	FINISHED,
}

# --- Сигналы сцене (представление) ---

## Смена состояния (HUD/сцена реагируют: индикатор хода, блокировка ввода).
signal state_changed(state: State)
## Ход применён (move/events; is_player — ход белых). Сцена проигрывает события
## (звук/рендер) и вызывает move_animation_done().
signal move_applied(move: Move, events: Array, is_player: bool)
## Показано одно уведомление об открытии (FIFO; 11.7). Сцена — UnlockOverlay.
signal unlock_shown(notification: Dictionary)
## Очередь уведомлений закрыта (продолжение конвейера).
signal unlock_queue_done
## Готов черновик (payload: hero/level/cards/new_ids/index/total; 11.5).
signal draft_ready(payload: Dictionary)
## Очередь черновиков разрешена (продолжение конвейера).
signal draft_queue_done
## Черновик разрешён (pick_result DraftService.resolve_pick) — обновление HUD.
signal draft_resolved(pick_result: Dictionary)
## Переход между фазами босса: stage_index обновлён, stage prepared (9.1).
signal phase_transition_ready(next_stage_index: int)
## Бой завершён: payload {outcome: won/boss_won/lost, xp_events, unlocks}.
signal battle_finished(payload: Dictionary)
## Пауза переключена (ортогональный оверлей; ввод/AI-результат удерживается).
signal paused_changed(paused: bool)

## Внутренний: анимация хода показана (метод move_animation_done() из сцены —
## точка продолжения конвейера после ANIMATING_*).
signal animation_done

var state: State = State.BRIEFING
## Текущая стадия (GameState) — источник для BoardView/ввода.
var stage: GameState = null
## Забег и драйвер боя (prepare/finish/restore через EncounterRunner).
var run_state: RunState = null
var encounter_runner: EncounterRunner = null
var encounter_id := StringName()
var stage_index := 0
## Данные встречи (phases/enemy_upgrades/ai_profile/tier/xp_bonus).
var encounter: Dictionary = {}

## Пауза (ортогональный оверлей 13.7): ввод по доске выключен сценой; AIService
## продолжает поиск (свой _process), результат удерживается в _pending_ai_result.
var paused := false

var _content: Dictionary = {}
var _draft_service := DraftService.new()
var _ai_service: AIService = null
## Очередь уведомлений (SHOWING_UNLOCK) и черновиков (RESOLVING_DRAFTS).
var _unlock_queue: Array = []
var _draft_queue_total := 0
## Результат AI, пришедший на паузе (не теряем: 13.7 «пауза ортогональна»).
var _pending_ai_result: Dictionary = {}
## Данные победы для BattleResult (итог встречи).
var _last_xp_events: Array = []
var _last_unlocks: Array = []


func _init(content: Dictionary = {}) -> void:
	_content = content
	if not _content.is_empty():
		_draft_service.set_content(_content)
	_ai_service = AIService.new()


func _ready() -> void:
	add_child(_ai_service)
	_ai_service.move_ready.connect(_on_ai_move_ready)


## Выход из дерева (смена сцены): отменить поиск AI — рабочий поток не должен
## достраивать hopeless-задачу (8.4: cancel — лучший ход последнего уровня).
func _exit_tree() -> void:
	if _ai_service != null:
		_ai_service.cancel()


## Чистая функция (unit-тест): контекст подвига "encounter_won" (13.8;
## реплика EncounterRunner.finish_stage): encounter_id/tier/white_losses/
## promoted_to_queen; для босса на ФИНАЛЬНОЙ стадии — вложенный boss-контекст
## (white_piece_counts позиции финала + queen_captured_count).
static func build_encounter_context(run_state: RunState, encounter_data: Dictionary, final_stage: GameState) -> Dictionary:
	var ctx := {
		"encounter_id": str(run_state.encounter_stats.encounter_id),
		"tier": str(encounter_data.get("tier", "regular")),
		"white_losses": run_state.encounter_stats.white_losses,
		"promoted_to_queen": run_state.encounter_stats.promoted_to_queen,
	}
	if str(encounter_data.get("tier", "")) == "boss":
		ctx["boss"] = {
			"white_piece_counts": EncounterRunner.white_piece_counts(final_stage),
			"queen_captured_count": run_state.run_stats.queen_captured_count,
		}
	return ctx


# ============================================================================
# Вход в бой / ход игрока
# ============================================================================

## Ход игрока от BoardInputController (сцена: move_requested -> resolve_move).
## Принимается только в WAITING_INPUT (и не на паузе).
func submit_move(move: Move) -> void:
	if move == null or state != State.WAITING_INPUT or paused:
		return
	_run_move_pipeline(move, true)


## Сцена вызывает после проигрывания событий хода (move_applied).
func move_animation_done() -> void:
	animation_done.emit()


# ============================================================================
# Конвейер хода (13.7): анимация -> подвиги -> открытия -> черновики -> исход
# ============================================================================

func _run_move_pipeline(move: Move, is_player: bool) -> void:
	enter_state(State.ANIMATING_PLAYER_MOVE if is_player else State.ANIMATING_AI_MOVE)
	var options := {"process_progression": true, "process_triggers": true, "record_repetition": true}
	var applied := Rules.apply_move(stage, move, options)
	stage = applied["state"]
	var events: Array = applied["events"]
	move_applied.emit(move, events, is_player)
	await animation_done
	# CHECKING_ACHIEVEMENTS: статистика забега/встречи + evaluate white_capture
	# (хуки EncounterRunner.after_move), затем FIFO-уведомления ProfileService.
	enter_state(State.CHECKING_ACHIEVEMENTS)
	encounter_runner.after_move(run_state, stage, events)
	var unlocks := ProfileService.drain_unlock_notifications()
	if not unlocks.is_empty():
		# SHOWING_UNLOCK (пропуск при пустой очереди — 13.7).
		enter_state(State.SHOWING_UNLOCK)
		_unlock_queue = unlocks
		_show_next_unlock()
		await unlock_queue_done
	# RESOLVING_DRAFTS (пропуск при пустой очереди — 13.7).
	if not stage.pending_drafts.is_empty():
		enter_state(State.RESOLVING_DRAFTS)
		_draft_queue_total = stage.pending_drafts.size()
		_show_next_draft()
		await draft_queue_done
	# CHECKING_OUTCOME: исход стадии или следующий шаг хода.
	enter_state(State.CHECKING_OUTCOME)
	if stage.status != C.STATUS_ONGOING:
		_handle_stage_outcome()
		return
	if is_player:
		_ai_think()
	else:
		enter_state(State.WAITING_INPUT)


# ============================================================================
# Уведомления об открытиях (UnlockOverlay; 11.7)
# ============================================================================

func _show_next_unlock() -> void:
	if _unlock_queue.is_empty():
		unlock_queue_done.emit()
		return
	unlock_shown.emit(_unlock_queue[0])


## Сцена: оверлей уведомления закрыт (кнопка/Enter/Space). FIFO — следующий.
func unlock_closed() -> void:
	if state != State.SHOWING_UNLOCK:
		return
	if not _unlock_queue.is_empty():
		_unlock_queue.remove_at(0)
	_show_next_unlock()


# ============================================================================
# Черновики (DraftOverlay; 11.5)
# ============================================================================

## Payload черновика: карточки ФОРМИРУЮТСЯ В МОМЕНТ ПОКАЗА (13.7): свежий
## ProfileService.get_unlocked_for_hero (без кэша) MINUS взятые в забеге;
## сид draft_seed(run, node_id, stage_index, draft_counter, unlocked).
func _build_draft_payload() -> Dictionary:
	var entry: Dictionary = stage.pending_drafts[0]
	var hero := StringName(str(entry.get("hero", "")))
	var level := int(entry.get("level", 1))
	var unlocked: Array = ProfileService.get_unlocked_for_hero(hero)
	var taken := DraftService.taken_for_hero(stage, hero)
	var candidates: Array = _draft_service.get_candidates(hero, unlocked, taken)
	var seed_value := DraftService.draft_seed(
		run_state.seed_value, run_state.current_node_id, stage.stage_index, run_state.draft_counter, unlocked)
	var cards: Array = DraftService.select_cards(candidates, seed_value)
	var new_ids: Array[StringName] = []
	for card: StringName in cards:
		if run_state.is_ability_new_in_run(card):
			new_ids.append(card)
	var remaining := stage.pending_drafts.size()
	return {
		"hero": hero,
		"level": level,
		"cards": cards,
		"new_ids": new_ids,
		"index": _draft_queue_total - remaining + 1,
		"total": _draft_queue_total,
	}


func _show_next_draft() -> void:
	if stage.pending_drafts.is_empty():
		draft_queue_done.emit()
		return
	draft_ready.emit(_build_draft_payload())


## Сцена: выбор в оверлее черновика (клик/клавиши 1-3); пусто — пропуск
## (0 кандидатов: «Все доступные способности уже изучены»).
func draft_chosen(ability_id: StringName) -> void:
	if state != State.RESOLVING_DRAFTS or stage.pending_drafts.is_empty():
		return
	var entry: Dictionary = stage.pending_drafts[0]
	var hero := StringName(str(entry.get("hero", "")))
	var pick_result: Dictionary = _draft_service.resolve_pick(stage, hero, ability_id, _content)
	run_state.draft_counter += 1
	encounter_runner._sync_heroes_from_state(run_state, stage)
	# Нюанс RunSimulator: черновик мог изменить карту атак (способность) —
	# пересчитываем исход стадии (мат/ничья от способностей).
	Rules.refresh_outcome(stage)
	draft_resolved.emit(pick_result)
	_show_next_draft()


# ============================================================================
# Ход AI (8.4; AI_THINKING)
# ============================================================================

## Запрос хода AI: профиль из встречи, сид = ai_seed_for(run.seed) (детерминизм
## RunSimulator; encounter/stage/ply Search смешивает через limits), overrides —
## ai_time_limit_ms фазы (иначе дефолт 1500 мс).
func _ai_think() -> void:
	enter_state(State.AI_THINKING)
	var profile_name := StringName(str(encounter.get("ai_profile", "regular")))
	var phase := _phase()
	var time_limit := int(phase.get("ai_time_limit_ms", 0))
	if time_limit <= 0:
		time_limit = AIProfiles.DEFAULT_TIME_LIMIT_MS
	var limits := {"time_limit_ms": time_limit, "encounter_id": str(encounter_id)}
	var ai_seed := int(run_state.battle_snapshot.get("ai_seed", EncounterRunner.ai_seed_for(run_state.seed_value)))
	_pending_ai_result = {}
	_ai_service.request_move(stage.clone(), profile_name, ai_seed, limits)


func _on_ai_move_ready(result: Dictionary) -> void:
	if state != State.AI_THINKING:
		return
	if paused:
		# Пауза ортогональна (13.7): результат НЕ теряем — применится на снятии.
		_pending_ai_result = result
		return
	_apply_ai_move(result)


func set_paused(value: bool) -> void:
	if paused == value:
		return
	paused = value
	paused_changed.emit(value)
	if not value and not _pending_ai_result.is_empty():
		var result := _pending_ai_result
		_pending_ai_result = {}
		_apply_ai_move(result)


func _apply_ai_move(result: Dictionary) -> void:
	var move: Move = result.get("move")
	if move == null:
		# Search без хода (аварийный таймер/нет ходов): fallback на первый
		# легальный (прецедент RunSimulator._choose_black_move).
		var legal := Rules.get_legal_moves(stage)
		if legal.is_empty():
			push_warning("BattleController: нет ходов при AI_THINKING (status=%d)" % int(stage.status))
			enter_state(State.WAITING_INPUT)
			return
		push_warning("BattleController: AI без хода — fallback на первый легальный")
		move = legal[0]
	_run_move_pipeline(move, false)


# ============================================================================
# Исходы стадии (5.5/9.1/13.8)
# ============================================================================

func _handle_stage_outcome() -> void:
	if stage.status == C.STATUS_WHITE_WON:
		_handle_victory()
	else:
		_handle_defeat()


## Победа белых: фазовая (XP -> черновики -> PHASE_TRANSITION) или финальная
## (XP -> encounter_won -> drain -> UnlockOverlay -> черновики -> FINISHED).
func _handle_victory() -> void:
	var phases: Array = encounter.get("phases", [])
	var is_final := stage_index >= phases.size() - 1
	var phase: Dictionary = phases[stage_index]
	# award_victory: xp_bonus встречи добавляется только при is_final_stage
	# (фаза 1 босса — без бонуса; 5.2/9.1).
	var xp_events: Array = []
	XpSystem.award_victory(stage, {
		"clear_xp": int(phase.get("clear_xp", XpSystem.DEFAULT_CLEAR_XP)),
		"xp_bonus": int(encounter.get("xp_bonus", 0)),
		"is_final_stage": is_final,
	}, xp_events)
	encounter_runner._sync_heroes_from_state(run_state, stage)
	_last_xp_events = xp_events
	if is_final:
		# Подвиг "encounter_won" (13.8): профиль сохранён сервисом сразу.
		ProfileService.evaluate_event(&"encounter_won", build_encounter_context(run_state, encounter, stage))
	var unlocks := ProfileService.drain_unlock_notifications()
	for notification_variant in unlocks:
		run_state.record_unlocks(notification_variant as Dictionary)
	_last_unlocks = unlocks
	if not unlocks.is_empty():
		enter_state(State.SHOWING_UNLOCK)
		_unlock_queue = unlocks
		_show_next_unlock()
		await unlock_queue_done
	if not stage.pending_drafts.is_empty():
		enter_state(State.RESOLVING_DRAFTS)
		_draft_queue_total = stage.pending_drafts.size()
		_show_next_draft()
		await draft_queue_done
	if is_final:
		_finish_encounter()
	else:
		_phase_transition()


## Финальная стадия: complete_node/снимок — ПОСЛЕ «Продолжить» (13.7 prompt:
## сохранение run.json на состояние карты выполняется там); здесь — FINISHED.
func _finish_encounter() -> void:
	enter_state(State.FINISHED)
	var is_boss := str(encounter.get("tier", "")) == "boss"
	battle_finished.emit({
		"outcome": "boss_won" if is_boss else "won",
		"xp_events": _last_xp_events,
		"unlocks": _last_unlocks,
	})


## «Продолжить» в BattleResult (победа): complete_node + очистка снимка +
## сохранение run.json на состояние карты (14.3). Босс: finished -> RunResult.
func finalize_encounter() -> void:
	if state != State.FINISHED:
		return
	run_state.complete_node(run_state.current_node_id)
	run_state.clear_battle_snapshot()
	SaveService.save_run(run_state)


## Поражение (мат белым ЛЮБАЯ ничья — 4.3): mark_finished + drain остатка
## уведомлений (в этот бою) + сохранение; RunResult читает run.json.
func _handle_defeat() -> void:
	run_state.mark_finished(RunState.RESULT_LOST)
	var unlocks := ProfileService.drain_unlock_notifications()
	for notification_variant in unlocks:
		run_state.record_unlocks(notification_variant as Dictionary)
	SaveService.save_run(run_state)
	enter_state(State.FINISHED)
	battle_finished.emit({
		"outcome": "lost",
		"xp_events": [],
		"unlocks": unlocks,
	})


## Переход к следующей фазе босса (9.1): prepare_stage (usage/лимиты новые,
## герои с XP/способностями) + снимок начала фазы + сохранение run.json.
func _phase_transition() -> void:
	enter_state(State.PHASE_TRANSITION)
	stage_index += 1
	stage = encounter_runner.prepare_stage(run_state, str(encounter_id), stage_index, _content, run_state.encounter_stats)
	SaveService.save_run(run_state)
	phase_transition_ready.emit(stage_index)


## Сцена: интро фазы показано — бой продолжается.
func phase_done() -> void:
	if state != State.PHASE_TRANSITION:
		return
	enter_state(State.WAITING_INPUT)


# ============================================================================
# Debug (14.4; вызывается сценой только в OS.is_debug_build())
# ============================================================================

## F5: +amount XP всем героям; черновики — через обычный механизм очередей
## (сцена остаётся в WAITING_INPUT: без AI-хода).
func debug_add_xp(amount: int = 10) -> void:
	if state != State.WAITING_INPUT:
		return
	var events: Array = []
	for hero: StringName in XpSystem.HERO_ORDER:
		XpSystem.add_xp(stage, hero, amount, events)
	encounter_runner._sync_heroes_from_state(run_state, stage)
	SaveService.save_run(run_state)
	if stage.pending_drafts.is_empty():
		return
	_draft_queue_total = stage.pending_drafts.size()
	enter_state(State.RESOLVING_DRAFTS)
	_show_next_draft()
	await draft_queue_done
	if state == State.RESOLVING_DRAFTS:
		enter_state(State.WAITING_INPUT)


## F6: пропустить бой — принудительная победа белых и полный конвейер исхода.
func debug_force_victory() -> void:
	if state == State.FINISHED or state == State.BRIEFING:
		return
	if _ai_service.is_busy():
		_ai_service.cancel()
	_pending_ai_result = {}
	stage.status = C.STATUS_WHITE_WON
	stage.end_reason = C.END_REASON_CHECKMATE
	enter_state(State.CHECKING_OUTCOME)
	_handle_stage_outcome()


# ============================================================================
# Внутреннее
# ============================================================================

## Переход состояния + уведомление сцены.
func enter_state(next: State) -> void:
	state = next
	state_changed.emit(next)


func _phase() -> Dictionary:
	var phases: Array = encounter.get("phases", [])
	if stage_index < phases.size():
		return phases[stage_index]
	return {}