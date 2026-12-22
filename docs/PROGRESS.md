# Журнал разработки «Гамбит Бессмертных»

Обновляется после каждого принятого этапа (Qwen пишет запись, человек проверяет). Файл прикладывается к контексту Qwen на каждом этапе.

## Текущее состояние

- **Следующий этап:** M2 — «Способности» (`prompts/M2_abilities.md`).
- **Принято этапов:** 2 (M0 — 2026-12-22, коммит `34910dd`; M1 — 2026-12-22, коммит `0fc3196`).
- **Последний зелёный прогон тестов:** 2026-12-22 — `29 passed, 0 failed`
  (`godot --headless --path . --script res://tests/run_tests.gd`, exit 0;
  с `-- --full` — тоже `29 passed, 0 failed`, включая perft глубины 4).

## Этапы

| Этап | Файл задачи | Статус | Коммит | Кратко |
|---|---|---|---|---|
| M0 | `prompts/M0_skeleton.md` | принят | `34910dd` | Каркас: project.godot, autoload-заглушки, константы, тест-раннер, check-скрипты, README/CREDITS |
| M1 | `prompts/M1_chess_core.md` | принят | `0fc3196` | Ядро правил: состояние, генерация/применение ходов, FEN, perft, 25 тестов |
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

**M1 (ядро правил, `core/rules/`):**

- **Важно:** файлы M1 используют `class_name` (GameState, Move, PieceState, Pattern,
  AttackMap, MoveGenerator, Rules, GameEvents). После свежего клонирования перед
  headless-тестами нужен импорт проекта: `godot --headless --path . --import`
  (иначе кэш глобальных классов пуст и тесты не компилируются).
- `Rules` (статический API, 13.3): `get_legal_moves(state) -> Array[Move]`
  (детерминированная сортировка from/to/ability/promotion, state не мутируется);
  `apply_move(state, move, options) -> {"state": GameState, "events": Array}`
  (входной state не мутируется; невалидный ход — push_error и возврат исходного
  state с пустыми событиями); `perft(state, depth) -> int`.
  `options`: `process_progression` (true), `process_triggers` (true),
  `record_repetition` (true) — в M1 прогрессия/триггеры заглушки (M2–M3).
- `GameState`: `from_standard()/from_fen()/to_fen()/clone()/to_dict()/from_dict()/
  position_signature()/get_king_square(color)`. Поля: `board[64]` (uid или -1),
  `pieces {uid: PieceState}` (мёртвые фигуры остаются до конца стадии — нужно M2),
  `side_to_move`, `castling` (маска), `ep_square`, `ply`, `move_limit_plies`,
  `repetition_counts`, `usage`/`side_usage` (остатки способностей), `heroes`,
  `pending_drafts`, `phoenix_pending`, `stage_index`, `status`, `winner`,
  `end_reason`, `last_move`, `next_uid`. FEN: 4–6 полей, валидация расстановки/
  сторон/прав/ep/королей; halfmove/fullmove не хранятся (to_fen экспортирует 0 и ply).
- `Move`: `from/to/piece_uid/promotion/ability_id/flags` + `to_dict/from_dict/sort_key`.
  Флаги: `capture`, `double_step`, `en_passant`, `castle_side` ("K"/"Q"), `promotion`.
- `PieceState`: `uid/color/type/square/alive/abilities/usage` + `clone/to_dict/from_dict`.
- `Pattern`: `Kind.LEAPER/SLIDER/SWAP/REFORM` (SWAP/REFORM — заготовки M2);
  кодирование смещений `enc = ((df + 4) << 3) | (dr + 4)`, декодирование `df_of/dr_of`;
  `knight()/king()/rook()/bishop()/queen()`; геометрия пешки (константы).
  Поля шаблона: `max_range`, `ignore_blockers`, `targets_empty_only`, `can_capture`
  (ignore_blockers/targets_empty_only — под способности M2).
- `AttackMap.is_square_attacked(state, square, by_color)` — псевдо-атаки всех фигур
  цвета (иммунитеты атаку НЕ убирают, 13.4); место для атак способностей — TODO(M2)
  (`AbilitySystem.get_extra_attacks`, например pawn_bayonet).
- `GameEvents`: MOVE_APPLIED, PIECE_CAPTURED, CHECK, CASTLED, PROMOTED, EN_PASSANT,
  STAGE_WON, STALEMATE, REPETITION_DRAW, MOVE_LIMIT_REACHED (строковые константы).
- `constants.gd` (расширен): `STATUS_ONGOING/STATUS_WHITE_WON/STATUS_BLACK_WON`,
  `END_REASON_NONE/CHECKMATE/STALEMATE/REPETITION/MOVE_LIMIT`, `CASTLE_NONE`.
  Исходы (13.3/13.5): повторение ≥3 → мат → пат → лимит полуходов; ничья/пат/
  повторение/лимит = STATUS_BLACK_WON; мат на 100-м полуходе важнее лимита.
- Тесты: `tests/test_chess_rules.gd` (21 тест), `tests/test_chess_perft.gd`
  (перф из начальной позиции и Kiwipete + позиции 3–5, глубина 1–3 обязательна,
  глубина 4 — под флагом `--full` у раннера: `-- --full`).
  Внутренний путь `Rules._apply_in_place/_undo_in_place` (make/unmake) — для perft
  и фильтрации легальности; публичный apply_move вызывает его на клоне.

