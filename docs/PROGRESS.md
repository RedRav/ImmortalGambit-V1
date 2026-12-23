# Журнал разработки «Гамбит Бессмертных»

Обновляется после каждого принятого этапа (Qwen пишет запись, человек проверяет). Файл прикладывается к контексту Qwen на каждом этапе.

## Текущее состояние

- **Следующий этап:** M3B — «Прогрессия и встречи» (`prompts/M3B_progression_encounters.md`).
- **Принято этапов:** 3 (M0 — 2026-12-22, коммит `34910dd`; M1 — 2026-12-22, коммит `0fc3196`; M2 — 2026-12-23, коммит `d9a3a7b`).
  M3A реализован (коммит `47c5a63`) и ожидает приёмки.
- **Последний зелёный прогон тестов:** 2026-12-24 — `140 passed, 0 failed`
  (`godot --headless --path . --script res://tests/run_tests.gd`, exit 0, ~15s;
  с `-- --full` — тоже `140 passed, 0 failed`, включая perft глубины 4, ~262s;
  валидатор `tools/validate_content.gd` — exit 0: 6 героев / 30 способностей /
  11 подвигов / 88 ключей локализации).

## Этапы

| Этап | Файл задачи | Статус | Коммит | Кратко |
|---|---|---|---|---|
| M0 | `prompts/M0_skeleton.md` | принят | `34910dd` | Каркас: project.godot, autoload-заглушки, константы, тест-раннер, check-скрипты, README/CREDITS |
| M1 | `prompts/M1_chess_core.md` | принят | `0fc3196` | Ядро правил: состояние, генерация/применение ходов, FEN, perft, 25 тестов |
| M2 | `prompts/M2_abilities.md` | принят | `d9a3a7b` | Реестр 30 способностей, хуки правил, 72 теста способностей |
| M3A | `prompts/M3A_data_and_meta.md` | реализован (ожидает приёмки) | `47c5a63` | Данные (heroes/abilities/achievements/ru.csv), валидатор, Profile, движок подвигов, ProfileService, 39 тестов |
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

**M2 (способности, `core/rules/`):**

- **Важно:** `game_state.gd` НЕ обращается к `AbilitySystem` (иначе цикл
  компиляции class_name-скриптов); типизация однонаправленная
  `ability_system.gd → GameState`. `Callable("res://…gd", &"method")` не
  компилируется; `load()` class_name-скрипта с циклом в `--script` виснет.
- `AbilitySystem` (статический API, `class_name`): реестр 30 способностей без
  «магических» `if ability_id ==` вне реестра. Публичные хуки (13.6):
  `get_move_contributions(state, piece)` (спецходы/обмены),
  `filter_move_by_immunity(...)` (иммунитеты взятий), `on_capture_xp(state, ctx)`
  (надбавки XP), `get_extra_attacks(state, piece)` (карта атак),
  `after_move(state, ctx)` (триггеры Феникс/Последний рубеж), `get_status_text(...)`.
  Публичные хелперы: `is_available(state, piece, id)`,
  `is_counter_available(state, color, id)`, `get_scope(id)`, `get_ability_meta(id)`.
  Scope способностей: `per_piece` (ленивые счётчики) / `per_side` (строгие) / `none`.
- `MoveContribution` (`class_name`): вклад спецхода — `Kind.LEAPER/SLIDER/SWAP/
  PAWN_STEP`, поля `pattern`, `pawn_mode` (march/forward/side), `swap_mode`
  (any/any_incl_king/line/knight), `ability_id`.
- `XpAward` (`class_name`): `hero` (StringName героя), `amount` (int) — надбавка XP.
- `GameEvents`: добавлены SPECIAL_MOVE, SWAP_APPLIED, PHOENIX_ARMED,
  PHOENIX_RETURNED, LAST_STAND_TRIGGERED (всего 15 событий).
- `GameState`: `set_hero_abilities(hero_id, abilities)` (применяет ко всем белым
  фигурам типа героя + `heroes[hero_id].abilities`; повторный вызов обнуляет
  per_piece-счётчики и сбрасывает side_usage героя); `set_piece_abilities(
  square_or_uid, abilities)` (точечная выдача, любой цвет; клетка приоритетна).
  Поля: `phoenix_queen_uid`, `phoenix_pending` (сериализуются/клонируются, НЕ в
  `position_signature`), `pieces_with_abilities` (O(1)-гейт скана способностей).
