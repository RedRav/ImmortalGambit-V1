# Журнал разработки «Гамбит Бессмертных»

Обновляется после каждого принятого этапа (Qwen пишет запись, человек проверяет). Файл прикладывается к контексту Qwen на каждом этапе.

## Текущее состояние

- **Следующий этап:** M5 — «Слой забега» (`prompts/M5_run_layer.md`).
- **Принято этапов:** 6 (M0 — 2026-12-22, коммит `34910dd`; M1 — 2026-12-22, коммит `0fc3196`; M2 — 2026-12-23, коммит `d9a3a7b`; M3A — 2026-12-24, коммит `47c5a63`; M3B — 2026-12-24, коммит `be19e0f`; M4 — 2026-12-24, коммит `75311c3`).
- **Последний зелёный прогон тестов:** 2026-12-24 — `187 passed, 0 failed`
  (`godot --headless --path . --script res://tests/run_tests.gd`, exit 0, ~43s;
  с `-- --full` — тоже `187 passed, 0 failed`, включая perft глубины 4, ~260s;
  валидатор `tools/validate_content.gd` — exit 0: 6 героев / 30 способностей /
  11 подвигов / 11 встреч / 134 ключа локализации).

## Этапы

| Этап | Файл задачи | Статус | Коммит | Кратко |
|---|---|---|---|---|
| M0 | `prompts/M0_skeleton.md` | принят | `34910dd` | Каркас: project.godot, autoload-заглушки, константы, тест-раннер, check-скрипты, README/CREDITS |
| M1 | `prompts/M1_chess_core.md` | принят | `0fc3196` | Ядро правил: состояние, генерация/применение ходов, FEN, perft, 25 тестов |
| M2 | `prompts/M2_abilities.md` | принят | `d9a3a7b` | Реестр 30 способностей, хуки правил, 72 теста способностей |
| M3A | `prompts/M3A_data_and_meta.md` | принят | `47c5a63` | Данные (heroes/abilities/achievements/ru.csv), валидатор, Profile, движок подвигов, ProfileService, 39 тестов |
| M3B | `prompts/M3B_progression_encounters.md` | принят | `be19e0f` | Прогрессия (XpSystem, DraftService), 11 встреч акта I (данные+валидация), +34 теста |
| M4 | `prompts/M4_ai.md` | принят | `75311c3` | ИИ: профили/evaluator/search/AIService (7.2/8.1–8.5), фикс swap-отката, 13 тестов, замеры (balance_report.md) |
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

**M3B (прогрессия и встречи, `core/rules/xp_system.gd`, `core/run/draft_service.gd`, `data/encounters/`):**

- **`XpSystem` (`core/rules/xp_system.gd`, class_name, RefCounted, статический):**
  ЧИСТЫЙ ЛИСТ — зависит только от GameState/PieceState/GameEvents/constants (НЕ от
  Rules — иначе цикл; надбавки за взятие считает AbilitySystem.on_capture_xp, их
  суммой управляет Rules.apply_move). Константы: `HERO_ORDER = [king, queen, rook,
  bishop, knight, pawn]` (порядок очереди при одновременном повышении, 5.2),
  `XP_THRESHOLDS = [0, 6, 16, 30]`, `MAX_XP = 30`, `DEFAULT_CLEAR_XP = 3`.
  API: `level_for_xp(xp) -> int` (максимальный порог ≤ XP, 1–4);
  `add_xp(state, hero_id, amount, events) -> {hero, gained, old_xp, new_xp,
  old_level, new_level, drafted}` (XP не обнуляется при повышении; cap 30 —
  сверх не накапливается; `amount <= 0` — no-op БЕЗ создания записи героя;
  `pending_drafts` += {hero, level} за КАЖДЫЙ новый уровень по возрастанию +
  события XpGained (один раз, если gained > 0) и DraftOpened (по одному на
  уровень)); `award_victory(state, ctx, events)` (state — ПОСЛЕ стадии: доска
  определяет выживших; ctx: `clear_xp` (по умолчанию 3), `xp_bonus` (по
  умолчанию 0, ТОЛЬКО при `is_final_stage`), `is_final_stage` (по умолчанию
  true); clear_xp всем + 1 за выживание героям с живой белой фигурой на доске;
  начисление в HERO_ORDER); `surviving_heroes(state) -> Array[StringName]`.