(Далее заполняется по мере реализации: реестр способностей, схемы данных, API `ProfileService`/`DraftService`/`RunState`/`SaveService`, формат `battle_snapshot`.)

## Открытые вопросы к человеку

(Спорные места, найденные Qwen; решения переносятся в `docs/DECISIONS.md` и при необходимости в `SPECIFICATION.md`.)

## Журнал

(Записи добавляются сверху вниз по этапам: дата, этап, что сделано, как проверено, что дальше.)

### 2026-12-22 — M1 «Базовые шахматы» (принят, коммит `0fc3196`)

- **Что сделано:** ядро правил в `core/rules/` (SPECIFICATION.md 4.1–4.4, 13.1–13.5,
  15.1–15.2, 16.4–16.5): `pattern.gd` (шаблоны leaper/slider, кодирование смещений,
  заготовки SWAP/REFORM/ignore_blockers под M2), `piece_state.gd`, `move.gd`,
  `events.gd` (10 доменных событий), `game_state.gd` (состояние стадии, глубокий
  clone, to_dict/from_dict, FEN-парсер с валидацией и понятными ошибками,
  position_signature для повторений), `attack_map.gd`, `move_generator.gd`
  (псевдо-ходы: пешки, включая взятие на проходе и 4 превращения, леаперы,
  слайдеры, рокировка с полной проверкой 4.1), `rules.gd` (Rules: get_legal_moves
  с детерминированной сортировкой, apply_move — неизменяемый публичный API с
  конвейером 13.5 и options, perft через внутренний make/unmake путь);
  `constants.gd` расширен (Status/EndReason/CASTLE_NONE). Тесты:
  `test_chess_rules.gd` (21 тест: стартовая позиция, рокировка генерация/применение,
  взятие на проходе, превращения, мат/пат/связка/двойной шах, недостаток материала,
  повторение (включая опцию record_repetition=false), лимит полуходов и приоритет
  мата, неизменяемость apply_move, глубина clone, round-trip сериализации через
  настоящий JSON, FEN round-trip и 10 видов ошибок, детерминизм, невалидный ход,
  события взятия, режим поиска), `test_chess_perft.gd` (начальная позиция,
  Kiwipete, позиции 3–5; глубина 4 — под `--full`); раннер получил флаг `--full`.
  Зафиксированы `.uid`-файлы (рекомендация Godot 4.4+). core/ не импортирует сцены
  и presentation/, глобального randi()/randf() и системного времени в правилах нет.
- **Как проверено (Godot 4.8.stable.mono):**
  - `godot --headless --path . --script res://tests/run_tests.gd` → `29 passed, 0 failed`, exit 0;
  - `-- --full` → `29 passed, 0 failed` (perft(4): старт 197281, Kiwipete 4085603);
  - perft(1–3): старт 20/400/8902, Kiwipete 48/2039/97862, поз.3 14/191/2812,
    поз.4 6/264/9467, поз.5 44/1486/62379 — все сходятся;
  - `tools/check.ps1` → exit 0.
- **Баги, найденные и исправленные в процессе отладки** (полезно для M2):
  1. `_undo_in_place` восстанавливал взятую фигуру ДО очистки `board[to]` — при
     обычном взятии (captured_square == to) восстановление стиралось: «призрак»
     (alive=true, но клетки нет) → ломалась фильтрация легальности и perft
     (Kiwipete perft(2) давал 2178 вместо 2039). Исправлен порядок отката.
  2. `AttackMap`: условия файлов для пешечных атак S-7/S-9 (и S+7/S+9) были
     перепутаны — пропуск атак на a/h-файлах и выход за границы (board[64],
     board[-1] через отрицательную индексацию).
  3. `from_fen`: текст ошибки передавался String-ом (по значению) и терялся —
     заменён на Array (ссылочный тип); сообщения теперь доходят до push_error.
  4. `to_fen`: при правах рокировки экспортировался лишний дефис ("-KQkq").
  5. FEN-парсер: ключи `_CHAR_TO_TYPE` в верхнем регистре, а поиск шёл через
     `to_lower()` — расстановка не парсилась вовсе.
- **Принятые решения:** `.uid`-файлы добавлены в git (стабильные ID скриптов);
  class_name в файлах M1 (после `--import` headless-тесты работают — см. «Контракты»);
  мёртвая фигура (alive=false) остаётся в `pieces` до конца стадии (нужно «Фениксу»
  в M2); внутренний путь `_apply_in_place/_undo_in_place` — быстрый perft и
  фильтрация легальности без лишних клонов. Запуск проекта (F5) показывает M0-заглушку
  `scenes/boot.tscn` (Label с названием) — это ожидаемо: M1 не добавляет UI/сцены,
  ядро проверяется headless-тестами; визуальная часть — M5–M6.
- **Что дальше:** M2 — способности (`prompts/M2_abilities.md`). Хуки уже на месте:
  `_ability_moves`/`_passes_immunity` в генераторе, `get_extra_attacks` в AttackMap,
  Kind.SWAP/REFORM и поля шаблонов, `phoenix_pending`, `usage`/`side_usage`,
  обнуление usage при превращении (4.4).

### 2026-12-22 — M0 «Каркас проекта» (принят, коммит `34910dd`)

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