- `Rules`: `capture_xp_awards(state, move)` (надбавки XP за взятие, БЕЗ базового
  XP; пустой массив для не-взятий — обмены/ghost_step/reform не дают XP),
  `base_capture_xp(captured_type)` (пешка 2, конь/слон 3, ладья 5, ферзь 8, король 0).
- `Pattern`: поля `can_move`/`can_capture` (дефолт true; crosscut — can_move=false,
  ghost_step — ignore_blockers=true + can_capture=false), `ignore_blockers`
  (проход сквозь любые фигуры без взятия); Kind.PAWN_STEP/SWAP.
- Тесты: `tests/test_chess_abilities.gd` (72 теста, группа `abilities`,
  запуск `-- --filter=chess_abilities`).

**M3A (данные и мета, `data/`, `core/meta/`, `core/run/`, autoload-ы):**

- **Данные (`data/`, 14.1):** `heroes.json` — 6 героев (`king`…`pawn`):
  `name_key`, `xp_thresholds: [0,6,16,30]`, `ability_pool` (5 ID: сначала 3
  стартовые в порядке 6.7, затем 2 открываемые). `abilities.json` — массив из
  30 записей (порядок каталога 6.1–6.6): `id/hero/name_key/desc_key/kind/icon/
  enemy_allowed/usage_scope/unlocked_by_default/params`; `enemy_allowed=false`
  ровно 12 (10 XP-пассивок + `queen_phoenix` + `king_last_stand`);
  `params` — XP-бонусы и дальности (описания используют `{...}`-заполнители
  для XP-бонусов, 14.2). `achievements.json` — массив из 11 подвигов (6.8):
  `event` ∈ {white_capture, encounter_won, boss_defeated}; `reward_abilities`
  (12 наград, каждая открываемая способность ровно один раз); декларативный
  `condition`: `capture_any` / `encounter_won` (фильтры `encounter_id`, `tier`
  — строка или массив, `require_promoted_to_queen`, `max_white_losses`) /
  `boss_defeated` (`max_total_pieces`, `min_pieces_of_type`,
  `min_queen_captured_count`). `localization/ru.csv` — 88 ключей (`keys,ru`,
  UTF-8); значения избегают ASCII-запятых (исключение — кавычки в
  `ABL_KNIGHT_GAMBIT_DESC`); Godot автоматически импортирует файл как
  `csv_translation` (`ru.csv.import` — для `tr()` в M6).

- **`ContentDB` (autoload):** `load_all([пути]) -> bool` (загрузка +
  нормализация: ID → StringName; неизвестные поля записей сохраняются для
  валидатора; фатальные ошибки → `load_errors`, загрузка прерывается);
  `validate_all() -> {"errors": Array[String], "warnings": Array[String]}`
  (чек-лист 14.1 + M3A §2, включая кросс-проверку с
  `AbilitySystem.get_ability_meta` — наличие обработчика и совпадение
  kind/scope/enemy_allowed/hero; неизвестные поля → ошибки; лишние ключи
  локализации → предупреждение); `get_content() -> {"heroes", "abilities"
  (массив каталога), "achievements"}` — контент-контракт для `core/`.
  Autoload-ы загружаются и в `--script` режиме (проверено зондом) —
  валидация реальна при любом запуске.

- **`tools/validate_content.gd`:** `godot --headless --path . --script
  res://tools/validate_content.gd` — exit 0/1 (предупреждения на exit code не
  влияют). На реальных данных: OK (6/30/11/88).

- **`Profile` (`core/meta/profile.gd`, class_name, RefCounted):** `version`,
  `completed_achievements: Array[StringName]`, `stats` (7 ключей 13.8);
  `to_dict/from_dict` (мягкая загрузка: неизвестные ключи статистики
  игнорируются, дубли/пустые ID отбрасываются); `get_unlocked_abilities(content)`
  = стартовые ∪ награды выполненных подвигов (порядок каталога, без дублей —
  открытые способности НЕ хранятся, а вычисляются); `get_unlocked_for_hero(
  hero_id, content)` (порядок пула); `is_achievement_completed/
  complete_achievement`; `create_default()`. Фильтрация неизвестных ID
  подвигов — на стороне `ProfileService` (профиль не знает каталог).