- **`DraftService` (`core/run/draft_service.gd`, class_name, RefCounted,
  instance-based):** НЕ импортирует ProfileService/сцены/autoload-ы.
  `new(content)` / `set_content(content)` — хранит только пулы героев
  (`ability_pool` из контента; статичны). `unlocked_ids`/`taken_ids` —
  per-call, НЕ кэшируются (13.7: открытые способности передаёт вызывающий код
  в момент формирования каждого черновика — в бою ProfileService.
  get_unlocked_for_hero). API: `pool_for(hero_id) -> Array`;
  `get_candidates(hero_id, unlocked_ids, taken_ids) -> Array[StringName]`
  (открытые, не взятые; порядок пула); static `taken_for_hero(state, hero_id)`;
  static `select_cards(candidates, rng_seed) -> Array[StringName]` (≤ 3 — все;
  > 3 — 3 разные по сиду, В ПОРЯДКЕ ПУЛА); static `draft_seed(run_seed,
  node_id, stage_index, draft_counter, unlocked_ids) -> int` (= hash
  "run_seed,draft,node_id,stage_index,draft_counter,signature" — детерминизм
  5.3; повторное формирование с тем же counter предложение не меняет);
  static `signature_of_unlocked(unlocked_ids) -> String` (отсортированные ID —
  не зависит от порядка); `resolve_pick(state, hero_id, ability_id) -> {hero,
  ability, picked, skipped, removed_draft, events}` (выбор: `GameState.
  grant_hero_ability` — герою + всем живым белым фигурам типа И будущим
  превращённым; запись убирается из pending_drafts; пустой ability_id →
  ПРОПУСК без ошибки (skipped, событие DraftSkipped) — 0 кандидатов).
- **`GameState.grant_hero_ability(hero_id, ability_id)` (аддитивно к M2):**
  дописывает способность `heroes[hero].abilities` (без дублей) + всем живым
  белым фигурам типа; `side_usage[WHITE][ability] = 1` (строго, как
  set_hero_abilities); recount; НЕ сбрасывает существующие способности/usage
  фигуры (в отличие от set_hero_abilities — черновик не «перевыдаёт» героев).
- **`Rules.apply_move` п.5 (точечная правка, покрыта тестами):** при
  `process_progression=true` и взятии белой фигурой — `_apply_capture_progression`
  (БАЗОВЫЙ XP герою берущей фигуры: тип ПОСЛЕ превращения, 5.2; + надбавки
  `capture_xp_awards`; начисление в HERO_ORDER). В `process_progression=false`
  (поиск AI/реплей) XP и черновики НЕ начисляются. Черновики в apply_move
  СТАНЯТ в очередь, но НЕ разрешаются (выбор — DraftService). Порядок: п.5 (XP)
  ДО п.6 (Феникс).
- **Встречи (`data/encounters/*.json`, 11 файлов; 7.3/9.1/14.1):** схема
  встречи: `id/act/tier(regular|elite|boss)/name_key/desc_key/ai_profile/
  xp_bonus/phases[]`; фаза: `name_key/intro_key/fen/clear_xp/enemy_upgrades[]`
  + опционально `ai_time_limit_ms` (целое > 0; у босса фаза 2 — 1200; M4
  использует как лимит времени хода ИИ). `enemy_upgrades` — записи
  `{target, ability}`: групповая цель (`all_pawns/all_knights/all_bishops/
  all_rooks/all_queens` — хотя бы одна фигура типа ЛЮБОГО цвета) или клетка
  (`a1`…`h8` — клетка занята фигурой; герой способности == типу фигуры).
  Состав акта I: 8 regular (militia — без способностей; pikemen/raiders/
  archers/siege_crew — по одной парной способности; guards/pikewall/
  shadow_court — комбо) + 2 elite (iron_towers, court_shadows; `xp_bonus=2`)
  + 1 boss (iron_king; ровно 2 фазы; фаза 2 — 10 апгрейдов +
  `ai_time_limit_ms=1200`). Все FEN — стартовая позиция.
- **`ContentDB` (расширение):** `load_all(..., encounters_dir)` (5-й параметр);
  `_load_encounters` (все *.json каталога, порядок — сортировка имён);
  `validate_all` += `_validate_encounters` (ровно 11 встреч; канонические ID и
  tier по таблице 7.3/9.1; act=1; ai_profile ∈ recruit/regular/veteran/elite/
  boss; `xp_bonus`: elite=2, regular/boss=0; у босса ровно 2 фазы; FEN через
  `GameState.from_fen`; цели существуют + соответствие героя; дубли способностей
  у одной цели; неизвестные поля → ошибки; СОГЛАШЕНИЕ об именах ключей
  принудительно: `ENC_<ID без act1_>_<NAME|DESC>`, фаза N: `ENC_<BASE>_
  PHASE<N>_NAME`, интро: фаза 1 → `ENC_<BASE>_INTRO`, N>1 → `ENC_<BASE>_
  PHASE<N>_INTRO` (пример 14.1); encounter_id в условиях подвигов существует);
  `get_content()` += `encounters` (массив каталога); ENC_-ключи в кросс-проверке
  локализации (отсутствующий → ошибка; лишний → предупреждение).
  `tools/validate_content.gd`: OK-сообщение со счётчиком встреч (6/30/11/11/134).
