# presentation/battle_controller.gd
# BattleController — каркас конечного автомата боя (SPECIFICATION.md, 13.7;
# задача M6B). States перечислены ПОЛНОСТЬЮ (13.7); поведение — M6C:
#   BRIEFING -> WAITING_INPUT -> ANIMATING_PLAYER_MOVE -> CHECKING_ACHIEVEMENTS
#   -> SHOWING_UNLOCK -> RESOLVING_DRAFTS -> AI_THINKING -> ANIMATING_AI_MOVE
#   -> CHECKING_ACHIEVEMENTS -> SHOWING_UNLOCK -> RESOLVING_DRAFTS
#   -> CHECKING_OUTCOME -> PHASE_TRANSITION / FINISHED.
# CHECKING_ACHIEVEMENTS/SHOWING_UNLOCK пропускаются, если новых подвигов нет;
# RESOLVING_DRAFTS — если очередь черновиков пуста. Ввод по доске разрешён
# только в WAITING_INPUT (BoardInputController.set_input_enabled).
#
# ЛОГИКА ЗДЕСЬ (16.4): состояние боя живёт в BattleController/GameState, НЕ в
# сценах/автозагрузках. M6B: только сцены-заготовки и связка сигналов ввода;
# M6C: apply_move -> события -> анимации -> ProfileService -> черновики -> AI
# -> EncounterRunner (finish_stage/resolve_pending_drafts) -> PHASE_TRANSITION.
class_name BattleController
extends Node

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

## Смена состояния (HUD/сцена реагируют: индикатор хода, блокировка ввода).
signal state_changed(state: State)

var state: State = State.BRIEFING
## Текущая стадия (GameState) — источник для BoardView/ввода.
var stage: GameState = null
## Забег и драйвер боя (M6C: prepare/finish/restore через EncounterRunner).
var run_state: RunState = null
var encounter_runner: EncounterRunner = null
var encounter_id := StringName()
var stage_index := 0
## Очередь новых подвигов/способностей (M6C: ProfileService.drain_unlock_notifications).
var pending_unlocks: Array = []


## Переход состояния + уведомление сцены. M6C: здесь — ветвление по
## next (пропуски CHECKING/SHOWING/RESOLVING, запуск AI/итогов).
func enter_state(next: State) -> void:
	state = next
	state_changed.emit(next)


## Ход игрока от BoardInputController (сигнал move_requested). M6C:
## (1) Rules.apply_move(stage, move), (2) анимация событий, (3) after_move +
## ProfileService.evaluate_event, (4) unlock-очередь, (5) черновики, (6) AI/итог.
func on_move_requested(_from: int, _to: int, _ability_id: StringName, _promotion: StringName) -> void:
	pass  # TODO(M6C): конвейер 13.7/13.8


## Методы-заготовки переходов M6C (сигнатуры зафиксированы — M6B не меняет их).
func _play_move_events(_events: Array) -> void:
	pass  # TODO(M6C): анимации событий apply_move (13.5).


func _check_achievements() -> void:
	pass  # TODO(M6C): ProfileService.evaluate_event по событиям хода.


func _show_unlocks() -> void:
	pass  # TODO(M6C): UnlockOverlay по очереди (11.7); пропуск при пустой очереди.


func _resolve_drafts() -> void:
	pass  # TODO(M6C): EncounterRunner.resolve_pending_drafts (11.5); пропуск при пустой очереди.


func _ai_think() -> void:
	pass  # TODO(M6C): AIService.find_best_move (AI_THINKING; таймер 1500 мс — 7.2).


func _animate_ai_move(_move: Move) -> void:
	pass  # TODO(M6C): та же анимация, что и у хода игрока.


func _check_outcome() -> void:
	pass  # TODO(M6C): status/end_reason стадии -> PHASE_TRANSITION или FINISHED.


func _phase_transition() -> void:
	pass  # TODO(M6C): следующая фаза босса (prepare_stage со stage_index+1) либо итог.


func _finish() -> void:
	pass  # TODO(M6C): EncounterRunner.finish_stage (5.5/13.8) -> экран итогов.