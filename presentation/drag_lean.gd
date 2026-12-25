# presentation/drag_lean.gd
# DragLean — чистые формулы наклона фигуры при перетаскивании
# (SPECIFICATION.md, 12.4; задача M6B). Статические функции — предмет
# юнит-тестов (test_ui_smoke); состояние (v_smooth) хранит контроллер ввода.
#
# Формулы (12.4):
#   v_smooth = lerp(v_smooth, v, 1 - exp(-dt / 0.05))
#   offset   = clamp(v_smooth * 0.035, 8.0) px (по осям)
#   rotation = clamp(v_smooth.x * 0.00035, 0.10) рад (≈ ±5,7°)
#   reduce_motion -> offset и rotation = 0 (11.6).
class_name DragLean
extends RefCounted

const SMOOTH_TAU := 0.05
const OFFSET_PER_PX := 0.035
const OFFSET_MAX := 8.0
const ROT_PER_PX := 0.00035
const ROT_MAX := 0.10


## Экспоненциальное сглаживание скорости курсора (12.4).
static func smooth_velocity(v_smooth: Vector2, v: Vector2, dt: float) -> Vector2:
	var alpha := 1.0 - exp(-dt / SMOOTH_TAU)
	return v_smooth.lerp(v, alpha)


## Смещение спрайта относительно точки захвата: clamp(v_smooth * 0.035, 8.0).
static func offset_for(v_smooth: Vector2) -> Vector2:
	return Vector2(
		clampf(v_smooth.x * OFFSET_PER_PX, -OFFSET_MAX, OFFSET_MAX),
		clampf(v_smooth.y * OFFSET_PER_PX, -OFFSET_MAX, OFFSET_MAX))


## Наклон: clamp(v_smooth.x * 0.00035, 0.10) рад.
static func rotation_for(v_smooth: Vector2) -> float:
	return clampf(v_smooth.x * ROT_PER_PX, -ROT_MAX, ROT_MAX)


## Итог кадра с учётом reduce_motion (11.6: наклон до 0).
static func frame_values(v_smooth: Vector2, reduce_motion: bool) -> Dictionary:
	if reduce_motion:
		return {"offset": Vector2.ZERO, "rotation": 0.0}
	return {"offset": offset_for(v_smooth), "rotation": rotation_for(v_smooth)}