- **`GameEvents`:** +6 констант: `XP_GAINED`, `LEVEL_UP`, `DRAFT_OPENED`,
  `BOSS_PHASE_CHANGED`, `DRAFT_RESOLVED`, `DRAFT_SKIPPED` (в M3B используются
  XpGained/DraftOpened/DraftResolved/DraftSkipped; LevelUp/BossPhaseChanged —
  M5/M6).
- **ru.csv:** +46 ENC_-ключей (итого 134). Единственное значение с ASCII-запятыми
  — `ENC_IRON_KING_INTRO` (в кавычках; парсер M3A учитывает кавычки).
- **Тесты:** `tests/test_progression.gd` (группа `progression`, 24 теста:
  пороги/уровни 0/5/6/15/16/29/30/100; два уровня за начисление → две записи
  очереди по возрастанию; cap 30; no-op при amount≤0; порядок HERO_ORDER;
  XP-победа/элита/выживание/не-финальная стадия; базовый XP всех типов; XP за
  взятие через apply_move (+надбавка жатвы; превращённая пешка → ферзь;
  process_progression=false); черновики не разрешаются в apply_move;
  DraftService: 3/2/1+пропуск, никогда закрытые/взятые, детерминизм сидов
  (counter/unlocked/signature), select_cards 3 из 5, расширение по подвигу,
  resolve_pick — всем фигурам/очередь/пропуск, будущее превращение) +
  `tests/test_content.gd` += 10 тестов встреч (все 11 валидны; отклонения:
  XP-пассивка/Феникс/Рубеж врагу, несуществующая цель, не тот герой, дубль,
  битый FEN, отсутствующий ENC_-ключ, число фаз босса, xp_bonus, нехватка
  встречи, битый JSON). Пути: `user://test_progression_*` (уборка).

**M4 (ИИ, `core/ai/`, фикс `core/rules/rules.gd`, `docs/balance_report.md`):**

- **`AIProfiles` (`core/ai/profiles.gd`, class_name, RefCounted, статический):**
  параметры 5 профилей (7.2; стартовые — подгоняются по замерам,
  `docs/balance_report.md`): `max_depth/iterative/quiescence/node_budget/
  margin_cp/noise_max`. recruit: d1, q0, бюджет 3000, margin 80, noise 10;
  regular: d2, q4, 25000, margin 15, noise 10; veteran: d2, q6, 40000;
  elite: d3 iterative, q6, 80000; boss: d3 iterative, q8, 150000.
  `DEFAULT_TIME_LIMIT_MS = 1500` (15.7). `params_for(name)` — копия параметров;
  неизвестный профиль → push_error + fallback regular.
- **`Evaluator` (`core/ai/evaluator.gd`, class_name, RefCounted, статический):**
  `evaluate(state) -> int` — оценка с точки зрения ЧЁРНЫХ (положительно — хорошо
  чёрным; 8.2): материал (пешка 100 / конь 320 / слон 330 / ладья 500 / ферзь 900 /
  король 0; константа `MATERIAL`) + PST (`pst_value(type, color, square)`) +
  мобильность (+2 сантипешки за ход кроме короля, с ограничением вклада; только
  БАЗОВЫЕ шаблоны — эвристика) + безопасность короля + ценность способностей
  (20 за фигуру + 30 за сторону, кап 60). Чистая функция: без сцен/autoload-ов/
  RNG/системного времени; не зависит от героев/XP. tempo_noise НЕ внутри
  evaluate — шум применяется на КОРНЕ поиска (иначе ломается точная
  антисимметрия «отражённая позиция → противоположная оценка»).
- **`Search` (`core/ai/search.gd`, class_name, RefCounted, статический):**
  `find_best_move(state, params, rng_seed, limits) -> {move, eval, depth,
  completed_depth, nodes, elapsed_ms, fallback}` (8.1/8.3/8.4). `move` — легальный
  ход из `Rules.get_legal_moves(state)` РЕАЛЬНОГО состояния (null — ходов нет;
  иначе fallback на первый легальный + push_error); `eval` — оценка выбранного
  хода с точки зрения стороны хода (с корневым шумом); `depth`/`completed_depth` —
  использованный / последний полностью завершённый уровень (ID); `limits`:
  `time_limit_ms` (0 — выкл), `cancel_flag` (Dictionary `{"value": bool}`),
  `encounter_id` (в сид RNG). Negamax + alpha-beta на ТЕХ ЖЕ примитивах Rules
  (`_apply_in_place`/`_undo_in_place`/`_legal_moves_in_place`/MoveGenerator/
  AttackMap) — без клонов на узел и без упрощённой реализации (8.1). Узел =
  позиция ПОСЛЕ хода; конвейер зеркалит `Rules.apply_move` с
  `process_progression=false, process_triggers=true, record_repetition=true`:
  Последний рубеж (гейт → снапшот → триггер) → сигнатура/повторение → легальные
  ходы → мат/пат/повторение/лимит (порядок `_evaluate_outcome`); триггеры
  Феникс — `_make`/`_undo` (снапшот/восстановление). Терминалы: мат −100000+ply
  (ходящий проигрывает); пат/повторение/лимит — ничья = поражение белых
  (±100000∓ply). Упорядочивание: MVV-LVA взятия (включая спецходы/превращения) >
  превращения > спокойные по PST-выгоде; детект шахов ПРОПУЩЕН (эвристика
  производительности); полный тай-брейк (score, from, to, ability, promotion) —
  без нестабильной сортировки (16.5). Пределы: бюджет узлов + аварийный таймер
  (проверка каждые 256 узлов) + флаг отмены; фиксированная глубина
  (recruit/regular/veteran) — один уровень на max_depth, частичный при остановке
  используется; ID (elite/boss) — уровни 1..max_depth, возвращается последний
  ЗАВЕРШЁННЫЙ. RNG локальный: seed = hash(seed, encounter_id, stage_index, ply);
  шум/margin-выбор — только на корне. Без TT/null-window (MVP, 8.3 п.6).