- **`AchievementEngine` (`core/meta/achievement_engine.gd`, class_name,
  статический):** `evaluate(profile, event_type, context, content) ->
  Array[StringName]` — чистый (профиль не мутируется), идемпотентный, порядок
  каталога. `white_capture` → `capture_any`; `encounter_won` → фильтры;
  боссовые условия — двумя путями (оба покрыты тестами): отдельное событие
  `boss_defeated` (counts верхним уровнем) и `encounter_won` при
  `tier == "boss"` (вложенный `context["boss"]`, 13.8). Чтение контекста
  устойчиво к String/StringName-ключам.

- **`RunStats`/`EncounterStats` (`core/run/`, class_name, RefCounted):**
  RunStats — `queen_captured_count/total_captures/captures_by_hero/
  promotions_total`; `on_white_capture(hero, type)` (+1 ферзю), `on_promotion()`,
  `reset()`, `to_dict/from_dict/clone`. EncounterStats — `encounter_id/
  white_losses/promoted_to_queen/stage_index`; `on_white_loss()`,
  `on_promotion_to_queen()`, `reset_for_encounter(id)`, `to_dict/from_dict/
  clone` (M3B/M5 только вызывают). (Два `class_name` → два файла; 13.2
  перечисляет только `run_stats.gd` — отмечено в журнале.)

- **`ProfileService` (autoload):** `user://profile.json` (version 1;
  `completed_achievements` + `stats`; открытые способности не хранятся).
  API: `bootstrap()`, `get_profile()`, `get_unlocked_for_hero/
  is_ability_unlocked/get_unlocked_abilities`, `get_completed_achievements/
  is_achievement_completed`, `evaluate_event(type, ctx) -> {new_achievements,
  new_abilities}` (сразу атомарная запись tmp→rename + FIFO-уведомление +
  сигнал `unlocks_granted`; повтор — пусто), `drain_unlock_notifications()`,
  `update_stats(delta)` (немедленная запись), `reset_profile()` (18/0;
  `run.json` не трогает), `set_profile_path_for_tests(path)`,
  `set_content_for_tests(content)`. Сигналы: `profile_loaded`,
  `unlocks_granted`, `profile_corrupted`, `save_failed` (ошибка записи не
  роняет игру — способность остаётся открытой в памяти). Повреждённый файл →
  `profile.corrupt.<timestamp>.json` (коллизия → `_2`); `version > 1` →
  предупреждение + чтение известных полей; `< 1` → corrupt. bootstrap файл не
  пишет (запись — при первом открытии/обновлении).

- **Тесты:** `tests/test_content.gd` (группа `content`, 10 тестов — реальные
  данные + битые: дубли ID, стартовая способность в награде, непокрытая
  открываемая, enemy_allowed, ключ локализации, чужой герой в пуле, неизвестное
  поле, заголовок CSV); `tests/test_meta.gd` (группа `meta`, 29 тестов —
  Profile 18/0 + порядок пула + round-trip; 11 подвигов попарно + границы
  (total≤3/4, qcc≥1/0, bishop≥2/1, pawn≥5/4, knight≥2/1, превращённые);
  ProfileService: файл сразу, FIFO, corrupt, reset, ошибка записи, новый забег,
  перезагрузка, неизвестные ID; RunStats/EncounterStats). Пути тестов:
  `user://test_meta_*`, `user://test_content_*` (уборка: `_cleanup` +
  `_teardown`; реальный `profile.json`/`run.json` не затрагиваются).

- **Грабли Godot 4.8 (новые, M3A):** `Node.new()` вне дерева НЕ освобождается
  автоматически (Node ≠ RefCounted) — ~26 утечек ObjectDB в тестах; исправлено
  хуком раннера `_teardown` (опциональный, аддитивный — файлы M0–M2 не
  затронуты) + `free()` в инструменте. `var x := вызов_на_Variant()` — Parse
  Error («не могу вывести тип»); для Variant-получателей — явный тип или
  `var x =`. `OS.get_unix_time()` не существует — `Time.get_unix_time_from_
  system()`. CSV-переводы: строки `KEY,VALUE` (запятая, не `=`); заголовок
  `keys,ru`.

