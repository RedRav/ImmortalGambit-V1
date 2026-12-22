# Журнал разработки «Гамбит Бессмертных»

Обновляется после каждого принятого этапа (Qwen пишет запись, человек проверяет). Файл прикладывается к контексту Qwen на каждом этапе.

## Текущее состояние

- **Следующий этап:** M1 — «Базовые шахматы» (`prompts/M1_chess_core.md`) — после приёмки M0.
- **Принято этапов:** 0 (M0 реализован 2026-12-22, ожидает приёмки).
- **Последний зелёный прогон тестов:** 2026-12-22 — `4 passed, 0 failed`
  (`godot --headless --path . --script res://tests/run_tests.gd`, exit 0).

## Этапы

| Этап | Файл задачи | Статус | Коммит | Кратко |
|---|---|---|---|---|
| M0 | `prompts/M0_skeleton.md` | реализован, ожидает приёмки | — | Каркас: project.godot, autoload-заглушки, константы, тест-раннер, check-скрипты, README/CREDITS |
| M1 | `prompts/M1_chess_core.md` | не начат | — | — |
| M2 | `prompts/M2_abilities.md` | не начат | — | — |
| M3A | `prompts/M3A_data_and_meta.md` | не начат | — | — |
| M3B | `prompts/M3B_progression_encounters.md` | не начат | — | — |
| M4 | `prompts/M4_ai.md` | не начат | — | — |
| M5 | `prompts/M5_run_layer.md` | не начат | — | — |
| M6A | `prompts/M6A_ui_shell.md` | не начат | — | — |
| M6B | `prompts/M6B_ui_map_battle.md` | не начат | — | — |
| M6C | `prompts/M6C_ui_overlays_results.md` | не начат | — | — |
| M7 | `prompts/M7_juice_sound.md` | не начат | — | — |
| M8 | `prompts/M8_stabilization.md` | не начат | — | — |

## Контракты данных и API

**M0 (каркас):**

- Запуск тестов: `godot --headless --path . --script res://tests/run_tests.gd`
  (фильтр: `-- --filter=<подстрока>`; exit code 0/1; сводка `X passed, Y failed`).
  Скрипты проверки: `tools/check.ps1`, `tools/check.sh` (учитывают `$env:GODOT`).
- Тесты: `tests/test_*.gd`, `extends "res://tests/assertions.gd"` (базовый класс
  без `class_name`, чтобы headless-запуск работал до первого импорта проекта).
  Хелперы: `assert_true/assert_false/assert_eq/assert_ne/assert_has/assert_null/assert_not_null/fail`.
- `core/rules/constants.gd` (preload, без `class_name`): `WHITE=0`, `BLACK=1`;
  `TYPE_KING/QUEEN/ROOK/BISHOP/KNIGHT/PAWN` (StringName); `BOARD_SIZE=64`, `EMPTY=-1`;
  маска рокировки `CASTLE_WHITE_KING/QUEEN`, `CASTLE_BLACK_KING/QUEEN`, `CASTLE_ALL=15`;
  `square(file, rank)` (a1=0…h8=63), `file_of(sq)`, `rank_of(sq)`.
- Автозагрузки (порядок): `App → Settings → ContentDB → AudioService → SaveService → ProfileService → EventBus`
  (пока заглушки `extends Node`).
- `project.godot`: Godot 4.8, окно 1280×720, stretch `canvas_items`/`keep`,
  фильтр текстур Nearest, главная сцена `scenes/boot.tscn` (заглушка с Label).

(Далее заполняется по мере реализации: публичные API `Rules`, события ядра, реестр способностей, схемы данных, API `ProfileService`/`DraftService`/`RunState`/`SaveService`, формат `battle_snapshot`.)

## Открытые вопросы к человеку

(Спорные места, найденные Qwen; решения переносятся в `docs/DECISIONS.md` и при необходимости в `SPECIFICATION.md`.)

## Журнал

(Записи добавляются сверху вниз по этапам: дата, этап, что сделано, как проверено, что дальше.)

### 2026-12-22 — M0 «Каркас проекта» (реализовано, ожидает приёмки)

- **Что сделано:** `project.godot` (Godot 4.8, 1280×720, `canvas_items`/`keep`,
  Nearest, autoload-заглушки в порядке App → Settings → ContentDB → AudioService →
  SaveService → ProfileService → EventBus, главная сцена `scenes/boot.tscn`);
  `core/rules/constants.gd` (цвета, типы фигур, коды клеток 0=a1…63=h8, маска
  рокировки, `square/file_of/rank_of`); headless-раннер `tests/run_tests.gd`
  (автопоиск `test_*.gd`, `--filter`, PASS/FAIL, сводка, exit 0/1) и базовый класс
  `tests/assertions.gd`; `tests/test_constants.gd` (4 теста); `tools/check.ps1`,
  `tools/check.sh`; `README.md`, `CREDITS.md`; `.gitkeep` в пустых папках из 13.2;
  запись в PROGRESS.md. `.gitignore` уже содержал все требуемые записи — не менялся.
- **Как проверено (Godot 4.8.stable.mono):**
  - `godot --headless --path . --script res://tests/run_tests.gd` → `4 passed, 0 failed`, exit 0;
  - намеренно сломанный assert → `[FAIL] … assert_eq: expected 42, got 0`, `3 passed, 1 failed`, exit 1 (после этого возвращён обратно);
  - `-- --filter=constants` → только тесты констант; `--filter=nonexistent` → предупреждение, exit 0;
  - `godot --headless --path . --quit` → без ошибок (boot-сцена и автозагрузки грузятся), exit 0;
  - `tools/check.ps1` (при `$env:GODOT = D:\Godot\bin\godot.cmd`) → exit 0.
- **Принятые решения:** без `class_name` в M0-файлах (путь-based `extends`/`preload` —
  headless-тесты работают до первого импорта проекта); строки раннера/тестов на английском
  (правило «без русского в .gd вне комментариев/логов»); «нет тестов по фильтру» — exit 0
  с предупреждением (не провал); `.gitignore` оставлен как есть.
- **Что дальше:** M1 — базовые шахматы (`prompts/M1_chess_core.md`).