- **`AIService` (`core/ai/ai_service.gd`, class_name, Node):** НЕ autoload —
  создаётся сценой боя (8.4). `request_move(state_snapshot, profile_name,
  rng_seed, overrides)` — клонирует состояние, прогревает статические кэши
  правил в ГЛАВНОМ потоке, `WorkerThreadPool.add_task`; overrides:
  `time_limit_ms` (поле фазы `ai_time_limit_ms`), `max_depth/node_budget/
  quiescence` (переопределение параметров профиля), `encounter_id`. Повторный
  запрос во время поиска — push_warning + no-op. `poll()` (вызывается из
  `_process`; также вызывает `wait_for_task_completion` — очистка ресурсов
  задачи в 4.8), `get_result()`, `is_busy()`, `cancel()` (флаг проверяется
  поиском каждые 256 узлов; возвращается лучший ход последнего полного уровня) +
  сигнал `move_ready(result)`. Внутри потока — без await/get_tree().
- **`Rules._undo_in_place` (фикс, `core/rules/rules.gd`):** откат ОБМЕНА
  восстанавливал `piece.square`/`target.square` НАЗАМИН (доска — верно; apply
  меняет клетки местами). Скрыт с M2 (perft — без обменов; тесты — clone +
  apply_move без отката); проявился в поиске на позициях с обменами (ошибки
  валидации + fallback + раздутые деревья). Исправление: `piece.square = from`,
  `target.square = to`. Легальность в бою не страдала (фильтрация опирается на
  доску). Подробности — `docs/balance_report.md`.