(Далее заполняется по мере реализации: API `DraftService`/`RunState`/`SaveService`, формат `battle_snapshot`.)

## Открытые вопросы к человеку

(Спорные места, найденные Qwen; решения переносятся в `docs/DECISIONS.md` и при необходимости в `SPECIFICATION.md`.)

## Журнал

(Записи добавляются сверху вниз по этапам: дата, этап, что сделано, как проверено, что дальше.)

### 2026-12-24 — M3A «Данные и мета» (реализован, ожидает приёмки, коммит `47c5a63`)

**Сделано** (по `prompts/M3A_data_and_meta.md`; подробности контрактов — в разделе «Контракты» выше, подраздел M3A):

- **Данные:** `data/heroes.json` (6 героев; пулы 5: 3 стартовых + 2 открываемых, §6.7), `data/abilities.json` (30 записей; kind/scope/enemy_allowed совпадают с реестром `AbilitySystem`), `data/achievements.json` (11 подвигов; 12 наград — каждая открываемая способность открывается ровно один раз; условия декларативные), `localization/ru.csv` (88 ключей, `keys,ru`, UTF-8; Godot импортирует как `csv_translation` — готово для `tr()` в M6).
- **`ContentDB` (autoload):** `load_all` (загрузка + нормализация + фатальные ошибки → `load_errors`), `validate_all` (чек-лист 14.1 + кросс-проверка с реестром: обработчик существует, kind/scope/enemy_allowed/hero совпадают; неизвестные поля → ошибки; лишние ключи локализации → предупреждение), `get_content` (контент-контракт `{"heroes", "abilities", "achievements"}` для core/).
- **`tools/validate_content.gd`:** headless-валидатор, exit 0/1; на реальных данных: 6/30/11/88 OK.
- **`core/meta/profile.gd`:** чистая модель (`RefCounted`): completed-подвиги, статистика, `to_dict/from_dict` (мягкая загрузка), `get_unlocked_abilities/get_unlocked_for_hero` (вычисляются: стартовые ∪ награды; порядок пула/каталога). Открытые способности НЕ хранятся.
- **`core/meta/achievement_engine.gd`:** чистый статический `evaluate(profile, event_type, context, content) -> Array[StringName]` (идемпотентен, порядок каталога). Боссовые условия поддержаны ДВУМЯ путями (требование промпта §4 «выбери один способ» расширено — оба покрыты тестами): standalone-событие `boss_defeated` (counts верхним уровнем) И `encounter_won` при `tier == "boss"` (вложенный `context["boss"]`, как в 13.8).
- **`core/run/run_stats.gd` + `core/run/encounter_stats.gd`:** RunStats (ферзь-взятия/всего взятий/по героям/превращения) и EncounterStats (id, потери, превращение, индекс стадии); инкременты, round-trip, clone. (Два `class_name` → два файла; 13.2 перечисляет только `run_stats.gd` — отклонение задокументировано.)
- **`ProfileService` (autoload, реальный):** `user://profile.json` (version 1); атомарная запись (tmp → rename) при первом открытии, `evaluate_event`, `update_stats`; FIFO-уведомления + сигналы `profile_loaded`/`unlocks_granted`/`profile_corrupted`/`save_failed`; повреждённый файл → `profile.corrupt.<ts>.json` + bootstrap-профиль (не роняет игру); `reset_profile()` → 18/0; неизвестные ID подвигов фильтруются по каталогу; `version < 1` → corrupt, `> 1` → предупреждение + чтение известных полей. Тестовые хуки: `set_profile_path_for_tests`, `set_content_for_tests`.
- **Тесты:** `tests/test_content.gd` (10) + `tests/test_meta.gd` (29) = **+39** (итого 140). Группы `content`/`meta`. На каждый из 11 подвигов — позитив + негатив (+границы: total≤3/4, qcc≥1/0, bishop≥2/1, pawn≥5/4, knight≥2/1, превращённые). ProfileService: файл на диске сразу, FIFO, corrupt, reset 18/0, ошибка записи, новый забег, round-trip, неизвестные ID. RunStats/EncounterStats: инкременты/round-trip/clone. Пути: `user://test_meta_*`, `user://test_content_*` (уборка; реальный `profile.json` не затрагивается).
- **`tests/run_tests.gd`:** аддитивный хук `_teardown` (опциональный; файлы M0–M2 не тронуты) — тесты освобождают Node-экземпляры.

**Как проверено:**

- `godot --headless --path . --script res://tests/run_tests.gd` → **140 passed, 0 failed** (exit 0; ~15s).
- `-- --full` → **140 passed, 0 failed** (exit 0; 261.8s, deep perft, без утечек ObjectDB).
- `godot --headless --path . --script res://tools/validate_content.gd` → exit 0: «OK: контент валиден — героев: 6, способностей: 30, подвигов: 11, ключей локализации: 88».
- Тесты на БИТЫЕ данные: валидатор ловит дубли ID, стартовую способность в награде, непокрытую открываемую, enemy_allowed-расхождение, отсутствующий ключ локализации, чужого героя в пуле, неизвестное поле, неверный заголовок CSV; ProfileService — corrupt-файл (rename + bootstrap), неизвестные ID, ошибку записи.
- `user://` после прогонов чист (test-файлы удаляются; `profile.json` не создаётся — bootstrap файл не пишет).

**Найденные баги/нюансы (выучены):**

- CSV-переводы: строки `KEY,VALUE` (ЗАПЯТАЯ, не `=`); я записал `KEY=VALUE` → все значения пустые. Заголовок `keys,ru`. Парсер теперь склеивает значение из всех полей после первого (защита от кавычек/запятых).
- `OS.get_unix_time()` НЕ существует в Godot 4 → `Time.get_unix_time_from_system()`.
- `var x := <вызов на Variant>` → Parse Error «не могу вывести тип» — только явный тип или `var x =`.
- Префикс ключей подвигов: ID уже содержат `ach_` → `ACH_<ID без префикса>` (двойной `ACH_ACH_` — ошибка валидатора, исправлена).
- Соответствие события и условия: `white_capture` ↔ `capture_any` — каноническая пара (14.1), валидатор её учитывает.
- **Утечки Node:** `Node.new()` вне дерева НЕ освобождается автоматически (Node ≠ RefCounted) — 26 утечек ObjectDB в тестах + 1 в инструменте. Исправлено: `_teardown`-хук раннера + `free()` в `validate_content.gd`. После — ноль утечек, «resources still in use» исчезло.
- Ошибка теста (моя): `ach_elite_shadows` открывает ДВЕ способности (knight_circus + queen_mirror_swap) → 18+3 = 21, а не 20.

**Решения (зафиксированы):**

- Боссовые условия — оба пути (standalone `boss_defeated` И `encounter_won(tier=boss)`).
- Фильтр `tier` в condition принимает строку ИЛИ массив (любой из) — так выражен `ach_flawless` (regular/elite, не босс).
- Неизвестные поля записей/условий → ОШИБКИ валидатора (строгая схема); лишние ключи локализации → предупреждение (не ошибка).
- Неизвестные ID подвигов фильтрует ProfileService (Profile не знает каталог); `version < 1` → corrupt; `> 1` → предупреждение + чтение известных.
- Порядок открытых способностей = порядок каталога abilities.json; `get_unlocked_for_hero` — порядок пула.
- `params` в abilities.json: XP-бонусы и дальности; `{...}`-заполнители в описаниях — только для XP-бонусов (14.2); дальности — литералы (русская грамматика: «на (3,1)», а не «{range}»).
- ru.csv: значения избегают ASCII-запятых (исключение — кавычки в `ABL_KNIGHT_GAMBIT_DESC`); парсер учитывает кавычки.
- EncounterStats — отдельный файл `encounter_stats.gd` (два `class_name` требуют двух файлов; 13.2 перечисляет только run_stats.gd — отклонение задокументировано).
- раннер получил опциональный хук `_teardown` (аддитивный; файлы M0–M2 не затронуты).