- **Тесты:** `tests/test_ai.gd` (группа `ai`, 13 тестов, запуск
  `-- --filter=test_ai`): 8.5 — мат в 1 (глубина 1 + спецход rook_ghost_step,
  eval 99999), не отдаёт ферзя на глубине 2, Last Stand не считается матом
  (пара: без LS recruit находит Qd1#; с LS ветеран не выбирает), пат предпочтён
  взятию (контроль: после хода legal_white=0, статус — ничья); легальность +
  пределы на 20 позициях; детерминизм. Плюс: Evaluator (материал/ability_value/
  зеркальная антисимметрия), терминалы поиска (мат → move null; лимит ходов →
  +99999), 15.5 — 10 позиций со способностями (легальность, без черновиков/XP,
  отпечаток состояния неизменен, пределы времени) + глубокий veteran, отсутствие
  мутации состояния (полный отпечаток), AIService (поток == синхронный при том
  же сиде/выключенном таймере: ход/eval/depth/nodes; busy-защита; повторный
  запрос).
- **Инструмент + отчёт:** `tools/measure_ai.gd` — 14 позиций × 5 профилей,
  таймер выкл (воспроизводимые замеры). `docs/balance_report.md` — методика M4,
  калибровка стоимости правила, полная таблица замеров, сопоставление с целями
  7.2, решение «числа 7.2 не меняются; практический предел — аварийный таймер»,
  рычаги оптимизации, заметка о swap-баге.
- **Грабли Godot 4.8 (новые, M4):** `WorkerThreadPool.add_task(callable,
  high_priority)` — ТРЕТИЙ аргумент `description: String` (bool-параметра
  wait_for_completion НЕТ); уже завершённая задача всё равно требует
  `wait_for_task_completion` (очистка Callable и аргументов). Пайп вывода Godot
  через PowerShell `Select-Object`/`Select-String` даёт ложный `Exit code: 1` —
  проверять `$LASTEXITCODE` напрямую.

(Далее заполняется по мере реализации: API `RunState`/`SaveService`/`EncounterRunner`, формат `battle_snapshot`.)

## Открытые вопросы к человеку

(Спорные места, найденные Qwen; решения переносятся в `docs/DECISIONS.md` и при необходимости в `SPECIFICATION.md`.)

## Журнал

(Записи добавляются сверху вниз по этапам: дата, этап, что сделано, как проверено, что дальше.)

### 2026-12-24 — M4 «ИИ» (принят, коммит `75311c3`)

**Сделано** (по `prompts/M4_ai.md`; подробности контрактов — в разделе «Контракты» выше, подраздел M4):

- **`core/ai/profiles.gd` (AIProfiles):** параметры 5 профилей по 7.2 (recruit/regular/veteran/elite/boss: max_depth 1–3, iterative у elite/boss, quiescence 0–8, бюджеты узлов 3000–150000, margin_cp, noise_max); `DEFAULT_TIME_LIMIT_MS = 1500`; `params_for` — неизвестный профиль → ошибка в лог + fallback regular. Числа стартовые — подстраиваются по замерам.
- **`core/ai/evaluator.gd` (Evaluator):** `evaluate(state)` с точки зрения чёрных (8.2): материал (100/320/330/500/900/0) + PST + мобильность (+2cp за ход кроме короля, базовые шаблоны) + безопасность короля + ценность способностей (20 за фигуру + 30 за сторону, кап 60). Чистая функция (без сцен/autoload-ов/RNG/времени); шум темпа НЕ внутри evaluate — на корне поиска (иначе ломается зеркальная антисимметрия).
- **`core/ai/search.gd` (Search):** `find_best_move(state, params, rng_seed, limits) -> {move, eval, depth, completed_depth, nodes, elapsed_ms, fallback}`. Negamax + alpha-beta на тех же примитивах Rules (8.1 — без упрощённой реализации, без клонов на узел); конвейер узла зеркалит apply_move с `process_progression=false, process_triggers=true, record_repetition=true` (Последний рубеж → сигнатура/повторение → легальные → мат/пат/повторение/лимит); Феникс — `_make`/`_undo` (снапшот/восстановление). MVV-LVA-упорядочивание (детект шахов пропущен — производительность); терминалы ±100000∓ply; пределы: бюджет узлов + аварийный таймер 1500 мс (проверка каждые 256 узлов) + флаг отмены; фиксированная глубина — частичный уровень при остановке используется, ID (elite/boss) — последний завершённый уровень; детерминизм: локальный RNG hash(seed, encounter_id, stage_index, ply), шум/margin — только корень; возвращаемый ход валидируется по реальному `Rules.get_legal_moves` (иначе fallback + push_error). Без TT/null-window (MVP, 8.3 п.6).
- **`core/ai/ai_service.gd` (AIService, Node):** НЕ autoload — создаётся сценой боя (8.4). `request_move` (клон состояния + прогрев кэшей в главном потоке + WorkerThreadPool), `poll`/`get_result`/`is_busy`/`cancel` + сигнал `move_ready`; повторный запрос во время поиска — предупреждение + no-op; внутри потока без await/get_tree.
- **`core/rules/rules.gd` (фикс бага):** `_undo_in_place` восстанавливал `piece.square`/`target.square` при откате обмена НАЗАМИН (скрыт с M2: perft без обменов, тесты без отката; проявился в поиске на позициях с обменами — ошибки валидации + fallback + раздутые деревья: start_white_ab regular 19144 → 1534 узлов после фикса). Легальность в бою не страдала (фильтрация по доске). Подробности — `docs/balance_report.md`.
- **Тесты:** `tests/test_ai.gd` (группа `ai`, **13 тестов**) — все требования 8.5: мат в 1 на глубине 1 + спецход (rook_ghost_step, eval 99999), не отдаёт ферзя на глубине 2, Last Stand не считается матом (пара: без LS recruit находит Qd1#; с LS ветеран не выбирает), пат предпочтён взятию (контроль: после хода legal_white=0, статус — ничья); легальность + пределы на 20 позициях (recruit: ≤3000 узлов, ≤2 с, без fallback); детерминизм (тот же seed → тот же ход/eval/nodes). Плюс: Evaluator (startpos==0, ability_value −50, зеркальная антисимметрия), терминалы поиска (мат → move null; лимит ходов → +99999), 15.5 — 10 позиций со способностями (легальность, без черновиков/XP, отпечаток состояния неизменен, пределы времени) + глубокий veteran, отсутствие мутации состояния (полный отпечаток), AIService (поток == синхронный: ход/eval/depth/nodes; busy-защита; повторный запрос).
- **Инструмент + отчёт:** `tools/measure_ai.gd` (14 позиций × 5 профилей, таймер выкл); `docs/balance_report.md` — методика, калибровка perft, полная таблица замеров (70 строк), сопоставление с целями 7.2, решение по числам, рычаги оптимизации, заметка о swap-баге.

**Как проверено:**

- `godot --headless --path . --script res://tests/run_tests.gd` → **187 passed, 0 failed** (exit 0, ~43s).
- `-- --full` → **187 passed, 0 failed** (exit 0, ~260s, deep perft — ядро правил не тронуто: perft не проходит через поиск).
- `-- --filter=test_ai` → 13 passed.
- `tools/validate_content.gd` → exit 0 (6/30/11/11/134) — M4 данные не затрагивает.
- Замеры: `tools/measure_ai.gd` — 70 строк, без ошибок валидации; после swap-фикта позиции со способностями значительно лучше (start_white_ab regular: 90.5s/19144 узлов → 6.6s/1534; boss: depth 0/150k → depth 3/10396).
- Swap-фикс: полный отпечаток состояния чист; 44/44 корневых хода чисты; recruit → regular на одном состоянии — тот же ход.
- `user://` после прогонов чист (только logs/shader_cache).

**Найденные баги/нюансы (выучены):**

- **Swap-откат в rules.gd** (главная находка): `piece.square`/`target.square` восстанавливались наизнанку — `board` был верен, `piece.square` расходился → каскад мусора в последующих генерациях. Скрыт с M2 (perft — стандартные позиции без обменов; тесты — `apply_move` на клоне, без отката). Найдена через диагностику отпечатков состояний на каждой позиции поиска (временные инструменты удалены после фикса).
- Пол стоимости узла поиска ~1.4–1.9 мс: поиск платит полную генерацию легальных ходов (~1030 мкс) на КАЖДОМ внутреннем узле (нужна для терминалов/quiescence); «52 мкс/узел» в perft — среднее, разбавленное дешёвыми листьями (сравнивать напрямую нельзя).
- `WorkerThreadPool.add_task` в 4.8: `(callable, high_priority)` — третий аргумент `description: String`; завершённая задача всё равно требует `wait_for_task_completion` (очистка Callable/аргументов).
- **Процессы-сироты `--script`:** ошибка скрипта в `_initialize` (там, где не достигается `quit()`) — процесс Godot висит вечно (простой ~13% CPU, ~70 МБ; плюс процесс-обёртка консоли). Два прогона временного инструмента `smoke_ai.gd` (12:04/12:26) висели так из-за ошибки компиляции `ai_service.gd` (ловушка `add_task` выше → `AIService.new()` падал → ошибка до `quit()`); обнаружены через tasklist после приёмки M4, сняты. Урок: в инструментах `quit()` должен достигаться на ВСЕХ путях; после долгих отладочных сессий проверять `tasklist | findstr godot`.
- Шум внутри `evaluate` ломает точную антисимметрию (зависел бы от стороны хода/раскладки) — перенесён на корень поиска.
- Ловушки тест-позиций: матованный FEN требует правильной стороны хода; тест ничьего лимита — сторона, ходящая ПОСЛЕ срабатывания лимита (знак: корневой счёт +99999 за чёрных); f5 = 37 (не 29); FEN пата требует строчной `q` (иначе Qxb2 недоступен).
- Пайп вывода Godot через PowerShell `Select-Object`/`Select-String` сообщает ложный `Exit code: 1` — проверять `$LASTEXITCODE` напрямую.

**Решения (зафиксированы):**

- **Числа 7.2 НЕ меняются; практический предел — аварийный таймер** (1500 мс по умолчанию в AIService; фаза 2 босса — 1200 мс через `ai_time_limit_ms` → `limits.time_limit_ms`). Цели 7.2 недостижимы в GDScript в 2–30× без TT/null-window/битбордов (все явно отложены спецификацией); снижение глубины не помогает (стоимость генерации спецходов доминирует); бюджеты узлов срабатывают только в сложных позициях (middlegame elite 80k / boss 150k узлов → глубина 2). В бою: recruit 30–300 мс глубина 1; regular/veteran ≤1500 мс частичный уровень 2; elite/boss ≤1500 мс — последний завершённый уровень ID. Обоснование — `docs/balance_report.md`.
- Детект шахов в упорядочивании пропущен (эвристика производительности; порядок не влияет на легальность/детерминизм).
- Шум (recruit/regular, 0–10cp) и margin-выбор — только на корне (антисимметрия + детерминизм).
- Мобильность — только базовые шаблоны (вклады способностей покрыты ability_value — эвристика).
- Ценность способностей: 20 за фигуру + 30 за сторону, кап 60.
- Фиксированная глубина: частичный уровень при таймауте используется (лучше, чем ничего); ID возвращает последний завершённый уровень.
- AIService НЕ autoload (8.4): создаётся сценой боя; `core/ai` не импортирует autoload-ы/сцены.
- `encounter_id` в сиде RNG — ответственность вызывающего (M5 передаёт через limits).

**Открытые вопросы (к приёмке M4):**

- Блокирующих нет: все решения — следствия спека/промпта (7.2/8.1–8.5/15.5/16.4–16.7); если какую-то трактовку нужно иначе — скажите на приёмке.

**Дальше:** приёмка M4 → M5 — «Слой забега» (`prompts/M5_run_layer.md`): RunState, EncounterRunner (передача данных фазы встречи в AIService: `ai_profile`, `ai_time_limit_ms`, `encounter_id` в сид), карта, run.json, сохранение. Затем — M6A (UI-оболочка).

### 2026-12-24 — M3B «Прогрессия и встречи» (принят, коммит `be19e0f`)

**Сделано** (по `prompts/M3B_progression_encounters.md`; подробности контрактов — в разделе «Контракты» выше, подраздел M3B):

- **`core/rules/xp_system.gd` (XpSystem, статический, чистый лист):** пороги уровней `[0, 6, 16, 30]`, cap XP 30 («МАКС»), `level_for_xp`; `add_xp` (XP не обнуляется при повышении; за КАЖДЫЙ новый уровень — запись `{hero, level}` в `pending_drafts` по возрастанию + события `XpGained`/`DraftOpened`; `amount <= 0` — no-op без создания записи героя); `award_victory` (clear_xp всем + 1 за выживание + `xp_bonus` только при `is_final_stage`; начисление в `HERO_ORDER = [king, queen, rook, bishop, knight, pawn]` — детерминированный порядок очереди); `surviving_heroes`. НЕ зависит от Rules (иначе цикл компиляции class_name).
- **`core/rules/rules.gd` (точечная правка п.5, покрыта тестами):** в `apply_move` при `process_progression=true` и взятии белой фигурой — `_apply_capture_progression`: базовый XP (5.2) герою берущей фигуры (для превращённой пешки — типу НОВОГО типа) + надбавки `AbilitySystem.on_capture_xp`; начисление в HERO_ORDER; п.5 ДО п.6 (Феникс). В `process_progression=false` (поиск AI/реплей) XP и черновики не начисляются. Черновики в apply_move становятся в очередь, но НЕ разрешаются.
- **`core/run/draft_service.gd` (DraftService, instance-based):** `new(content)` хранит только пулы героев; `unlocked_ids`/`taken_ids` — per-call (НЕ кэшируются; 13.7 — открытые передаёт вызывающий код, в бою `ProfileService.get_unlocked_for_hero`); `pool_for`/`get_candidates` (открытые, не взятые, порядок пула); static `taken_for_hero`, `select_cards` (≤3 — все; >3 — 3 по сиду в порядке пула), `draft_seed` (hash "run_seed,draft,node_id,stage_index,draft_counter,signature" — детерминизм 5.3), `signature_of_unlocked` (не зависит от порядка); `resolve_pick` (выбор → `grant_hero_ability` + удаление записи из очереди; пустой ability_id → ПРОПУСК без ошибки, событие `DraftSkipped`). НЕ импортирует ProfileService/сцены.
- **`core/rules/game_state.gd`:** аддитивный `grant_hero_ability(hero_id, ability_id)` — дописывает способность герою + всем живым белым фигурам типа (будущие превращённые получают через `heroes[hero].abilities` при превращении); `side_usage[WHITE][ability]=1`; recount; НЕ сбрасывает существующие способности/usage (в отличие от `set_hero_abilities`).
- **`core/rules/events.gd`:** +6 событий: `XpGained`, `LevelUp`, `DraftOpened`, `BossPhaseChanged`, `DraftResolved`, `DraftSkipped` (LevelUp/BossPhaseChanged — заготовки M5/M6).
- **Встречи акта I (`data/encounters/`, 11 JSON):** 8 regular (militia — учебный бой без способностей; pikemen/raiders/archers/siege_crew — парные способности; guards/pikewall/shadow_court — комбо 2–3) + 2 elite (iron_towers, court_shadows; `xp_bonus=2`) + 1 boss (iron_king; РОВНО 2 фазы; фаза 2 — 10 апгрейдов + `ai_time_limit_ms: 1200`). Все FEN — стартовая позиция; цели `enemy_upgrades` — по §3 промпта (групповые `all_*` и клеточные). Схема и соглашения — в «Контрактах» выше.
- **`autoload/ContentDB.gd` (расширение):** загрузка каталога встреч (`load_all` 5-й параметр `encounters_dir`; порядок — сортировка имён файлов); `validate_all` += валидация встреч (состав 8+2+1 по канонической таблице 7.3/9.1; tier/ai_profile/xp_bonus; 2 фазы босса; FEN через `GameState.from_fen`; существование целей + соответствие героя цели; дубли; неизвестные поля → ошибки; СОГЛАШЕНИЕ об именах ENC_-ключей проверяется принудительно — как ACH_; `encounter_id` в условиях подвигов); `get_content()` += `encounters`; ENC_-ключи в кросс-проверке локализации. `tools/validate_content.gd` — счётчик встреч в OK-сообщении.
- **`localization/ru.csv`:** +46 ENC_-ключей (итого 134); `ENC_IRON_KING_INTRO` — в кавычках (запятые в тексте).
- **Тесты:** `tests/test_progression.gd` (группа `progression`, **24 теста** — XP: пороги 0/5/6/15/16/29/30/100, базовый XP всех типов, два уровня → две записи по возрастанию, cap 30, no-op amount≤0, порядок героев, победа/элита/выживание/не-финальная стадия, XP за взятие через apply_move (+жатва, превращённая пешка, process_progression=false), черновики не разрешаются в apply_move; черновики: 3/2/1+пропуск при 0 кандидатов, никогда закрытые/взятые, детерминизм сидов, select_cards 3 из 5, расширение по подвигу (ach_first_capture → pawn_bayonet), resolve_pick — всем 8 пешкам+герою/очередь/пропуск+DraftSkipped, будущее превращение) + `tests/test_content.gd` **+10 тестов встреч** (итого 20): все 11 валидны + отклонения (XP-пассивка/Феникс/Рубеж врагу, несуществующая цель, не тот герой, дубль, битый FEN, отсутствующий ENC_-ключ, 1 фаза у босса, xp_bonus, нехватка встречи, битый JSON). Пути: `user://test_progression_*` (уборка в `_teardown`).

**Как проверено:**

- `godot --headless --path . --script res://tests/run_tests.gd` → **174 passed, 0 failed** (exit 0).
- `-- --full` → **174 passed, 0 failed** (exit 0, deep perft — перф не затронут: XP/черновики не входят в `_apply_in_place`).
- `-- --filter=test_progression` → 24 passed; `-- --filter=test_content` → 20 passed.
- `godot --headless --path . --script res://tools/validate_content.gd` → exit 0: «OK: контент валиден — героев: 6, способностей: 30, подвигов: 11, встреч: 11, ключей локализации: 134».
- Старые 140 тестов (chess/abilities/meta/content) — зелёные (правки аддитивны: старые тесты проверяют наличие событий через `.has()`, а не счётчик; тесты повторений без взятий XP не затрагивают).
- `user://` после прогонов чист (test-файлы удаляются; `profile.json` не создаётся).

**Найденные баги/нюансы (выучены):**

- XpSystem НЕ может импортировать Rules (class_name-цикл: Rules → XpSystem → Rules) — оркестрация взятия живёт в `Rules._apply_capture_progression`, XpSystem знает только GameState/GameEvents.
- `add_xp` при `amount <= 0` не должен создавать запись героя (иначе «фантомные» герои в `heroes` без XP) — no-op с возвратом текущего состояния.
- Тест «будущее превращение» на FEN с взятием короля (e7xd8=Q) даёт пат после хода (у чёрных не остаётся короля; `is_square_attacked(-1)` безопасно возвращает false) — на проверку способностей не влияет, но состояние не «чистое»; учтено в комментарии теста.

**Решения (зафиксированы):**

- Соглашение ENC_-ключей: ID без `act1_`, upper (act1_pikemen → `ENC_PIKEMEN_NAME`); фаза N → `ENC_<BASE>_PHASE<N>_NAME`; интро: фаза 1 → `ENC_<BASE>_INTRO`, N>1 → `ENC_<BASE>_PHASE<N>_INTRO` (по примеру 14.1). Валидатор проверяет принудительно.
- `ai_time_limit_ms` — опциональное поле фазы (целое > 0); у босса в фазе 2 — 1200. Для M4 (лимит времени хода ИИ) — задокументировано в контрактах.
- Групповая цель `all_*` валидируется как «хотя бы одна фигура типа ЛЮБОГО цвета»; клеточная — «клетка занята + герой способности == типу фигуры».
- `xp_bonus` применяется ТОЛЬКО при `is_final_stage=true` (прогрессия встречи, не фазы; M5 передаёт флаг).
- Детерминизм черновиков: сид включает signature открытых способностей — открытие новой способности между постановкой и формированием черновика меняет предложение (легально по 5.3); повторное формирование с тем же `draft_counter` — нет.
- `DraftService.resolve_pick` с пустым ability_id — ПРОПУСК (skipped + DraftSkipped), не ошибка; вызывающий код (M5) вызывает его при 0 кандидатов.
- Черновики не разрешаются в `apply_move` (только станят в очередь) — выбор делается явным `resolve_pick` (UI/раннер, M5).

**Открытые вопросы (к приёмке M3B):**

- Блокирующих нет: зафиксированные решения — следствия промпта/спека (5.2/5.3/7.3/9.1/13.7/14.1); если какую-то трактовку нужно иначе — скажите на приёмке.

**Дальше:** приёмка M3B → M4 — «ИИ» (`prompts/M4_ai.md`): AI-профили (recruit/regular/veteran/elite/boss), `ai_time_limit_ms` фаз босса, ход ИИ через те же `Rules.get_legal_moves`/`apply_move` (без прогрессии/триггеров где нужно). Затем — M5 (EncounterRunner, карта, run.json, сохранение).

### 2026-12-24 — M3A «Данные и мета» (принят, коммит `47c5a63`)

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