**Открытые вопросы (к приёмке M3A):**

- `localization/ru.csv.import` сгенерирован Godot-ом (csv_translation, uid в файле) — для `tr()` в M6. Коммитить `.import`/`.uid` — по конвенции Godot (да). Если НЕ нужна локализация через `tr()` — можно удалить, но это сломает M6.
- Строгость валидатора к неизвестным полям (ошибка vs предупреждение) — сейчас ОШИБКА. Ок?
- EncounterStats в отдельном файле (см. решения) — ок?
- bootstrap НЕ пишет файл сразу (запись — при первом открытии/update_stats). Промпт §4 ProfileService: «При первом запуске… создаёт профиль». Трактовка: создание в памяти + запись при первом изменении. Ок?

**Дальше:** M3B — XpSystem, DraftService, встречи/элитки/босс (M4 AI — позже), интеграция `evaluate_event` по 13.8.

### 2026-12-23 — M2 «Способности» (принят, коммит `d9a3a7b`)

- **Что сделано:** реестр 30 способностей в `core/rules/ability_system.gd`
  (SPECIFICATION.md 6.1–6.6, 13.3–13.6, 15.3) — без «магических» `if ability_id ==`
  вне реестра/данных. Хуки (13.6): `get_move_contributions` (спецходы/обмены),
  `filter_move_by_immunity` (иммунитеты взятий), `on_capture_xp` (надбавки XP),
  `get_extra_attacks` (карта атак), `after_move` (триггеры Феникс/Последний рубеж),
  `get_status_text`. Новые файлы: `move_contribution.gd` (вклады ходов:
  Kind.LEAPER/SLIDER/SWAP/PAWN_STEP + шаблоны), `xp_award.gd` (надбавка XP героя).
  `events.gd`: +5 событий (SpecialMove, SwapApplied, PhoenixArmed, PhoenixReturned,
  LastStandTriggered — всего 15). `pattern.gd`: поля `can_move/can_capture/
  ignore_blockers`, Kind.PAWN_STEP/SWAP. `game_state.gd`: `set_hero_abilities`/
  `set_piece_abilities`, поля `phoenix_queen_uid`/`phoenix_pending` (сериализуются,
  не в signature), `pieces_with_abilities` (O(1)-гейт). `move_generator.gd`:
  `_ability_moves`/`_swap_moves`/`_pawn_step_moves`, ignore_blockers.
  `attack_map.gd`: атаки способностей (иммунитеты атаку НЕ убирают). `rules.gd`:
  `capture_xp_awards`/`base_capture_xp`, «Последний рубеж» в `_evaluate_outcome`
  (до сигнатуры), immunity-фильтр взятий, списание per_piece-счётчиков с had-откатом.
  Тесты: `tests/test_chess_abilities.gd` — 72 теста (по ≥1 позитивному и
  ≥1 негативному/граничному на каждую из 30 способностей + обязательные сценарии
  15.3 + интеграции Феникс/Рубеж+мат, превращение, XP-суммы, обмены). Не реализовано
  (по задаче): XpSystem, начисление XP в heroes/pending_drafts, черновики, JSON-данные,
  AI, UI. core/ не импортирует сцены/autoload-ы; без глобального RNG и системного
  времени; явная типизация в core/.
- **Как проверено (Godot 4.8.stable.mono):**
  - `godot --headless --path . --script res://tests/run_tests.gd` → `101 passed,
    0 failed`, exit 0 (~13s);
  - `-- --full` → `101 passed, 0 failed` (~249s, глубокий perft);
  - `-- --filter=chess_abilities` → `72 passed, 0 failed`;
  - perft без изменений (способности не активны в перф-тестах): старт
    20/400/8902/197281, Kiwipete 48/2039/97862/4085603, позиции 3–5 сходятся;
  - регрессия M0–M1 (29 тестов) зелёная; `apply_move` неизменяющий; clone не
    разделяет usage/side_usage/pieces.
- **Баги, найденные и исправленные в процессе отладки:**
  1. `_x_inspiration`: использовал список «кроме короля» `[queen..pawn]` — по
     спеку (6.4) «все остальные герои» при взятии ферзём ВКЛЮЧАЕТ короля. Добавлена
     константа `_NON_QUEEN_HEROES = [king, rook, bishop, knight, pawn]` и применена
     в inspiration (ферзь берёт → king/rook/bishop/knight/pawn +1, сам ферзь 0).
- **Принятые решения/трактовки (неявные места раздела 6 — буквальное прочтение):**
  - XP дают только ВЗЯТИЯ (база 5.2: пешка 2, конь/слон 3, ладья 5, ферзь 8;
    `Rules.base_capture_xp`). В M2 — только хук надбавок `on_capture_xp` + публичные
    хелперы `capture_xp_awards`/`base_capture_xp`; apply_move XP НЕ начисляет
    (начисление героям — M3B, XpSystem).
  - Счётчики: per_piece ЛЕНИВЫЕ (нет записи = доступна; после списания запись=0;
    откат точный через флаг "had"); per_side СТРОГИЕ (нет записи = НЕ выдавалась;
    `set_hero_abilities`/`set_piece_abilities` инициализируют side_usage[цвет][ability]=1).
  - Цикл ссылок GameState↔AbilitySystem: `game_state.gd` НЕ обращается к
    AbilitySystem; типизация однонаправленная (ability_system → GameState).
  - Превращение: белая пешка → `heroes[new_type].abilities` (выдаётся только если
    `set_hero_abilities` вызван ДО превращения; usage фигуры стирается, счётчик
    свежий); чёрная пешка → ПУСТОЙ набор (базовый; 145: «в MVP не указано»).
    Повторный `set_hero_abilities` обнуляет per_piece-счётчики и сбрасывает side_usage.
  - Феникс: авторитетен счётчик стороны (не список способностей фигуры); arm при
    взятии ЛЮБОГО белого ферзя (первое взятие — 277), возврат в том же apply_move
    (start-фаза, до оценки исхода); порядок d1,c1,e1,b1,f1,a1,g1,h1; нет свободных —
    счётчик потрачен, возврата нет (флаг снят). «Второй ферзь (превращённый) не
    возвращается» = per_side счётчик израсходован первым взятием (counter_spent).
  - Последний рубеж: в `_evaluate_outcome` ДО сигнатуры; снимает ВСЕХ атакующих
    (AttackMap.attacking_pieces); снятые фигуры — не взятие для XP (нет capture);
    права рокировки снимаются при снятии ладьи с a8/h8; ep чистится, если снята
    пешка, сделавшая марш.
  - ép-клетка после марша на горизонталях 1–6: взятая/landing ТОЛЬКО по цвету
    берущей (`to+8` если берущий ЧЁРНЫЙ, иначе `to-8`).
  - Карта атак: учитывает double_step/knight_escort/knight_star/ram/glide/crosscut/
    leap/gambit/bayonet; НЕ учитывает обмены/ghost_step/reform/forced_march;
    иммунитеты атаку не убирают (шахи королю не меняются).
  - XP-хуки работают для ЛЮБОЙ стороны (надбавки считаются по цвету берущего);
    начисление только белым — M3B (XP-пассивки «только игрок», 5.5/259).
- **Открытые вопросы к человеку** (приняты вместе с этапом 2026-12-23 — трактовки подтверждены):
  - Чёрная пешка при превращении получает пустой/базовый набор способностей
    (145: «в MVP не указано») — подтвердите трактовку.
  - «Бонусы работают только для белых» (15.3): хук `on_capture_xp` считает надбавки
    для ЛЮБОЙ стороны (по цвету берущего), начисление XP героям — M3B. Если нужно
    жёстко ограничить сам хук белыми — скажите.
  - Превращённая пешка, ставшая ПЕРВЫМ взятым белым ферзём, arm-ит «Феникс»
    (277: «первое взятие ферзя»). Если Феникс должен привязываться к исходному
    ферзю (по uid, а не к первому взятию) — потребуется отдельное поле state.
- **Что дальше:** M3A — данные и мета (`prompts/M3A_data_and_meta.md`). Хуки XP
  (`on_capture_xp`, `base_capture_xp`) готовы; начисление XP/черновики/JSON — M3A–M3B.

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

