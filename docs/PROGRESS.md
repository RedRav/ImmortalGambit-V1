# Журнал разработки «Гамбит Бессмертных»

Обновляется после каждого принятого этапа (Qwen пишет запись, человек проверяет). Файл прикладывается к контексту Qwen на каждом этапе.

## Текущее состояние

- **Следующий этап:** все этапы M0–M8 завершены и приняты — **MVP ГОТОВ**
  (приёмка M8 — 2026-12-26; вердикт баланса подтверждён человеком:
  veteran 35% — цель, elite 25% — принято как отклонение).
- **Принято этапов:** 12 (M0 — 2026-12-22, коммит `34910dd`; M1 — 2026-12-22, коммит `0fc3196`; M2 — 2026-12-23, коммит `d9a3a7b`; M3A — 2026-12-24, коммит `47c5a63`; M3B — 2026-12-24, коммит `be19e0f`; M4 — 2026-12-24, коммит `75311c3`; M5 — 2026-12-24, коммит `0bf617c`; M6A — 2026-12-25, коммиты `7c42944` + `8e1cf05`; M6B — 2026-12-25, коммит `0635fa6` + фиксы ручной проверки `9ce7e55` + `7afdbc7` + `4852028` + `c857da4`; M6C — 2026-12-25, коммит `ff58ee7` + фиксы ручной проверки `82bcf2a`/`7c94649`; M7 — 2026-12-26, коммит `e6b23a3` + фиксы ручной проверки `f308bcb`/`65fa1ff`/`6f17b5d`/`9c5d9f2`; M8 — 2026-12-26, коммиты `3d8e3b9`+`48896a4`+`a8391f3`+`025eefa`+`c69fb69`+`3b79ce4`+`ef3aadc`).
- **Последний зелёный прогон тестов:** 2026-12-26 — `260 passed, 0 failed`
  (`godot --headless --path . --script res://tests/run_tests.gd`, exit 0;
  валидатор `tools/validate_content.gd` — exit 0, 0 warnings: 6 героев /
  30 способностей / 11 подвигов / 11 встреч / 287 ключей локализации;
  headless-сценарий `tests/probe_ui_nav.tscn` — 69/69 OK (720p и 1080p),
  0 failures; packaged smoke (Windows exe): headless exit 0 (единственное
  предупреждение — документированный exit-leak аудио-драйвера, гонка
  Dummy Godot 4.8, see M7), ОКНО — 0 ошибок/0 предупреждений;
  `tests/probe_perf.tscn` (оконный, M8) — FPS 113.3–120.0, отклик 1–2 мс,
  загрузка «В бой»→доска 57 мс, тёплая 15–16 мс / холодная 488 мс (чистый
  прогон после перезагрузки, dGPU восстановлен; TDR-эпизод задокументирован),
  память 80 МБ — balance_report M8.7;
  CLI-симулятор `--seeds=1..20 --policy=random|greedy|strong` — exit 0,
  0 ошибок (M8.6); баланс-инструмент `tools/balance_boss.gd` — матрица M8.3).

## Этапы

| Этап | Файл задачи | Статус | Коммит | Кратко |
|---|---|---|---|---|
| M0 | `prompts/M0_skeleton.md` | принят | `34910dd` | Каркас: project.godot, autoload-заглушки, константы, тест-раннер, check-скрипты, README/CREDITS |
| M1 | `prompts/M1_chess_core.md` | принят | `0fc3196` | Ядро правил: состояние, генерация/применение ходов, FEN, perft, 25 тестов |
| M2 | `prompts/M2_abilities.md` | принят | `d9a3a7b` | Реестр 30 способностей, хуки правил, 72 теста способностей |
| M3A | `prompts/M3A_data_and_meta.md` | принят | `47c5a63` | Данные (heroes/abilities/achievements/ru.csv), валидатор, Profile, движок подвигов, ProfileService, 39 тестов |
| M3B | `prompts/M3B_progression_encounters.md` | принят | `be19e0f` | Прогрессия (XpSystem, DraftService), 11 встреч акта I (данные+валидация), +34 теста |
| M4 | `prompts/M4_ai.md` | принят | `75311c3` | ИИ: профили/evaluator/search/AIService (7.2/8.1–8.5), фикс swap-отката, 13 тестов, замеры (balance_report.md) |
| M5 | `prompts/M5_run_layer.md` | принят | `0bf617c` | Слой забега: RunState/карта/выбор встреч/EncounterRunner, SaveService (run.json), CLI-симулятор, 28 тестов, замеры (balance_report.md) |
| M6A | `prompts/M6A_ui_shell.md` | принят | `7c42944`+`8e1cf05` | UI-оболочка: тема/компоненты (UiTheme/UiFactory/AbilityCard/XpBar/AssetCatalog/AbilityText), App/Settings/AudioService, меню/настройки/справка/арсенал + заглушки, бейдж «Новое» до просмотра, +74 ключа UI_*, тесты ui_smoke (8) |
| M6B | `prompts/M6B_ui_map_battle.md` | принят | `0635fa6`+`9ce7e55`+`7afdbc7`+`4852028`+`c857da4` | Карта и бой: presentation-слой (BoardView/PieceView/PieceArt/DragLean/BoardInputController/BattleController-каркас), экран карты (6 этажей, узлы, герои), бой (брифинг+доска+HUD), AbilityTooltip/HeroCard, AssetCatalog.piece_texture, hotkeys F5–F9, +54 ключа UI_* (262), тесты ui_smoke +7 (233), probe +20 (40) |
| M6C | `prompts/M6C_ui_overlays_results.md` | принят | `ff58ee7`+`82bcf2a`+`7c94649` | Оверлеи и итоги: BattleController FSM 13.7 (единый конвейер, AI через AIService, ортогональная пауза), DraftOverlay/UnlockOverlay/PauseMenu/BattleResult (кодом), RunResult (удаление run.json), resume без брифинга, RunState unlock_log («Новое!» run-scoped), F5/F6 полный конвейер, +25 ключей UI_* (285), тесты 239, probe 65 |
| M7 | `prompts/M7_juice_sound.md` | принят | `e6b23a3`+`f308bcb`+`65fa1ff`+`6f17b5d`+`9c5d9f2` | Отдача, звук, ассеты: Juice (частицы/тряска/виньетка/вспышки), AudioService (пул 16/варианты/лимитер/кроссфейд), генератор плейсхолдеров (~100 файлов), матрица 12.3 (16 строк), наклон 12.4, 9-slice UI, Space ×3, +11 тестов (250), probe 69; фикс ручной проверки `f308bcb`: справка по фигуре 11.2 (PieceHelp) + видимость трат способностей (+5 тестов, 255) + `65fa1ff`: показ справки по ПКМ/F1 (без наведения — решение человека) + `6f17b5d`: вертикальный текст панели (AUTOWRAP_OFF; +1 тест, 256) + `9c5d9f2`: ошибка «некорректная цель 'all_queens'» (match раннера ↔ GROUP_TARGET_TYPES; +2 теста, 258) |
| M8 | `prompts/M8_stabilization.md` | принят | `3d8e3b9`+`48896a4`+`a8391f3`+`025eefa`+`c69fb69`+`3b79ce4`+`ef3aadc` | Фиксы поиска (таймер каждый узел; частичный уровень), баланс (7 раундов, матрица 25 прогонов; финал: veteran глубина 3, босс {q2, бюджет 800}; хаос harness задокументирован; вердикт: veteran 35% — цель, elite 25% — отклонение −10 п.п.), перф-зонд (FPS 120, отклик 2 мс, загрузка 57 мс), экспорт Windows+Linux single-file (3 корня packaged-проблем), аудит 16.5, симуляции 300+ прогонов 0 ошибок, тесты 260 |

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

**M5 (слой забега, `core/run/`, `autoload/SaveService.gd`, `tools/simulate_run.gd`):**

- **`RunState` (`core/run/run_state.gd`, class_name, RefCounted):** состояние
  забега (10.4/14.3). `new_run(run_seed)` — 16 узлов (`MapGenerator.generate`),
  6 героев `{xp: 0, level: 1, abilities: []}` (способности выдаёт
  `prepare_stage` из профиля), `seed_value`, `draft_counter`, `run_stats`/
  `encounter_stats`, пустой `battle_snapshot`. Версии: `VERSION = 1`;
  `RESULT_WON`/`RESULT_LOST`; frontier-модель (10.4): `enter_node(id)` —
  прочие available → unvisited («назад нельзя»); `complete_node(id)` — дети →
  available, сиблинги этажей ≤ текущего → unvisited, узел tier==boss →
  finished won; `get_available_nodes`/`get_node`/`get_current_node`/
  `is_finished`/`mark_finished(result)`/`clear_battle_snapshot`/`clone`.
  `to_dict()/from_dict(data)` — JSON-совместимый round-trip (версию НЕ
  проверяет — это делает SaveService). Поля: `nodes` (id → {id/floor/index/
  tier/state/next/encounter_id}), `encounter_assignments` (String → String),
  `visited_path`, `current_node_id` (String `""` — отклонение от «-1» промпта),
  `heroes` (String → {xp/level/abilities}), `battle_snapshot`. Отклонение:
  `run_stats` дублируется на верхнем уровне `to_dict` (переживает очистку
  снимка после итогов) И внутри `battle_snapshot` (14.3).
- **`MapGenerator` (`core/run/map_generator.gd`, class_name, статический):**
  `generate(seed_value) -> {"nodes": [{id, floor, index, tier, next: [ids]}]}`
  (10.1–10.3): этажи `[1, 3, 4, 4, 3, 1]`, id `f<этаж>_<индекс>`, tier: этаж 3
  (индексы 1–2) — elite, этаж 5 — boss, остальные regular. Детерминизм:
  `map_rng = hash("%d|%s" % [seed, "map"])` (локальный RNG, глобальный randi()
  запрещён). Рёбра (10.2): шаги 1–3 (базовые) → ФИКС-ПРОХОД инварианта
  «2–3 исходящих» (минимальный валидный таргет; окно исчерпано → перенос
  ребра-донора d<i на j0±1) → шаг 4 (доп. рёбра p=0.45, только добавление,
  cap 3) → шаг 5 (этаж 0 → все узлы этажа 1; этаж 4 → босс). Инварианты:
  входящие ≥ 1 (кроме старта), исходящие ≥ 1 (кроме босса), достижимость из
  старта и к боссу, монотонность, этажи 1–3: 2–3 исходящих. Отклонение:
  «2–3 варианта» математически недостижимо для n≥m (нижняя граница
  max(0, n−m+1) узлов степени 1) — генератор максимизирует варианты;
  фактический профиль: этаж 0 → 3, этаж 1 → 2–3, этаж 2 (4→4) → ровно 1 хвост
  (2,2,2,1), этаж 3 (4→3) → ровно 2 хвоста (2,2,1,1), этаж 4 → по 1, босс → 0.
  Тесты проверяют документированные нижние границы. ЧИСТЫЙ КЛАСС (без
  контента/autoload-ов).
- **`EncounterPicker` (`core/run/encounter_picker.gd`, class_name, статический):**
  `assign_encounters(seed_value, map) -> {node_id: encounter_id}` (7.3–7.4).
  Пулы захардкожены по 7.3 (POOL_REGULAR 4 / POOL_VETERAN 3 / POOL_ELITE 2;
  ContentDB не нужен). Алгоритм: этаж 0 — `act1_militia`; этажи 1–2 — ОБЩИЙ
  отложенный мешок regular-пула, при исчерпании перетасовка БЕЗ встреч
  текущего этажа (этаж 2 = все 4 regular; внутри этажа без повторов);
  этаж 3 — узлы tier==elite → перестановка elite-пула, остальные → veteran;
  этаж 4 — очередь [неиспользованный veteran] + regular-перестановка + militia
  (filler, defensive — при текущих пулах не срабатывает); этаж 5 —
  `act1_iron_king`. Детерминизм: `encounter_rng = hash("%d|%s" % [seed,
  "encounter"])`; обход узлов — по возрастанию index. Назначение фиксируется
  при создании забега и живёт в `encounter_assignments` (run.json).
- **`EncounterRunner` (`core/run/encounter_runner.gd`, class_name, RefCounted):**
  драйвер боя (4.3/5.2–5.3/9.1/13.8/14.3). `_init(profile)` — профиль
  duck-typed (`get_unlocked_for_hero`/`evaluate_event`/
  `drain_unlock_notifications`; null → черновики пропускаются).
  `prepare_stage(run_state, encounter_id, stage_index, content,
  carry_stats=null) -> GameState` — GameState из phase FEN + способности
  героев (run_state.heroes) + `enemy_upgrades` (ГРУППИРОВКА по цели — один
  `set_piece_abilities` на фигуру, т.к. выдача ЗАМЕНЯЕТ список; цели: клетка
  или `all_*` — только ЧЁРНЫЕ фигуры; `piece.square`, НЕ uid) + параметры
  стадии (ply/лимит 100/повторы — заново) + battle_snapshot. `carry_stats` —
  переносимая статистика встречи (фаза 2 босса/восстановление: white_losses и
  promoted_to_queen НАКАПЛИВАЮТСЯ). `after_move(run_state, stage, events)` —
  взятия (RunStats + `evaluate_event("white_capture")`; чёрный берёт белого —
  EncounterStats + `queen_captured_count`) и превращения (белое — RunStats;
  чёрное — статистика забега НЕ меняется). `finish_stage(run_state, stage,
  content, pick_policy=Callable()) -> {outcome: "stage_advance"|"encounter_won"|
  "run_lost", next_stage_index, unlocks, resolved_drafts, xp_events}` —
  порядок 13.8: XP (`award_victory`: clear_xp фазы; xp_bonus ТОЛЬКО финальной
  стадии) → синхронизация героев → подвиг `encounter_won` (ТОЛЬКО финальная
  стадия; босс — вложенный контекст `boss {white_piece_counts,
  queen_captured_count}` с позицией ФИНАЛА) → drain уведомлений → черновики →
  `complete_node` (черновики ДО complete_node — сид использует current_node_id,
  9.1). `STATUS_BLACK_WON` (мат И ЛЮБАЯ ничья — 4.3) → `mark_finished("lost")`.
  `resolve_pending_drafts(run_state, stage, content, pick_policy) -> Array` —
  очередь pending_drafts (HERO_ORDER); кандидаты = открытые MINUS взятые;
  `draft_seed(run_seed, current_node_id, stage_index, draft_counter,
  unlocked)`; `draft_counter += 1` на КАЖДЫЙ черновик (включая пропуск).
  `restore_stage(run_state, content) -> GameState` — из battle_snapshot (14.3:
  «Продолжить» — с начала ТЕКУЩЕЙ фазы): откат героев/run_stats/draft_counter
  к снимку + prepare_stage с переносом статистики. `ai_seed_for(run_seed) =
  hash("%d|%s" % [seed, "ai"])`. ЧИСТЫЙ КЛАСС (без autoload-ов/сцен).
- **`battle_snapshot` (14.3; пишется `prepare_stage` на входе в узел и в
  начале КАЖДОЙ стадии, включая фазу 2 босса):** `{encounter_id: String,
  stage_index: int, heroes: {String → {xp, level, abilities: [String]}},
  ai_seed: int, encounter_stats: {...}, run_stats: {...}, draft_counter: int}`.
  `draft_counter` добавлен (отклонение): детерминизм сидов черновиков при
  восстановлении (5.3). `JSON.parse` возвращает float для чисел — потребители
  (`restore_stage`/`from_dict`) приводят типы сами (int()).
- **`SaveService` (autoload, РЕАЛИЗАЦИЯ):** `user://run.json` (14.3; один слот
  в MVP). `save_run(run_state) -> bool` — атомарно (run.json.tmp → rename;
  ошибка записи/rename — старый файл не повреждается, tmp удаляется).
  `load_run() -> RunState|null` — нет файла → null; повреждён (не-JSON / корень
  не объект) → rename `run.corrupt.<timestamp>.json` (коллизия → `_2`) + null;
  `version != RunState.VERSION` → понятное сообщение + null, БЕЗ переименования
  (файл может прочитать будущая версия). `delete_run()`; `finish_run(run_state)`
  = save с флагом finished; `has_run()`; `set_run_path_for_tests(path)`.
  run.json НЕ зависит от profile.json (разные файлы).
- **`Rules.refresh_outcome(state, events=[])` (АДДИТИВНО к M1–M4):** публичный
  перепроверка исхода после ВНЕШНЕГО изменения состояния не через `apply_move`
  (выдача способности из черновика ПОСЛЕ хода: карта атак меняется доп.
  атаками, но status устаревает — чёрные могут потерять все ходы при
  status=ONGOING). Повторения НЕ пересчитываются (позиция уже учтена в
  `apply_move`), триггеры не переигрываются (счётчики авторитетны). Нужен
  симулятору (и будущему UI-цикла боя).
- **`RunSimulator` (`core/run/run_simulator.gd`, class_name, RefCounted) +
  `tools/simulate_run.gd` (CLI):** полный цикл забега (15.6–15.7):
  `RunSimulator.new(content, profile=null, save_service=null,
  ai_params_override={})` — зависимости внедряются (profile/save duck-typed;
  override: node_budget/quiescence/max_depth/time_limit_ms — быстрый режим
  тестов). `simulate_run(run_seed, policy, opts={}) -> {won, stages, moves,
  nodes_visited, achievements, errors, finish_result, last_end_reason,
  captures, queen_captured, promotions, last_encounter_white_losses}`.
  Политики белых: `random` — равномерно по легальным (`sim_rng = hash(seed,
  "sim")`); `greedy` — 1-ply с ПОЛНОЙ оценкой `Evaluator` (оценка с точки
  зрения ЧЁРНЫХ, берётся со знаком минус; статусные ходы ±MATE_SCORE; ничьи —
  первый легальный в порядке генерации). Узлы: greedy — сначала elite, затем
  меньший index.
  Черновики: greedy — первая карта. Чёрные — `Search` (params_for ai_profile
  встречи + overrides; `ai_seed = hash(run_seed, "ai")`; лимиты:
  `ai_time_limit_ms` фазы иначе DEFAULT 1500; encounter_id в limits).
  Сохранения: вход в узел + начало каждой стадии + после встречи + итог.
  Статистика профиля: runs_started/runs_finished/runs_won/bosses_defeated.
  CLI: `--seeds=a..b|N`, `--policy=random|greedy`, `--profile=new|full`
  (new — 18 способностей/0 подвигов; full — все подвиги открыты),
  `--sandbox` (по умолчанию; `user://test_sim_*`, уборка после)/`--no-sandbox`
  (реальные пути); exit 0 (все прогоны завершены, ошибок нет)/1. ВНИМАНИЕ:
  файлы песочницы общие — два одновременно запущенных симулятора конфликтуют
  (профиль «просачивается»); запускать последовательно.
- **Тесты (группа `run`, `-- --filter=test_run`; всего 28):**
  `tests/test_run_map.gd` (2 теста × 1000 сидов: инварианты карты —
  размеры/монотонность/входящие/исходящие-нижние-границы/достижимость/
  детерминизм; правила picker'а — этажи 0/5 фиксированы, этаж 2 = все 4
  regular, внутриэтажные без повторов, elite-узлы → elite-пул, детерминизм);
  `tests/test_run_battle.gd` (15: RunState new_run/переходы/round-trip/
  негативные пути; prepare_stage — группировка upgrades (ладья/пешки),
  militia; порядок победы — elite-разблокировка ДО черновиков (кастомный
  контент); фазы босса + подвиги по финальной позиции; snapshot restore
  (текущая фаза, не вся встреча); `ach_queen_fallen` ± Феникс (сценарий
  взятия ферзя + возврата на a1); поражение сохраняет профиль; превращения
  (белое — статистика, чёрное — нет); быстрый симулятор (new + full,
  детерминизм, реальные user:// не тронуты)); `tests/test_run_save.gd`
  (11: round-trip to_dict (нормализация JSON-float), перезапись + нет .tmp,
  ошибка записи сохраняет старый файл, corrupt → rename (не-JSON / корень не
  объект), версия → null БЕЗ rename, нет файла → null, delete, флаг finished,
  battle_snapshot переживает round-trip, независимость от profile.json).
  Пути: `user://test_run_*`/`test_sim_*` (уборка в `_teardown`/`_cleanup`).
- **Грабли Godot 4.8 (новые, M5):** `set_piece_abilities(target)`: target
  0..63 с занятой клеткой = КЛЕТКА, иначе UID — bare uid < 64 молча апгредил
  бы фигуру на `board[uid]` (передавать `piece.square`). FEN: первое поле =
  8-я горизать (`P7/8/...` — пешка НА a8 → «pawn on rank 8»). `JSON.parse` →
  float для всех чисел (round-trip сравнение — с нормализацией). Хелперы,
  возвращающие Variant — `var x :=` не выводится (явный `: Variant`).
  Статус устаревает после выдачи способностей вне apply_move —
  `Rules.refresh_outcome`.

### M6A — UI-оболочка (коммиты `7c42944` + `8e1cf05`)

- **`autoload/App.gd` (autoload):** тема на root; `goto_scene(имя|путь,
  params)` / `go_back()` / `back_or_menu()` — смена сцены ОТЛОЖЕНА
  (`call_deferred`): goto_scene может вызываться из `_ready` текущей сцены
  (boot → меню), когда root «занят» добавлением — немедленный
  `change_scene_to_file` падает с ошибкой busy (проверено); сигнал
  `scene_changed(label)` эмитится после фактической смены; `last_scene_path` /
  `pending_params` ставятся синхронно; `take_params()` — одноразовые параметры
  (сцена читает в своём `_ready`); `parse_seed(text)` — число или строка →
  hash; `start_new_run(seed)` / `continue_run()` / `has_unfinished_run()`
  (SaveService).
- **`core/meta/profile.gd` + `autoload/ProfileService.gd` (ДОПОЛНЕНИЕ M6A):**
  `Profile.new_abilities` — способности, открытые, но ещё не просмотренные в
  Арсенале (бейдж «Новое», 11.8); `mark_ability_new(id)` /
  `mark_ability_seen(id) -> bool`; сериализация `to_dict`/`from_dict`
  (аддитивное поле — версия 1 сохранена, старый файл без ключа → пустой
  список; дубли/пустые ID отбрасываются). `ProfileService`: `evaluate_event`
  дополняет список выданными способностями (перед записью файла);
  `is_ability_new(id)` / `get_new_abilities()` / `mark_ability_seen(id)`
  (снять бейдж + запись файла + сигнал `ability_seen`; повторный вызов —
  no-op); `reset_profile` очищает список. Бейдж переживает перезапуск —
  активен, пока способность не просмотрена (решение M6A).
- **`autoload/Settings.gd` (autoload, РЕАЛИЗАЦИЯ):** `user://settings.cfg`
  (ConfigFile; запись СРАЗУ при set_setting); ключи: громкости
  master/music/sfx/ui (дефолты 80/60/80/70), полноэкранный режим,
  «Уменьшить движение», координаты, скорость анимаций (100%/150%), язык
  (MVP — только ru); clamp/нормализация + сигнал `settings_changed`;
  `apply_to_audio()` — шины Master/Music/SFX/UI (отсутствующая шина — пропуск);
  `ensure_localization()` (ПУБЛИЧНЫЙ) — регистрация ru в TranslationServer:
  в Godot 4 `res://localization` НЕ загружается автоматически, а
  `ResourceLoader.load("res://localization/ru.csv")` НЕ резолвится в рантайме
  (remap импорта не применяется к translation-файлам; и source-путь, и uid
  падают) — грузится dest-файл `ru.ru.translation` (OptimizedTranslation,
  locale="ru" выставляет импортёр) → `add_translation` → `set_locale`;
  вызывается из `_ready` + при смене KEY_LANGUAGE; `set_path_for_tests(path)` /
  `reload_from_disk()` — тесты. Window mode — при смене настройки.
- **`autoload/AudioService.gd`:** создание шин Music/SFX/UI (send=Master;
  `AudioServer.add_bus()` возвращает void — индекс = `bus_count - 1`) +
  подписка на `Settings.settings_changed`; `play_sfx(name)` — no-op заглушка
  (реальные звуки — M7). UI-звуки M6A: `ui_click`/`ui_hover`/`ui_back` через
  `UiFactory.play_ui_sound`.
- **`ui/theme/ui_theme.gd` (UiTheme, static):** палитра 12.1; StyleBox-билдеры
  (панели/кнопки 5 состояний/карточки/XP-бары/вкладки) — StyleBoxFlat
  (масштабируется без 9-slice; текстурные 9-slice — M7 с ассетами, 12.2);
  `build_theme()` — `default_font_size = 16` (основной текст ≥ 16 px, 12.1);
  `font_title`/`font_body` — встроенные PixelifySans (заголовки) / Rubik
  (текст), оба OFL, кириллица подтверждена; fallback — дефолтный шрифт Godot.
  Отклонение от 12.2: 9-slice-текстур — M7 (ассетов ещё нет).
- **`presentation/asset_catalog.gd` (AssetCatalog):** `texture_for(path)` —
  файл отсутствует → процедурный плейсхолдер 32×32 (кэшируется); без падений.
- **`presentation/ability_text.gd` (AbilityText):**
  `format_description(key, params)` — ручная замена `{key}`
  (`String(TranslationServer.translate(...))` — в 4.8 translate ведёт себя
  как StringName, subscript падает); неизвестный параметр — плейсхолдер.
- **`ui/components/ui_factory.gd` (UiFactory):** билдеры контролов
  (button/label/title_label/panel/background/modal_overlay) +
  `play_ui_sound(name)` (ui_click/ui_hover/ui_back через AudioService).
- **`ui/components/ability_card.gd` (AbilityCard extends PanelContainer):**
  открытая/закрытая (силэт + «Открывается подвигом: {название}» + условие);
  бейджи «Открыто»/«Новое» («Новое» — до просмотра: `is_new` из
  ProfileService; наведение 0,5 с → сигнал `card_viewed`; `set_new(value)` —
  живое обновление без пересборки); фокус/клик/Enter; сигналы `card_clicked` /
  `locked_card_clicked` / `card_viewed`.
- **`ui/components/xp_bar.gd` (XpBar extends ProgressBar):** наложенная
  метка (у ProgressBar НЕТ свойства `text`) + `label_text()`.
- **Сцены:** boot (tr-заголовок + guarded-переход); main_menu (seed-поле
  число/строка → hash; «Случайный seed» — ЯВНЫЙ `_refresh_seed_info()`:
  программная установка `LineEdit.text` НЕ эмитит `text_changed` в Godot 4.8;
  overwrite-подтверждение; «Продолжить» по валидному run.json; сводка профиля
  «Подвиги: X/11 · Способности: Y/30» по сигналам ProfileService); settings
  (4 слайдера, 3 CheckButton, OptionButton скорости/языка; двухступенчатый
  сброс: предупреждение → ввод «СБРОС» (case-insensitive); run.json НЕ
  удаляется); help (правила, отличия от шахмат, все 30 способностей по
  HERO_ORDER с отметкой открыта/закрыта, управление 11.2 — 9 строк,
  мета-прогресс; прокрутка); arsenal (СТРОГО 11.8: верхняя панель — 4
  счётчика из профиля; вкладка «Способности» — 6 переключателей героев,
  5 карточек в порядке `ability_pool`, закрытая → вкладка «Подвиги» +
  подсветка 0,2 с (tween + `ScrollContainer.ensure_control_visible`),
  счётчик «Открыто Y из 30» + подсказка про черновики; вкладка «Подвиги» —
  11 строк в порядке 6.8, награда всегда, печать «Выполнено» золотом;
  клавиатура Tab/стрелки/Enter/колесо, видимый фокус); заглушки map/battle/
  run_result (надпись + «В меню» → `back_or_menu`). UI НЕ хранит копию
  профиля/забега (данные только из ProfileService/ContentDB/SaveService).
- **Локализация:** +74 ключа `UI_*` в ru.csv (итого 208); все строки через
  `tr(key)` — русских литералов в `.gd` нет (кроме debug-логов/комментариев);
  `ContentDB._validate_localization` расширена: рекурсивный скан res://scenes,
  ui, presentation, autoload на любой закавыченный литерал `"UI_*"` (ключи
  передаются через массивы/хелперы — строгий `tr("...")`-regex давал ложные
  «лишний ключ»); хелперы `_scan_ui_keys_in_dir`/`_scan_ui_keys_in_file`.
- **Тесты (группа `ui_smoke`, `-- --filter=ui_smoke`; всего 8):** все .tscn
  (scenes/ui) загружаются + инстанцируются; все UI-скрипты компилируются;
  UI_*-ключи из скана есть в ru.csv (тот же regex, что у валидатора);
  Settings — дефолты + clamp + round-trip (`set_path_for_tests`, файл
  `user://test_ui_settings.cfg`, уборка в `_teardown`); AssetCatalog —
  плейсхолдер; Theme/AbilityText/XpBar. `tests/probe_ui_nav.tscn` —
  headless-аналог ручного сценария (Driver — вложенный класс Node на root,
  переживает смену сцен; 20 проверок). test_content.gd: счётчик ключей
  134 → 208. test_meta.gd: +3 теста бейджа «Новое» (lifecycle/сигнал/файл,
  persist+reset, round-trip+терпимость; всего 226).
- **Грабли Godot 4.8 (новые, M6A):** `AudioServer.add_bus()` — void (индекс =
  `bus_count - 1`); `StyleBoxFlat` — `border_width_*` свойства (сета нет);
  `ScrollContainer.ensure_control_visible` (у Control нет `ensure_visible`);
  `TranslationServer.translate` → обёртка `String()`; `super()` в `_init` у
  нативных родителей (PanelContainer/ProgressBar) — ошибка «virtual function
  hasn't been defined»; программный `LineEdit.text` НЕ эмитит `text_changed`
  (микро-пробник: fired=0; пользовательский ввод — эмитит);
  `change_scene_to_file` из `_ready` сцены → «Parent node is busy» →
  call_deferred; `var x :=` от Variant-выражения — parse error; `quit()` —
  только SceneTree (в сценах `get_tree().quit()`); `.uid` генерировать через
  `--import` (созданные позже скрипты его не имеют).

### M6B — Карта и бой (коммит `0635fa6`)

- **`presentation/piece_art.gd` (PieceArt, static):** процедурный пиксель-арт
  фигур (12.1–12.2): `ART_SIZE=20` / `TEX_SIZE=40` (пиксель карты = блок 2×2);
  симметричные фигуры — половины СТРОГО по 10 символов (`HALF_MAPS`, зеркалят-
  ся кодом), конь — полные 20-символьные строки (`FULL_MAPS`, смотрит влево);
  символы `.MSA` + автоматический контур `D` (прозрачный пиксель у тела);
  `pixel_map(type)` / `build_image(type, white)` / `texture(type, white)`
  (кэш); неизвестный тип — пустая карта + push_warning (без падения).
  Палитры: белые M=#f2e8d5 S=#b9a78c A=#d9a441 D=#15121a; чёрные
  M=#2b2630 S=#15121a A=#c44545 D=#15121a (UiTheme).
- **`presentation/asset_catalog.gd` (AssetCatalog, ДОПОЛНЕНИЕ):**
  `piece_path(type, white)` = `res://assets/pieces/{w,b}_{type}.png`;
  `piece_texture(type, white)` — файл-first, нет файла → силуэт PieceArt
  (кэш). Контракт M7: кладём PNG 40×40/48×48 по пути — замена без правок кода.
- **`presentation/board_view.gd` (BoardView extends Control):** `BOARD_PX=640`,
  `CELL=80`; ЧИСТЫЕ статические функции координат (0=a1…63=h8; экран y вниз,
  (0,0)=a8): `square_to_pos` (вне доски → (-CELL,-CELL)), `square_to_rect`,
  `pos_to_square` (hit-test, вне доски → -1); `marker_rank`/`marker_kind`
  (приоритет маркера цели: swap > special > capture > normal — форма != цвет,
  11.6); `render(state)` (фигуры/след последнего хода/шах короля),
  `set_move_highlights` (точка/кольцо/ромб+иконка/две стрелки),
  `set_selected_square` (золотая рамка + подъём 6px), `set_hover_square`,
  `set_focus_square`, `flash_invalid` (красная вспышка), `piece_view_at(uid)`;
  координаты a–h/1–8 — Label-узлы (не draw_string), видимость из
  `Settings.KEY_SHOW_COORDINATES` при render; пипсы использований — рисует
  PieceView внизу клетки (per_piece: ленивый счётчик, нет записи = 1;
  per_side: строгий, выдача = 1; passive — без пипсов). Рамка BOARD_FRAME
  (#2A1F2D) рисуется СЦЕНОЙ (ColorRect (32,32) 656×656) — поле ровно в (40,40).
- **`presentation/piece_view.gd` (PieceView extends Control):** явный размер
  80×80 (ВНЕ контейнеров Control НЕ наследует размер автоматически!);
  тень + основной TextureRect (Nearest, STRETCH_SCALE);
  `set_selection_lift` / `begin_drag` / `set_drag_center` / `return_to_cell`
  (подъём 6px / наклон / возврат; флаг `_returning` гасит конфликт lift-твина
  и возврата).
- **`presentation/drag_lean.gd` (DragLean, RefCounted, static — 12.4):**
  `smooth_velocity` (lerp с alpha = 1-exp(-dt/0.05)), `offset_for`
  (clamp(v*0.035, ±8 px)), `rotation_for` (clamp(v.x*0.00035, ±0.10 рад)),
  `frame_values` (reduce_motion → offset/rotation = 0, 11.6). Состояние
  (v_smooth) хранит контроллер ввода.
- **`presentation/board_input.gd` (BoardInputController extends Control):**
  КОНТРАКТ M6C — контроллер НЕ вызывает apply_move и НЕ мутирует GameState,
  только сигналы: `move_requested(from, to, ability_id, promotion)`,
  `selection_changed(from_square)`, `info_requested(piece)` (ПКМ/F1),
  `hover_piece(uid)`. API: `setup(board)` / `set_state(state)` /
  `set_input_enabled(bool)` / `set_interactive_color(color)` /
  `has_selection()` / `resolve_move(from, to, ability_id, promotion) -> Move`
  (Rules.apply_move валидирует ход среди легальных по from/to/piece_uid/
  promotion/ability_id — реконструкция по 4 полям сигнала НЕ проходит;
  resolve_move ищет точный Move в кэшированном списке легальных). Ввод —
  ЕДИННЫЙ контроллер на drag-and-drop И click-click (11.4): захват (подъём,
  scale 1.08, тень, звук pickup), наклон по DragLean, легальные клетки —
  курсор-указатель/нелегальные — forbidden + красная вспышка, отпускание на
  легальной → move_requested; клик-клик: выбор/смена/снятие; ПКМ/Esc — отмена;
  клавиатура: Tab/стрелки (видимый фокус)/Enter/Esc; оверлей превращения —
  4 фигуры (Q/R/B/N, `PROMOTION_ORDER`), клавиатура, состояние НЕ меняется до
  выбора, Esc/клик вне — отмена; `set_interactive_color(color)` — с M6B-фикса вызывается СЦЕНОЙ с
   `_stage.side_to_move` (M6B ходят обе стороны; захват/Tab/Enter — только
   фигуры интерактивного цвета; M6C: чёрные — ИИ). Размер контроллера и
   оверлея превращения — явный 640×640 (anchors не работают:
   set_anchors_preset keep_sizes=true у 0×0 → 0×0).
  Чистые статические: `moves_to_square` / `needs_promotion_choice` /
  `promotion_options` (предмет тестов).
- **`presentation/battle_controller.gd` (BattleController extends Node):**
  КАРКАС FSM 13.7 — `enum State` (BRIEFING/WAITING_INPUT/DRAGGING/
  ANIMATING/CHECKING_OUTCOME/AI_THINKING/… по 13.7), `enter_state`, поля
  `run_state`/`encounter_runner`/`encounter_id`/`stage_index`/`stage`/`state`,
  заглушки методов (полная реализация + связка с EncounterRunner/AIService/
  Profiler — M6C). Бой в M6B ходит БЕЗ контроллера: сцена применяет ходы
  сама (resolve_move → apply_move → after_move).
- **`ui/components/ability_tooltip.gd` (AbilityTooltip):** `show_for(record,
  anchor)` / `hide_tooltip()` — название, тип (активная/пассивная/триггер),
  полное описание с числами (AbilityText), остаток использований; доступ с
  клавиатуры (focus_entered/exited).
- **`ui/components/hero_card.gd` (HeroCard extends PanelContainer):**
  `setup(hero_id, xp, level, abilities, tooltip, remaining = {})` — уровень
  (`UI_HERO_LEVEL`), XP-полоса (текущий/порог XpSystem), иконки способностей
  с тултипами, остаток per_side-способностей (remaining). Бейдж «Новое»
  (профиль, M6A — до просмотра) ОТДЕЛЕН от бейджа черновика «Новое!» (M6C —
  run-scoped, в RunState): не смешивать.
- **`scenes/map.gd`:** вертикальная карта снизу вверх, 6 этажей
  (`FLOOR_SIZES [1,3,4,4,3,1]`); внутренний класс MapCanvas (фиксированный
  `SIZE = 440×540` — детерминированная раскладка от константы, НЕ растягивается
  родителем): узлы — пройденный (полый + галочка), доступный (тёмное золото +
  золотая рамка 3px), текущий (ярче + рамка TEXT + золотой треугольник-маркер),
  будущий (тусклый); элита — радиус 17 + глаза-черепа, босс — радиус 23 +
  корона (3 треугольника BOSS_ACCENT); рёбра — яркие золото от
  пройденных/текущих источников, остальные тусклые; номера этажей 1–6; цвет —
  не единственный носитель (форма/размер/символы, 11.6). Панель героев —
  6 HeroCard из RunState.heroes; seed; «Продолжить бой» (если current_node_id);
  «В меню» — ConfirmationDialog (забег сохраняется; AcceptDialog НЕ имеет
  cancel_button_text); клавиатура Tab/стрелки (цикл доступных)/Enter;
  Esc — выход (guarded при открытом диалоге); клик по доступному узлу →
  battle с params {"node_id"} (узел НЕ отмечается до «В бой»); невалидный
  run.json → диалог → меню; завершённый забег → констатация + «В меню».
  F8 (debug) — перегенерация карты с тем же seed (узлы/назначения сбрасываются,
  XP героев сохраняется).
- **`scenes/battle.gd`:** два состояния — БРИФИНГ (имя врага, портрет-
  плейсхолдер (чёрный король), способности врага, сгруппированные по цели
  (all_* — группа фигур; клетка c8/d8/e8/f8 — фигура из FEN фазы), сложность
  AI, награда XP (+бонус), «В бой»/«Назад») и БОЙ (рамка, доска 640px в
  (40,40), верхняя полоса (встреча·фаза, очередь хода, «В меню»), правая
  панель x≈720…1240 (528×640): имя врага + AI-профиль + способности врага +
  6 HeroCard (скролл) + низ (Ходы N/50 — полные ходы ply/2, статус шаха/
  повторения, «Справка»/«Пауза»), нижняя контекстная подсказка (исход > шах >
  контекст ввода). Вход: {"node_id"} — новый узел (enter_node ТОЛЬКО на
  «В бой» + prepare_stage(0) + save); {"resume": true}/current_node_id —
  restore_stage (босс — с phase из battle_snapshot). Ходы M6B применяются
  ЛОКАЛЬНО (resolve_move → Rules.apply_move → runner.after_move — XP/подвиги
  живут; ответа ИИ нет — M6C); «Пауза» — AcceptDialog-заглушка; «Справка» →
  help (назад — возврат в бой через last_scene). Debug F5 (+10 XP всем
  героям + sync в run + save), F6 (пропустить бой: status=WHITE_WON; полный
  finish_stage — M6C), F7 (оверлей: способности врага + debug-состояние).
- **Debug-хоткеи (14.4; все под OS.is_debug_build()):** `App._unhandled_input`
  — F9 на ЛЮБОМ экране → `ProfileService.debug_unlock_all()` (НОВЫЙ метод:
  все подвиги + производные способности + mark_ability_new + запись файла +
  unlocks_granted; идемпотентен; возвращает результат как evaluate_event);
  map — F8; battle — F5/F6/F7.
- **Локализация:** +54 ключа `UI_*` (map/battle/promotion/hero_level/
  preview/debug), −2 заглушки (UI_STUB_MAP/UI_STUB_BATTLE) — итого 262
  (88 + 46 ENC_ + 128 UI_*); валидатор (`ContentDB._validate_localization`)
  И test_ui_smoke сканируют ТЕПЕРЬ И res://tools (UI_PREVIEW_*-ключи
  board_preview); test_content.gd: счётчик 208 → 262. Динамические ключи
  (UI_AI_*, UI_TARGET_ALL_*) — через match с literal tr() (иначе валидатор
  не видит и даёт «лишний ключ»).
- **Тесты (группа `ui_smoke`; всего 14 в файле, 232 в проекте):** +6 —
  координаты доски (round-trip всех 64 клеток, углы, вне доски → -1),
  приоритет маркеров, группировка превращения (порядок Q/R/B/N, микс,
  одиночный), формулы DragLean (12.4: сглаживание/clamp ±8/±0.10/
  reduce_motion), PieceArt (20×20, алфавит .MSA, зеркальная симметрия половин,
  неизвестный тип), build_image 40×40 + piece_path/piece_texture (12.2).
  `tests/probe_ui_nav.tscn` — +16 проверок (map → брифинг → узел НЕ отмечен
  до «В бой» → «В бой» отмечает → доска → e2-e4 + e7-e5 → счётчик 1/50 →
  «В меню» → F8 тот же seed) — всего 36, 0 failures.
- **Грабли Godot 4.8 (новые, M6B):** AcceptDialog НЕ имеет
  `cancel_button_text` (есть у ConfirmationDialog — сигнал canceled у обоих);
  Control ВНЕ контейнеров не получает размер автоматически (явный size у
  PieceView/BoardView); **`set_anchors_preset(FULL_RECT)` (keep_sizes=true), вызванный ВНЕ дерева,
  раздувает rect на размер уровня (замер: 640→1280→1920 — панель карточек
  превращения уезжала за нижний край окна, bg темнил ВЕСЬ экран); рантайм-
  контролам — явный size без anchors (паттерн PieceView)**; **headless: viewport по умолчанию 64×64 (проектный размер окна не
  применяется) — synthetic-клики вне (64,64) доходят только до `_input`, не
  до GUI (в probe: `get_tree().root.size = Vector2i(1280, 720)`)**;
  `DisplayServer.cursor_set_shape` + CURSOR_FORBIDDEN существуют в 4.8
  (пробник); половинки пиксель-арта — ровно 10 символов (строка 11 →
  22-символьная полная строка, ось зеркала ломается, build_image молча
  обрезает — ассиметрия); `ply / 2` — целочисленное деление (счётчик полных
  ходов); `var x := <Variant-цепочка>` — parse error (явный тип);
  autowrap-лейбл в HBox без EXPAND сжимается до ~1 символа (столбик);
  **`untyped-Array.duplicate()` в типизированное поле `Array[Move]` —
  runtime-ошибка присваивания (использовать `.assign()`)**; `grab_focus()`
  вне дерева ERR_FAIL-ится (в тестах — под `is_inside_tree()`-страховкой).

### M6C — Оверлеи и итоги (коммит `ff58ee7`)

- **`presentation/battle_controller.gd` (BattleController extends Node) —
  полный FSM 13.7:** `enum State` (BRIEFING/WAITING_INPUT/
  ANIMATING_PLAYER_MOVE/CHECKING_ACHIEVEMENTS/SHOWING_UNLOCK/
  RESOLVING_DRAFTS/AI_THINKING/ANIMATING_AI_MOVE/CHECKING_OUTCOME/
  PHASE_TRANSITION/FINISHED); пустые шаги ПРОПУСКАЮТСЯ (нет новых подвигов →
  CHECKING_ACHIEVEMENTS/SHOWING_UNLOCK; пуста очередь черновиков →
  RESOLVING_DRAFTS). Пауза ОРТОГОНАЛЬНА (13.7): ручной флаг `paused` (НЕ
  `get_tree().paused`), ввод по доске выключает СЦЕНА по state_changed,
  AIService продолжает поиск (свой `_process`), результат удерживается в
  `_pending_ai_result` до `set_paused(false)`.
  API сцены→контроллеру: `submit_move(move)` / `move_animation_done()` /
  `unlock_closed()` / `draft_chosen(ability_id)` / `phase_done()` /
  `set_paused(bool)` / `finalize_encounter()` (кнопка «Продолжить»:
  complete_node + очистка battle_snapshot + save → map) / `debug_add_xp()` /
  `debug_force_victory()`. Сигналы контроллера→сцене: `state_changed` /
  `move_applied(move, events, is_player)` / `unlock_shown` /
  `unlock_queue_done` / `draft_ready(payload)` / `draft_queue_done` /
  `draft_resolved(pick_result)` / `phase_transition_ready(next_stage_index)` /
  `battle_finished(payload {outcome, xp_events, unlocks})` / `paused_changed`.
  **Единый конвейер ХОДА ИГРОКА И AI** (отклонение от AI-секции промпта —
  выбрана цепочка спецификации 13.7): анимация → CHECKING_ACHIEVEMENTS
  (runner.after_move + drain_unlock_notifications) → SHOWING_UNLOCK (FIFO,
  по одному) → RESOLVING_DRAFTS (по одному) → CHECKING_OUTCOME. После
  каждого выбора черновика — `Rules.refresh_outcome(stage)` (нюанс
  RunSimulator: черновик меняет карту атак/исход). Порядок завершения
  стадии РЕПЛИЦИРУЕТ EncounterRunner.finish_stage (5.5/13.8), но черновики
  идут с темпом UI (finish_stage остаётся синхронным — RunSimulator/тесты
  не тронуты); `runner._sync_heroes_from_state` после XP/черновиков.
  Карточки черновика ФОРМИРУЮТСЯ В МОМЕНТ ПОКАЗА: свежий
  `get_unlocked_for_hero`, сид `DraftService.draft_seed(run.seed, node_id,
  stage_index, draft_counter, unlocked)`; `draft_counter++` на каждый
  черновик, ВКЛЮЧАЯ пропуск; 0 кандидатов → уведомление «Все доступные
  способности уже изучены» (пропуск без выбора). AI: `AIService.request_move
  (clone, phase.ai_profile, seed, overrides)`; сид = `battle_snapshot.ai_seed`,
  fallback `EncounterRunner.ai_seed_for(run.seed)` (на забег; Search mix'ует
  encounter/stage/ply через limits); overrides `{time_limit_ms:
  phase.ai_time_limit_ms or AIProfiles.DEFAULT_TIME_LIMIT_MS, encounter_id}`;
  null-ход → первый легальный (fallback). AIService создаётся в `_init`,
  подключается в `_ready`, `cancel()` в `_exit_tree` (поток не достраивает
  бесперспективную задачу при смене сцены). Чистая статическая
  `build_encounter_context(run, encounter, final_stage)` — контекст подвига
  «encounter_won» (13.8; для босса на ФИНАЛЬНОЙ стадии вложенный boss:
  `white_piece_counts` позиции финала + `queen_captured_count`) — предмет
  юнит-теста. Исходы: фаза-победа (XP, БЕЗ encounter_won ctx, черновики
  ДО фазы 2, PHASE_TRANSITION); финальная победа (строгий порядок 5.5: XP →
  encounter_won evaluate с boss-ctx → показ разблокировок → черновики →
  BattleResult; босс → RunResult «победа в акте»); поражение (любой draw →
  RunResult: путь/уровни/seed/разблокировки забега включая drain).
- **`core/run/run_state.gd` (RunState, ДОПОЛНЕНИЕ):** `run_achievements` /
  `run_abilities` (Array[StringName]) — журнал открытий забега (id подвигов/
  способностей); `record_unlocks(notification)` (дедупликация);
  `is_ability_new_in_run(id)` — бейдж «Новое!» черновика (11.5, run-scoped)
  и раздел RunResult «открыто за забег». Сериализация: to_dict/from_dict
  (НЕТ ключей → пустые списки; **VERSION остаётся 1** — старые run.json
  загружаются без изменений), clone копирует. Отклонение: журнала
  run-scoped в спецификации не было — добавлен ради бейджа и итогов
  (профильный «Новое» M6A НЕ смешивается).
- **`ui/draft_overlay.gd` (DraftOverlay, СОБРАН КОДОМ, без .tscn):**
  `setup(payload)` — payload {hero, level, cards, new_ids, index, total}
  (11.5): заголовок «{Имя героя} достигает уровня {N}!», 1–3 AbilityCard
  (закрытые НЕ показываются), бейдж «Новое!» (new_ids — run-scoped),
  счётчик «Черновик i из N» (только при total>1), клавиши 1–3, клик;
  0 кандидатов → уведомление + «Продолжить» (пропуск); клики ВНЕ карточек
  игнорируются; сигнал `draft_picked(ability_id)`; `get_card_ids()` —
  порядок пула (probe/тесты). Карточки пересобираются на каждый черновик
  (контейнер фикс-размера — панель не дёргается).
- **`ui/unlock_overlay.gd` (UnlockOverlay):** `setup(payload)` —
  {achievements, abilities} (11.7): «Подвиг получен!», название + условие
  подвигов, карточки способностей, ОДНА кнопка «Продолжить» (Enter/Space/
  клик), БЕЗ таймера; сигнал `closed`; FIFO — контроллер ставит уведомления
  в очередь, сцена показывает по одному (flash-твин панели).
- **`ui/pause_menu.gd` (PauseMenu):** «Продолжить» / «Настройки» /
  «Справка» / «Выйти в меню» (своя мини-панель подтверждения —
  у AcceptDialog НЕТ cancel_button_text); сигналы `resume_requested` /
  `settings_requested` / `help_requested` / `exit_requested`; `open()` /
  `close()`; Esc обрабатывает МЕНЮ САМО (первое нажатие — снять
  подтверждение, второе — продолжить бой; дети получают ввод ПЕРВЫМИ).
  Недоступен в черновиках/разблокировках/итогах (сцена гейтит `_can_pause`).
- **`ui/battle_result.gd` (BattleResult):** `setup(payload, run_state)` —
  outcome won/boss_won; XP-строки героев (события XP_GAINED), открытые
  способности/подвиги, «взято за забег» (run_stats.total_captures),
  «Продолжить» → `continue_pressed`; звук победы.
- **`scenes/battle.gd` (переработан):** связка контроллера (сигналы →
  оверлеи/HUD/звуки); вход {"node_id"} — брифинг → «В бой» (enter_node +
  prepare_stage + снимок + save); {"resume": true} / battle_snapshot —
  restore БЕЗ брифинга; интерактивный цвет — ТОЛЬКО БЕЛЫЕ (чёрные — AI);
  ввод гейтится состоянием+паузой; оверлеи создаются лениво, освобождаются
  по queue_done; переход между фазами босса — оверлей с intro фазы
  (PHASE_TRANSITION → `phase_done()`); пауза — кнопка «Пауза»/Esc (гейт
  `_can_pause`); «Настройки»/«Справка» — экземпляр сцены-ОВЕРЛЕЙ в бою
  (сигнал `closed` → возврат БЕЗ потери состояния боя); события хода —
  звук (capture/capture_heavy/check/checkmate/promote/special_move/swap) +
  render + таймер-задержка `clampf(0.25+0.05*events, 0.25, 0.6)` ×
  `100/animation_speed` (СЛАЙД-ТВИНОВ НЕТ — M7); F5 — +10 XP всем героям +
  sync + save + очередь черновиков ИНЛАЙН (состояние остаётся WAITING_INPUT,
  ход AI не тратится); F6 — status=WHITE_WON + end_reason=checkmate →
  полный конвейер итогов (busy-AI отменяется); F7 — без изменений.
- **`scenes/run_result.gd` (полный, вместо заглушки):** заголовки
  won/lost; путь забега (посещённые узлы → названия встреч), строки героев
  (уровень/XP), seed, «открыто за забег» (run_achievements/run_abilities);
  кнопки «Новый забег» / «В меню» / «Арсенал»; **run.json удаляется при
  ПОКАЗЕ** (guard `if run.finished` — обоюдно: победа и поражение;
  null-tolerant: «Арсенал» → назад → минимальный экран + «В меню»).
- **`autoload/App.gd`:** `continue_run` — бой {"resume": true}, если есть
  battle_snapshot + current_node_id + !finished, иначе map.
- **`scenes/settings.gd` / `scenes/help.gd`:** `signal closed`,
  `_is_overlay()` (`get_tree().current_scene != self`) — кнопка «назад»/Esc
  эмитит `closed` ВМЕСТО App.back_or_menu (режим оверлея в бою; вне боя —
  прежнее поведение).
- **`ui/components/ability_card.gd`:** `set_new_label(text)` — бейдж
  «Новое!» (run-scoped) ОТДЕЛЬНО от профильного «Новое» (M6A).
  **`ui/components/ui_factory.gd`:** `achievement_record(id)` — запись
  подвигов из ContentDB.achievements (Array).
- **Локализация:** +25 ключей `UI_*` (черновики/разблокировки/пауза/итоги/
  уведомление 0-кандидатов), −2 заглушки (UI_STUB_RUN_RESULT/UI_PAUSE_STUB)
  — итого 285 (88 + 46 ENC_ + 151 UI_*); test_content.gd: счётчик обновлён.
- **Тесты (всего 239, +6):** test_ui_smoke +5 — `build_encounter_context`
  (обычная/босс-встреча), DraftOverlay (карточки/счётчик/бейдж/выбор),
  UnlockOverlay (содержимое/«Продолжить»/closed), PauseMenu (подтверждение/
  exit_requested), BattleResult (XP/подвиг/взятия); test_run_save +1 —
  unlock_log round-trip + старый формат → пустые списки. **Грабли:** в
  `--script` режиме `_ready` автозагрузок выполняется ПОСЛЕ `_initialize`
  раннера тестов — тесты оверлеев вызывают `ContentDB.load_all()` ЯВНО
  (прецедент — `Settings.ensure_localization()`, M6A).
  `tests/probe_ui_nav.tscn` — секция боя переработана: **59 проверок,
  0 failures** (белые клик-клик e2-e4 + ответ AI с ожиданием по РЕАЛЬНОМУ
  времени `_wait_battle_state` (100×0.05s — headless-кадры идут быстрее
  реального времени), drag g1->f3 + ответ AI, пауза открыт/снят, F5 —
  6 черновиков (счётчик «1 из 6», draft_counter==6), F6 — цикл
  unlock/draft → BattleResult → «Продолжить» → map (узел visited,
  battle_snapshot/current_node_id очищены), F8 — без изменений).
- **Грабли Godot 4.8 (новые, M6C):** **`_unhandled_input` распространяется
  СНАЧАЛА НА ДЕТЕЙ, затем на родителей** (проверено временным пробником —
  PauseMenu сам обрабатывает Esc; настройки/справка в бою получают ввод
  первыми); паттерн anchors оверлеев — структура в `_init` (ВНЕ дерева),
  ВСЕ `set_anchors_preset(FULL_RECT)` в `_ready` (ВНУТРИ дерева — обход
  balloon-эффекта M6B); `ContentDB.load_all()` обязателен в тестах
  (--script режим, см. выше).

### M7 — Отдача, звук и визуальные ассеты (коммит `e6b23a3`)

- **`tools/gen_placeholders.gd`** — генератор процедурных плейсхолдеров
  (SceneTree-скрипт, фиксированный сид 20261225, CC0): запуск
  `godot --headless --path . --script res://tools/gen_placeholders.gd`.
  Генерит ВСЕ ассеты M7: 12 фигур 40×40 (`assets/pieces/{w,b}_{type}.png`
  из `PieceArt.build_image` — контракт AssetCatalog M6B, НЕ `assets/sprites/`
  как в промпте); 2 тайла доски 80×80 (`assets/board/tile_light/dark.png`,
  #EADFC8/#8A6A52 + лёгкая пиксельная фактура); 30 иконок способностей 32×32
  (`assets/ui/abilities/<id>.png` — тёмный фон + рамка цвета типа + силуэт
  40→20 + значок типа) и 3 иконки типов 16×16 (`assets/ui/kinds/`); 15 UI
  9-slice 32×32, поле 8 px (`assets/ui/textures/`: panel/card/row/
  button_normal/hover/pressed/disabled/focus/frame/seal/tab/tab_active/
  locked/xp_bar_bg/xp_bar_fill); фон карты 440×540 + 4 медальона узлов 48×48
  (`assets/map/`); 4 текстуры частиц (`assets/particles/dust/spark/flash/
  vignette.png`); 26 SFX + 4 музыкальных лупа (`assets/audio/`). Генератор
  самодостаточен (локальная копия `_kind_color` — НЕ зависит от AbilityCard/
  UiFactory: в `--script` режиме идентификаторы автозагрузок/классов недоступны
  на этапе компиляции main-скрипта).
- **`autoload/AudioService.gd` — ПЕРЕПИСАН (12.5):**
  - Шины Master → Music/SFX/UI (создаются лениво `_ensure_buses` — работает
    и в `--script`-тестах, где `_ready` автозагрузок не выполнялся);
    `AudioEffectLimiter` на Master (`ceiling_db=-1.0`, `soft_clip_db=-6.0`,
    `soft_clip_ratio=6.0`; У Godot 4.8 у AudioEffectLimiter НЕТ булева
    `soft_clip`; метод — `AudioServer.add_bus_effect`, НЕ `bus_add_effect`).
  - Громкости из Settings (дефолты 80/60/80/70) применяются на лету
    (`Settings.apply_to_audio`, сигнал `settings_changed`).
  - `play_sfx(id, pitch_variation := 0.0, volume_db := 0.0)`: пул 16
    `AudioStreamPlayer` (round-robin, старый голос «крадётся»); семьи
    `pickup/drop/capture` — 3 варианта `{id}_1..3` (первый существующий,
    shuffled) + разброс высоты ±3%; префикс `ui_*` → шина UI, иначе SFX;
    нет файла/неизвестный id → процедурный fallback-тон 0.1 с (частота от
    хэша id; предупреждение ОДИН раз на id); `player.play()` под guard
    `is_inside_tree()` (в `--script` режиме автозагрузки ВНЕ дерева).
  - Музыка: 2 плеера, кроссфейд 0.8 с (12.5: 0.6–1.0); WAV-лупы — цикл
    `loop_mode=LOOP_FORWARD` выставляется КОДОМ при загрузке (у Godot 4 нет
    OGG-энкодера; для финальных ассетов — OGG, см. CREDITS/«что дальше»);
    тема по текущей сцене через `App.scene_changed` (main_menu/map/
    run_result→menu, arsenal→map, battle→battle; бой с боссом переопределяет
    `_start_battle` → boss); повторной темы — no-op; нет файла — тишина +
    предупреждение 1 раз. Тест-хуки: `voice_count()/active_voice_count()/
    current_music()/has_sfx(id)`. `_exit_tree`: kill твина + stop плееров
    (гигиена выхода).
- **`presentation/juice.gd` (Juice extends Control) — НОВЫЙ слой «отдачи»
  (12.3/12.6):** FULL_RECT в `_board_root` (координаты сцены), добавляется
  ПОСЛЕ обёртки доски, ДО оверлеев/HUD → модальные окна рисуются поверх.
  API: `burst/burst_colors(pos, kind, count, color)` (kind: dust/spark/
  debris/confetti; кап ≤64 активных — лишние pop_front; текстуры dust/spark
  file-first, иначе draw_rect-квадрат; гравитация/скорость по виду),
  `shake(amp, dur)` (смещает `shake_target.position` вокруг `_shake_base`;
  бой ставит target = `_board_wrap` — трясётся КОНТЕЙНЕР доски, НЕ весь UI),
  `vignette_pulse(dur)` (двойной импульс; reduce_motion → плоский 0.35
  без пульсации), `flash(color, dur, peak)`, `flash_at(pos, color, size)`
  (радиальная вспышка pivot-в-центр), `darken/undarken(alpha, dur)`,
  `float_text(text, pos, color, size)`; статическая `Juice.reduced_count(count,
  reduce_motion)` = ceil(count×0.5) — предмет теста. Всё под guard
  `is_inside_tree()` (тесты вне дерева).
- **`scenes/battle.gd` — матрица 12.3 (все 16 строк):** `_board_wrap`
  (shake-цель) держит рамку+доску; `_juice` — слой частиц; `_play_event_sounds`
  (SPECIAL_MOVE+взятие → «capture»; CASTLED → drop+click; PROMOTION → promote
  и т.д.); `_animate_move(move, events, was_drag) -> float` (макс. длительность)
  → `_schedule_anim_done` (задержка = max(dur+0.06, 0.16), checkmate ≥0.62,
  ×100/animation_speed): анимация не блокирует FSM дольше необходимого.
  Аниматор: взятие — ghost-призрак (scale 0.8+fade 0.24 с) + debris 10 частиц
  палитры фигуры + flash_at + тряска 3.5 (ферзь/ладья) / 2.0; шах — виньетка +
  float_text «Шах!» у короля; мат — вспышка 0.6 + тряска 5.0 + затемнение +
  «Мат!»; спецход — след из 5 искр цвета способности (Arc для прыжков);
  обмен — две встречные дуги (±20 px, 0.22 с); рокировка — скольжение ладьи;
  постановка: drag — старт с (0,−10), overshoot TRANS_BACK + пыль 4 + drop;
  click-move — полёт 0.14–0.22 с + наклон по вектору (12.4). Победа —
  `_juice.z_index=10` + конфетти 24 поверх BattleResult; поражение — НОВЫЙ
  `_show_defeat_overlay` (затемнение 0.6 с + заголовок + конфетти 12 →
  1.0 с → run_result; раньше — мгновенный переход). Фаза босса — белая
  вспышка 0.8 + тряска 6.0 + тонировка рамки (`BOARD_FRAME.lerp(BOSS_ACCENT,
  0.22)`) + ввод заблокирован; boss_intro на интро. Открытие подвигов — искры
  вокруг карточек (`UnlockOverlay.card_centers()`, БЕЗ тряски — 12.3).
  Черновик уровня — золотая вспышка карточки героя (`HeroCard.hero_id`).
  **Space ×3** — `_unhandled_input` ПЕРВОЙ веткой: pressed →
  `Engine.time_scale=3.0`, released → 1.0; `_exit_tree` → 1.0 (Space мог
  остаться зажат при смене сцены). Конфликт «Space = подтверждение»
  авторазрешается: фокус-кнопка «съедает» Space (ui_accept), UnlockOverlay
  закрывается сам (дети получают ввод ПЕРВЫМИ). F7-оверлей + FPS.
- **12.4 наклон (DragLean, формулы M6B — доведены сценариями):** hover —
  `PieceView.set_hover_lift` (подъём 2 px, 0.08 с; пропуск при lifted/
  returning); `BoardInputController.last_move_was_drag` (повышение наследует
  контекст); click-move — наклон в первые 60% полёта, затем к 0; reduce_motion
  → наклон 0 (DragLean уже умел — формулы не менялись).
- **`ui/theme/ui_theme.gd` — 9-slice:** `_texture_style(name, content, expand)`
  → StyleBoxTexture (texture_margin 8) или null → фолбэк StyleBoxFlat;
  `main_panel_style/card_style/row_style/button_state_styles (5 состояний)/
  tab_style/seal_style/frame_style/locked_overlay_style/xp_bar_styles` —
  texture-first; типы возврата расширены StyleBoxFlat→StyleBox (все внешние
  вызовы через add_theme_stylebox_override — безопасно).
- **`presentation/asset_catalog.gd` — ДОПОЛНЕНИЕ (12.2):** `board_tile_path/
  texture`, `kind_icon_path`, `particle_path/texture`, `flash_texture`,
  `vignette_texture`, `map_background_texture`, `map_node_texture(state)`,
  `ui_texture(name)`, `_load_texture(path)` (file-first, null при промахе,
  кэш «load|» — БЕЗ цветного плейсхолдера: вызывающий код сам рисует
  плоский цвет/proc-декор). Существующие `piece_path/piece_texture/
  texture_for` не изменялись.
- **Прочее UI:** BoardView — тайлы file-first (`draw_texture_rect`, light =
  (file+rank)%2 != 0 — как было); MapCanvas — фон + медальоны узлов
  (диаметр radius×2+8), декор (череп/корона/галочка/маркер) — кодом ПОВЕРХ;
  DraftOverlay — выезд карточек снизу (modulate+position 0.22 с) + улёт
  выбранной карточки в панель героя (0.18 с, перерод из HBox в корень
  оверлея, `draft_picked` — ПОСЛЕ полёта; ВНЕ дерева (тесты) — emit сразу);
  AbilityCard — иконка типа 14×14 (file-first + цветной фолбэк); Арсенал —
  подсветка открытых способностей (ui_click + GOLD-вспышка 0.2 с).
- **Локализация:** +`UI_CHECKMATE` («Мат!»), `UI_DEBUG_STATE` + `· FPS:
  {fps}` — всего 286 ключей (test_content обновлён 285→286).
- **Грабли Godot 4.8 (подтверждены M7):** `--script` режим — main-скрипт НЕ
  видит идентификаторы автозагрузок/свежих class_name на компиляции (нужен
  `--import` для кэша классов); автозагрузки ВНЕ дерева (`is_inside_tree()
  == false`) → play()/твины под guard; `AudioServer.add_bus_effect` (не
  `bus_add_effect`); у `AudioEffectLimiter` НЕТ `soft_clip`; `%` — только int
  (для float — `fmod`).
- **Известный артефакт headless-завершения:** при `--quit-after 5` headless
  ИНОГДА (гонка, не всегда) рапортит `2 ObjectDB instances leaked` (menu.wav
  + его playback) и `1 resources still in use` — Dummy-драйвер аудио не успевает
  до-миксить/очистить playback_list до отчёта ObjectDB. Оконный режим — 3/3
  прогонов чистые; probe (600 кадров) и тесты — чистые; на рантайм НЕ влияет.
  `_exit_tree` AudioService (kill твина + stop) — принят как гигиена, но
  гонки движка не устраняет. Проверено: чистый M6C-ворктри без звука — без
  утечек (т.е. источник — играющая музыка, не регрессия ранее шедшего кода).
- **PieceHelp (фикс ручной проверки `f308bcb`, 11.2 «справка по фигуре»):**
  `ui/components/piece_help.gd` — панель справки по фигуре в бою.
  `build_rows(state, piece, abilities_db)` — ЧИСТАЯ (unit-тесты): строки в
  порядке `piece.abilities`, отсутствующие в abilities.json пропускаются;
  остаток — per_piece ЛЕНИВЫЙ счётчик фигуры (нет записи = 1) / per_side
  СТРОГИЙ счётчик стороны (нет записи = 0), формат — ключ UI_USES_SIDE;
  прочие scope — "" (скрыт). `show_for(piece, state, db, at, tooltip)` /
  `refresh` / `hide_help`; z_index 40 (над HUD, под AbilityTooltip 50).
  battle.gd: `info_requested` (ПКМ/F1) — показать/скрыть панель ЛЮБОЙ фигуры
  (включая чёрных — трата способности противника видна): повторный ПКМ по той
  же фигуре / Esc — убрать, новый бой/фаза — снять, остатки обновляются в
  `_refresh_hud` после каждого хода. НАВЕДЕНИЕ НЕ подключено (решение
  человека: постоянно всплывающая панель шумит — отклонение от 11.2
  «наведение на фигуру», журнал ниже).
  Пустой пипс (piece_view) = кольцо: тёмная подложка + светлое отверстие —
  читается на светлых И тёмных клетках, shape-отличие от «доступно»/«нет
  пипсов» (11.6). Грабли 4.8: `get_tree()` ВНЕ дерева печатает «Parameter
  data.tree is null» — использовать `is_inside_tree()`; лейблы в HBox-строках
  (заголовок/имя/остаток) — `AUTOWRAP_OFF` (дефолт UiFactory.label —
  WORD_SMART; лейбл в HBox без EXPAND_FILL сжимается и рвётся по одной
  букве в строку — «столбик», фикс `6f17b5d`; регрессия —
  test_row_labels_autowrap_off).
- **Enemy_upgrades: групповые цели (фикс ручной проверки `9c5d9f2`):**
  `EncounterRunner._apply_enemy_upgrades` — match ветвей групповых целей
  (`all_pawns`/`all_rooks`/`all_bishops`/`all_knights`/`all_queens`/
  `all_kings`) обязана быть синхронна с `ContentDB.GROUP_TARGET_TYPES`
  (расхождение = `push_error` «некорректная цель» + МОЛЧАЛИВЫЙ пропуск всей
  группы апгрейдов — валидатор при этом проходит, т.к. проверяет по своему
  списку). Регрессия: `test_group_targets_every_type_upgraded` — каждая
  группа GROUP_TARGET_TYPES обязана апгрейдить чёрные фигуры своего типа
  (защита от будущего расхождения); `test_prepare_stage_court_shadows_all_queens`
  — реальные данные act1_court_shadows (ферзь d8: обе способности группы).


## Открытые вопросы к человеку

(Спорные места, найденные Qwen; решения переносятся в `docs/DECISIONS.md` и при необходимости в `SPECIFICATION.md`.)

## Журнал

(Записи добавляются сверху вниз по этапам: дата, этап, что сделано, как проверено, что дальше.)

### 2026-12-26 — M8 «Стабилизация, баланс, экспорт, приёмка MVP» (коммиты `pending`)

- **Фиксы поиска (`core/ai/search.gd`, DECISIONS ПРЕДЛОЖЕНО ×2):**
  (1) аварийный таймер/отмена проверялись каждые 256 узлов (8.3 п.5) — в
  позициях со способностями (~1.4–4.7 мс/узел) давали overshoot лимита
  2400–3687 мс при пределе 1500 мс (×1.6–2.5); фикс: проверка КАЖДЫЙ узел
  (бенч 0.081 мкс/вызов, overhead ≤0.3%); после фикса overshoot 1502–1551 мс
  (+1.4% — в пределах); (2) итеративный профиль без завершённого уровня
  возвращал «первый легальный» → детерминированные циклы повторений (elite vs
  boss: repetition×20, 0/20); фикс: частичный уровень текущего уровня, если
  завершённого нет. Фиксированные профили поведение сохранили. Верификация:
  AI-тесты 19/19, полный прогон зелёный, реплей боя 1502–1538 мс fallback=false.
- **Баланс босса (9.2, цель 35–65%):** инструмент `tools/balance_boss.gd`
  (N партий: белые=фикстура `tests/fixtures/midrun_white.json` + Search-профиль
  против boss-профиля; обе фазы через EncounterRunner; тайминги+УЗЛЫ ходов AI;
  PID-песочницы → параллельные прогоны). Матрица из 15+ прогонов —
  `docs/balance_report.md` M8.3. Ключевые находки:
  - СТАРЫЙ поиск ветерана 45% — артефакт overshoot (белые имели до 2.5× время
    на ход); после фиксов глубина 2 — потолок ~17–20% даже против «чистого»
    босса (диагностика: пустые enemy_upgrades);
  - **хаос harness'а:** wall-clock таймер × состояние машины → один и тот же
    seed даёт РАЗНЫЕ партии между прогонами; elite 7/20 (35%) и 0/20 (0%) без
    единого изменения кода (seeds 1–8 сверены: партии разные); верителен
    только агрегат больших выборок, n=20 — ±10–15 п.п.;
  - **изменение 1 — `profiles.gd` veteran:** max_depth 2→3, iterative true
    (7.2 стр.403 «значения уточняются замерами»): 1/20 (5%) — недостаточно,
    16/20 поражений остались НИЧЬИМИ (дефицит конвертации, не глубины боя);
  - **изменение 2 — `profiles.gd` boss:** node_budget 150k→800. Замер M8:
    узел боевой позиции ~4.7 мс (медиана 319 узлов/1500 мс) → бюджет 150k был
    МЁРТВ (таймер всегда раньше — нарушен задуманный 7.2 ограничитель «бюджет,
    а не время»). 800 связывает босса только в тихих/эндшпильных позициях
    (узел ~0.3–0.8 мс → бюджет раньше таймера) и в острых моментах боя
    (p95 ~600 узлов): боевая сила босса в медианных позициях не меняется,
    белые (40k/80k) получают +1–2 полухода именно там, где конвертируют ничьи
    в победы (механизм M8.4). Состав способностей 9.1 (15 грантов) НЕ тронут.
  - Результат шага 2: elite 0/20 (0%), veteran 1/20 (5%) — без изменений
    (контроль); замер узлов: бюджет связал 2–5% ходов, медиана ~300 узлов у
    обеих сторон = уровень 1 + часть 2 ⇒ в бою все играют глубину 1+q;
  - **изменение 3 — `profiles.gd` boss:** quiescence 8→2 (прямое попадание в
    механизм: q — реальная разница силы поиска босса и белых в позициях боя;
    профиль вместо способностей 9.1 — тексты интро целы);
  - Результат шага 3 (q2): veteran 7/20 = 35% (OK — граница), elite 5/20 = 25%
    (ниже); агрегат 12/40 = 30%; партии перестали шариться (rep ×4–6 вместо
    ×9–12; cm ×13 — игры решаются матом), но босс всё ещё берёт 6–8 матов
    (армийный натиск фазы 2);
  - **изменение 4 — `profiles.gd` boss q 2→0 + `act1_iron_king.json` фаза 2
    без pawn_forced_march** (q0 — тактика полностью у белых q6; марш —
    передовой отряд бури, дающей боссу маты; отклонение от 9.1: 1 грант из 15);
  - Результат шага 4 (q0 + без марша): ПЕРЕОСЛАБ — elite 20/20 (100%),
    veteran 19/20 (95%); все победы матом за 74–155 плей;
  - **изменение 5 — ОТКАТ `profiles.gd` boss q 0→2** (марш остаётся убраннным);
  - Результат шага 5 (q2+без марша): elite 1/20 (5%), veteran 2/20 (10%) —
    марш НЕЙТРАЛЕН не был: его убирание стоило белым ~22 п.п. (без марша wall
    босса плотнее — империальная пешечная стена, нечем ломать); 95–100% шага 4
    дал ТОЛЬКО q0;
  - **изменение 6 — `profiles.gd` boss q 2→1 + ВОЗВРАТ марша** (фаза 2 снова
    10 грантов = спека 9.1 цела полностью);
  - Результат шага 6 (q1+марш): 2/20 + 2/20 = 10% — q1 ЛОКАЛЬНЫЙ ПРОВАЛ
    (жадные взятия в ловушку контрвзятия); кривая q: 8~15/2~30/1~10/0~95 —
    рычаг q ИСЧЕРПАН, лучшая точка q2 (30%: vet 35 OK, elite 25);
  - **изменение 7 (финальное) — `profiles.gd` boss: бюджет 800→400 + margin
    0→15** (база q2+марш; 9.1 цел полностью): бюджет связывает самые острые
    моменты (~30% ходов), margin размывает точный выбор в эквивалентных
    позициях (прецедент regular); ожидание 45–60%; ФИНАЛЬНЫЙ раунд;
  - Результат шага 7 (ФИНАЛЬНЫЙ раунд): ПРОМАХ-ПАРАДОКС — elite 3/20 (15%),
    veteran 0/20 (0%); бюджет связал 25–27% ходов босса (max=400=потолок),
    но стена стала крепче (veteran move_limit×14) — «ослабляющие» рычаги
    сработали ngược себя (гипотезы — balance_report M8.5 шаг 7);
  - **изменение 8 (финальное) — ОТКАТ к базе шага 3:** boss
    {quiescence 2, node_budget 800, margin_cp 0} (эталон 7/20=35% +
    5/20=25%, агрегат 30%); 9.1 цел полностью;
  - **Вердикт M8.10: ПРИНЯТА конфигурация шага 3** — veteran 35% (цель
    35–65% — выполнена, граница), elite 25% (−10 п.п. — принято как
    отклонение: рычаг q исчерпан, кривая 8~15/2~30/1~10/0~95 без рабочей
    точки выше; финальный раунд промахнулся; шум ±10–15 п.п.);
  - DECISIONS ПРЕДЛОЖЕНО ×7 (ветеран глубина 3; бюджет босса; q 8→2;
    q 2→0 + марш; q2+без марша; q1 + возврат марша; бюджет 400 + margin 15).
- **Симуляции забегов (15.6):** `tools/simulate_run.gd` + strong-политика
  (белые = Search veteran; `--tag` — PID-песочницы). random 100×2 + greedy 50×2:
  0 ошибок/падений/нелегальных ходов; 0 побед (подтверждение M5: 1-ply/random
  политики не реализуют против depth 2–3; ничьи = поражения белых, 13.3).
  strong 20: 3/20 (15%, срез M5) + 2/20 (10%, ветеран глубина 3 / босс до
  шагов 2–3; seeds 6, 18 — полные маты; 0 ошибок).
- **Производительность (15.7):** зонд `tests/probe_perf.tscn` (оконный;
  холодная/тёплая загрузка, отклик, FPS, память, пулы). Факты (1280×720,
  GTX 1650 Ti): FPS 116.8–120.4 (цель ≥60 — даже в окне хода с AI); отклик
  1–2 мс (цель <50); «В бой»→доска 57–64 мс (цель <500); ТЁПЛАЯ загрузка боя
  15 мс; ХОЛОДНЫЙ первый 504–514 мс (на границе +1–3% — разовая инициализация
  шрифтов/шейдеров/GL-кэша); статическая память 80 МБ (цель <512); пик
  WorkingSet ~529 МБ (включает отображённый exe ~100 МБ + DLL + кэш — при
  строгой трактовке RSS +3% сверх бюджета, задокументировано); частицы/голоса —
  пулы 64/16 (тесты). Время хода AI в позициях боя: медиана 1503–1507, макс
  1521–1551 мс — бюджет 1500 соблюдён (фикс выше); «типично <500 мс» 15.7
  достигается только в тихих позициях (боевые позиции съедают весь бюджет —
  цена правил на GDScript; оптимизации TT/null-window отложены 8.3 п.6).
  Перестроения дерева каждый кадр НЕТ (Juice — immediate-mode `_draw()`;
  board_input._process — early-return). Финальные прогоны зонда после
  заморозки профилей попали на деградировавший GPU (TDR 11:46, nvlddmkm;
  рендер на iGPU Radeon: FPS 40.2–43.2, холодная загрузка 807–875 мс —
  состояние машины, не кода). После перезагрузки (dGPU восстановлен) —
  чистый ре-прогон: probe 0 failures — FPS 118.8–120.0/113.3–113.8, холодный
  узел→брифинг 488 мс (лучший результат), «В бой»→доска 57 мс, отклик 1 мс,
  тёплая 16 мс, статическая 80 МБ; первый запуск сразу после перезагрузки —
  1013 мс (кэши пусты, разово).
- **Экспорт (15.9):** `export_presets.cfg` — Windows+Linux, оба single-file
  (`embed_pck=true`), `exclude_filter="tests/*,tools/*"`. Вывод:
  `build/ImmortalGambit.windows.exe` (~101 МБ), `build/ImmortalGambit.x86_64`
  (~74 МБ). Три корня проблем packaged-сборки (все Godot 4.8-specific, фиксы —
  CREDITS «Заметки M8», детали в balance_report M8.8): (1) литерал `"\ufeff"`
  компилируется в ПУСТУЮ строку в упакованной сборке (`begins_with("")`=true →
  `substr(1)` резал первый символ → JSON «Expected EOF», csv 'eys,ru') — фикс:
  `unicode_at(0)==0xFEFF` (ContentDB ×2, SaveService, ProfileService);
  (2) `FileAccess.file_exists` не видит remap-ы экспорта — все PNG/WAV/TTF
  падали в плейсхолдеры — фикс: `ResourceLoader.exists/load` ×8 (AssetCatalog,
  UiTheme, AudioService); (3) ru.csv не попадал в pck (csv-импортёр упаковывает
  только .translation) — фикс: `importer="keep"` в ru.csv.import. Smoke:
  headless — exit 0, 0 ошибок кроме документированного exit-leak аудио
  (Dummy-драйвер, оконный режим чист); оконный — 0 ошибок/0 предупреждений;
  probe 720p/1080p — 69/69; валидатор — 287 ключей, 0 ошибок.
- **Стабильность и аудит 16.5:** тесты 260/260 (после каждого изменения
  профиля/поиска); `--full` зелёный; RNG-чистота ядра (RandomNumberGenerator от
  hash(seed,...), глобального RNG нет); print под debug-гейтом; F5–F9 под
  `OS.is_debug_build()`; русские строки в `.gd` — только логи/комментарии;
  «СБРОС» → ключ UI_RESET_CONFIRM_WORD (+1 ключ, 287); утечек нет; единственное
  предупреждение — headless exit-leak аудио-драйвера (движковый артефакт M7).
- **Инструментарий M8 (коммитится):** `tools/balance_boss.gd` (+тайминги/узлы,
  PID-песочницы), `tools/simulate_run.gd` (--tag/--policy=strong),
  `tests/probe_perf.gd/.tscn` (оконный перф-зонд, file-logger),
  `tests/fixtures/midrun_white.json` (+2 теста: валидация фикстуры,
  strong-политика), `tools/check.ps1/.sh` — см. диффы.
- **Отклонения/ограничения (задокументированы):** veteran глубина 3 и бюджет
  босса 800 — уточнения 7.2 (стр.403), не правила; «в штатных условиях таймер
  не срабатывает» (7.2) — в позициях боя срабатывает ВСЕГДА (GDScript-скорость;
  overshoot ≤+1.4%); greedy-политика 0 побед из 100 (требование промпта «может
  выиграть при greedy» НЕ выполнено — выполнимо только сильной политикой);
  холодная загрузка 504–514 мс и WS ~529 МБ — на границе бюджетов 15.7 (+1–3%,
  разовая инициализация/отображённый exe); harness баланс-прогонов хаотичен
  прогон-запрогон (атмосфера машины) — верителен агрегат больших выборок;
  winrate elite 25% — ниже цели 35–65% на 10 п.п. (рычаг профилей исчерпан:
  кривая q без рабочей точки выше 30%; вердикт M8.10 — принято как отклонение).
- **Чек-лист приёмки MVP (15.8) — заполнено на M8:**
  - [x] Игра запускается из редактора и из экспортированной Windows-сборки,
    путь «меню → забег → 5 боёв + босс → итоги → новый забег»: редактор —
    probe_ui_nav 69/69 + ручные проверки M6/M7; packaged — smoke-запуск
    (headless exit 0, окно 0 ошибок/предупреждений; tests/ в сборку не входят
    по exclude_filter, поэтому полный путь в packaged — ручной чек приёмки).
  - [x] Все 30 способностей работают в бою; у врага — только enemy_allowed
    (тесты способностей + гейт в MoveGenerator/Rules; валидатор data/).
  - [x] AI без нелегальных ходов (проверка легальности в реальном состоянии +
    fallback+push_error); лимит времени: медиана 1503–1507, макс 1521–1551 мс
    при пределе 1500 (overshoot ≤+1.4%, фикс M8); мат в 1 — тесты test_ai.
  - [x] Черновики/XP/уровни/очерёдность/сохранение по спецификации; закрытые
    способности в черновик не попадают; 1–3 карточки — тесты test_progression/
    test_draft/test_ui_smoke.
  - [x] «Феникс» и «Последний рубеж» × мат × AI — тесты (включая взаимодействие
    со снимками и откатом).
  - [x] Мета-прогресс: новый профиль = 18 способностей/0 подвигов; 11 подвигов
    выполнимы и открывают 12 способностей; уведомления в бою и на итогах;
    персистентность профиля (поражение/рестарт/новый забег) — тесты test_meta;
    «Арсенал» показывает все 30+11 включая закрытые — ручная проверка M6;
    сброс с двойным подтверждением (окно → слово СБРОС, ключ UI_RESET_CONFIRM_WORD).
  - [x] Все 4 исхода стадии (мат/пат/повторение/лимит) реализованы и покрыты
    тестами (test_chess_rules/test_run_battle).
  - [x] Drag-and-drop и click-click; наклон фигуры заметен и не мешает
    точности — ручная проверка M6B/M7 (12.3/12.4), принятa человеком.
  - [x] Звуки (подъём/постановка/взятие/шах/мат/уровень/карта) + регулировка
    громкостей — M7, тесты AudioService.
  - [x] Тряска/частицы отключаются «Уменьшить движение» — M7, тесты.
  - [x] Все экраны без обрезанного текста при 1280×720 и 1920×1080 — probe_ui_nav
    69/69 на обоих разрешениях.
  - [x] Сохранение/продолжение на карте; перезапуск боя из снимка; повреждённый
    сейв не ломает игру — тесты SaveService (+corrupt-копии в песочницах).
  - [x] validate_content (287 ключей, 0 ошибок), тесты 260/260, симуляции
    300+ прогонов 0 ошибок; утечек объектов нет; единственное предупреждение —
    headless exit-leak аудио-драйвера (движковый артефакт, оконный чист).
  - [x] README.md (версия Godot, запуск/тесты/симуляции/баланс/экспорт) и
    CREDITS.md (шрифты OFL+источники, плейсхолдеры, заметки M8) — заполнены.
- **Как проверено:** 260/260 тестов; валидатор 287 ключей 0 ошибок; probe UI
  69/69 (720p+1080p); probe_perf оконный (числа выше; чистый прогон после
  перезагрузки — 0 failures); packaged smoke headless+windowed; export
  Windows+Linux; приёмка человеком — «Принимаю».
- **Итог:** ПРИНЯТО человеком (2026-12-26, «Принимаю»); вердикт баланса
  подтверждён (elite 25% — принято как отклонение; вариант «другой рычаг»
  отброшен). Коммиты: `3d8e3b9`+`48896a4`+`a8391f3`+`025eefa`+`c69fb69`+
  `3b79ce4`+`ef3aadc`. **MVP ГОТОВ** — все этапы M0–M8 закрыты.

### 2026-12-25 — M7 фиксы ручной проверки: справка по фигуре и видимость трат способностей (коммит `f308bcb`)

- **Симптомы (ЧЕЛОВЕК, окно):** (1) король смог сходить «впритык» к противнику
  со способностью бить «как король» (bishop_glide — «ход/взятие на 1 клетку в
  любом направлении (как король)»); (2) «в целом к концу игры способности
  перестали работать».
- **Расследование:** инструментированные полные забег-симуляции (жадный
  1-ply Evaluator + король-охотник за вражескими способностями, 6 боёв акта I
  + обе фазы босса, копия реального профиля): 189 проверок / 545 ходов короля
  — **ни одного БАГа** (легальный ход короля НИ РАЗУ не попадал на клетку,
  атакованную доступной способностью чёрных); run_state.heroes согласованы
  с доской start→finish забеха; enemy_upgrades применяются на каждой
  стадии/фазе; usage/side_usage свежи на каждой стадии. Сценовый слой: `_legal_moves`
  всегда свежи (set_state на каждое состояние FSM + move_applied), пипсы
  обновляются каждым render (BoardView.render пересоздаёт PieceView), все
  мутации piece.abilities покрыты recount. Вывод: правила чисты — оба
  симптома об одной причине: **способности тратятся 1/бой, а игрок траты
  не видит**.
- **Причина:** per_piece — 1/бой на фигуру, per_side — 1/бой на сторону
  (сброс — новая стадия). К концу длинного боя (особенно босса) исчерпаны:
  карта атак сжимается (потративший glide слон не атакует 8 соседних клеток —
  король может подойти: симптом 1), спецходы исчезают из подсветки (симптом
  2). Не было видно потому, что: (а) справка по фигуре 11.2 НЕ была
  подключена в сцене боя (hover_piece/info_requested — только
  tools/board_preview); (б) пустые пипсы «использовано» (тёмный круг α0.55)
  почти невидимы на тёмных клетках; (в) карточки героев показывали остаток
  только per_side.
- **Фикс (`f308bcb`; правила/данные/AI/мета НЕ менялись):** `PieceHelp`
  (ui/components) — наведение: временная панель ЛЮБОЙ фигуры (включая чёрных)
  с остатками; ПКМ/F1: закрепление (детали контракта — в разделе «Контракты»,
  подраздел M7). Пустой пипс = кольцо (читаем на светлых/тёмных клетках).
- **Доработка по обратной связи (ЧЕЛОВЕК, коммит `65fa1ff`):** панель,
  всплывающая при наведении, неудобна (постоянно выводится) — наведение
  панель БОЛЬШЕ не показывает; показ — ПКМ по фигуре (или F1). Отклонение
  от 11.2 («наведение на фигуру») — по решению человека. Проверка:
  255 passed 0 failed; probe 69/69.
- **Фикс 2 (ЧЕЛОВЕК, скриншот окна, коммит `6f17b5d`):** ВЕРТИКАЛЬНЫЙ текст
  в панели (заголовок «Пешки · g2» и «Осталось использований» — по букве в
  строку). Причина: `UiFactory.label()` по умолчанию AUTOWRAP_WORD_SMART;
  лейбл в HBox без EXPAND_FILL сжимается до минимальной ширины и рвётся
  посимвольно (известные грабли — battle.gd/map.gd). Фикс: AUTOWRAP_OFF для
  лейблов в HBox-строках; панель расширяется по содержимому (headless-замер:
  400×130, все лейблы width>height). +1 регрессионный тест
  (test_row_labels_autowrap_off; headless-раннер не awaiting-тесты — реальные
  размеры проверялись временным пробником, удалён). Итог: 256 passed 0 failed.
- **Фикс 3 (ЧЕЛОВЕК, ошибка консоли, коммит `9c5d9f2`):** `ERROR: EncounterRunner:
  некорректная цель 'all_queens'` при входе в бой (prepare_stage →
  _apply_enemy_upgrades). Причина: match раннера поддерживал только
  all_pawns/all_rooks/all_bishops/all_knights; `act1_court_shadows.json`
  использует all_queens (queen_knight_star + queen_mirror_swap) → цель падала
  в клеточную ветку → -1 → push_error, и ВСЯ группа молча пропускалась
  (чёрные ферзи встречи не получали способностей). Расхождение списков:
  ContentDB.GROUP_TARGET_TYPES all_queens СОДЕРЖАЛ (валидатор/загрузка
  проходили), match раннера — нет; тестов на court_shadows не было. Фикс:
  ветки all_queens/all_kings в match раннера; all_kings добавлен в
  GROUP_TARGET_TYPES (симметрия — `_target_label` battle.gd обе группы уже
  поддерживал). +2 теста: реальные данные court_shadows (ферзь d8 — обе
  способности, белый d1 не тронут) + инвариант синхронизации всех групп
  GROUP_TARGET_TYPES ↔ раннер. Итог: 258 passed 0 failed; 0 ошибок «некорректная
  цель» во всех прогонах (тесты/валидатор/probe 69/69).
- **Как проверено (Godot 4.8.stable.mono):** `255 passed, 0 failed` (+1
  `test_bishop_glide_consumed_allows_king_adjacent` — механизм «короля
  впритык» через AttackMap+Rules: до траты e5 атакована → король закрыт;
  после — «остыла» → доступна; +4 `test_piece_help.gd` — build_rows
  per_piece/per_side/пассив/неизвестная + show/hide); валидатор 286 ключей
  0 warnings; probe 69/69; `--import` чист; временные файлы расследования
  (tests/tmp_repro.gd, tests/tmp_sim_body.gd) удалены. Ручная проверка в
  окне (ЧЕЛОВЕК): наведение/закрепление панели, пипсы на светлых и тёмных
  клетках, «остывание» способности противника.
- **Что дальше:** приёмка M7 (после «Принимаю» — коммит приёмки, Принято
  этапов: 11) и M8 — стабилизация.

### 2026-12-25 — M7 «Отдача», звук и визуальные ассеты (принят 2026-12-26, коммит `e6b23a3` + фиксы ручной проверки `f308bcb`/`65fa1ff`/`6f17b5d`/`9c5d9f2`)

- **Что сделано:** полный этап по `prompts/M7_juice_sound.md` (контракты —
  в разделе «Контракты» выше, подраздел M7). Ассеты: `tools/gen_placeholders.gd`
  сгенерировал ~100 процедурных плейсхолдеров (CC0, сид 20261225): фигуры,
  тайлы доски, 30+3 иконки, 15 UI 9-slice, фон/медальоны карты, частицы,
  26 SFX + 4 музыкальных лупа; все пути file-first через AssetCatalog (замена
  файла финальным артом — без правок кода). Звук: AudioService переписан —
  шины+лимитер Master (−1 dBFS), пул 16 голосов, варианты pickup/drop/capture
  +pitch ±3%, fallback-тон, кроссфейд музыки 0.8 с, тема по сцене. Матрица
  12.3 — ВСЕ 16 строк: `presentation/juice.gd` (частицы ≤64/тряска
  КОНТЕЙНЕРА доски/виньетка/вспышки/float_text/reduce_motion ×0.5) +
  аниматор боя (overshoot-постановка, debris+вспышка+тряска взятия, пружинный
  возврат, шах/мат, искры спецхода, дуги обмена, скольжение рокировки, фаза
  босса, конфетти победы, НОВЫЙ оверлей поражения) + Space ×3
  (`Engine.time_scale`, конфликт с ui_accept авторазрешён) + F7 с FPS.
  12.4 наклон доведён сценариями (hover-подъём 2 px, click-move наклон).
  UiTheme — 9-slice StyleBoxTexture (5 состояний кнопок) с фолбэком Flat.
  Шрифты M6A отмечены подключёнными (CREDITS обновлён). Локализация:
  +UI_CHECKMATE, FPS в F7 (286 ключей). Правила/данные/AI/мета НЕ менялись.
- **Решения/отклонения:** (1) фигуры в `assets/pieces/` (контракт
  AssetCatalog M6B), а не `assets/sprites/` из промпта; (2) музыка — WAV-лупы
  с `loop_mode` кодом (у Godot 4 нет OGG-энкодера; финальные ассеты — OGG);
  (3) Space через `Engine.time_scale` (логика/AI-бюджет не затрагиваются);
  (4) поражение — оверлей с затемнением+конфетти вместо мгновенного перехода;
  (5) headless-завершение: гонка Dummy-драйвера иногда рапортит 2 leaked
  audio-инстанса (документировано в контрактах M7; оконный режим чист 3/3).
- **Как проверено (Godot 4.8.stable.mono):**
  - `godot --headless --path . --script res://tests/run_tests.gd` →
    `250 passed, 0 failed`, exit 0 (+11 новых `tests/test_audio_juice.gd`:
    SFX/музыка/ассеты существуют, play_sfx устойчив (неизвестный id/серия
    30 вызовов → пул ≤16), громкости→шины (50%→linear_to_db(0.5), 0%→mute),
    лимитер Master ≤−1 dBFS, переключение музыки, текстуры AssetCatalog,
    8 сцен грузятся, reduced_count, кап частиц 100→64);
  - `tools/validate_content.gd` → exit 0, 0 warnings, 286 ключей;
  - `tests/probe_ui_nav.tscn --quit-after 600` → 69/69 OK, 0 failures
    (+4: тема боя играет, пул ≤16, активных ≤16 после хода, частиц ≤64);
  - boot `--quit-after 5`: ОКНО — без ошибок/утечек (3/3); headless —
    иногда 2 leaked audio (см. выше, артефакт движка);
  - `--import` — без ошибок; генератор ассетов — repeatable (сид).
- **Ручная проверка (ЧЕЛОВЕК, чек-лист 12.3 в окне):** 16 строк матрицы —
  наведение (рамка+подъём 2 px); взятие в руку (подъём 6 px/тень/pickup);
  перемещение в руке (наклон, без звука); постановка (overshoot+пыль+drop);
  взятие (debris+вспышка+тряска 2/3–4 px+capture); нелегальный сброс (пружина+
  красная вспышка+invalid); шах (виньетка+рамка+текст); мат (вспышка+тряска+
  затемнение); спецход (искры цвета способности); обмен (две дуги); уровень
  (вспышка героя+карточки снизу); выбор карточки (улёт в панель героя);
  подвиг (золото+искры, БЕЗ тряски); Арсенал (подсветка, силуэт снят);
  фаза босса (белая вспышка+тряска 6+палитра, ввод заблокирован); победа/
  поражение (затемнение+конфетти). Плюс: reduce_motion (тряска 0/частицы
  ×0.5/наклон 0); Space ×3 (анимации быстрее, логика та же); громкости в
  Настройках (на лету); FPS в бою (F7, цель 60 при 1280×720); музыка
  кроссфейдует без щелчков.
- **Что дальше (M8 — стабилизация):** финальные художественные ассеты
  (замена плейсхолдеров file-first), OGG-музыка, полировка по ручным
  замечаниям к 12.3, финальные замеры производительности/загрузки боя ≤0.5 с.

### 2026-12-25 — M6C «Оверлеи и итоги» (принят, коммит `ff58ee7` + фиксы ручной проверки `82bcf2a`/`7c94649`)

- **Что сделано:** полный цикл боя по `prompts/M6C_ui_overlays_results.md`
  (подробности контрактов — в разделе «Контракты» выше, подраздел M6C):
  BattleController — полный FSM 13.7 с единым конвейером ходов игрока и AI
  (анимация → подвиги → разблокировки FIFO → черновики по одному → исход),
  ортогональная пауза с удержанием результата AI; чёрные ходят через
  AIService (сид `battle_snapshot.ai_seed`/`ai_seed_for`, cancel при выходе
  из дерева); DraftOverlay (11.5: карточки в момент показа, `draft_seed`,
  счётчик, клавиши 1–3, бейдж «Новое!» run-scoped, 0 кандидатов →
  уведомление), UnlockOverlay (11.7), PauseMenu (4 кнопки + своя панель
  подтверждения), BattleResult (XP/подвиги/взятия); RunResult (путь забега/
  герои/seed/«открыто за забег», удаление run.json при показе); resume боя
  из battle_snapshot БЕЗ брифинга; `App.continue_run` через снимок;
  «Настройки»/«Справка» — оверлеи боя (сигнал `closed`, возврат без потери
  состояния); RunState `run_achievements`/`run_abilities` + `record_unlocks`
  (VERSION 1, старые сохранения загружаются без изменений); F5/F6 — полный конвейер итогов;
  +25 ключей UI_* (−2 заглушки; всего 285).
- **Как проверено (Godot 4.8.stable.mono):**
  - `godot --headless --path . --script res://tests/run_tests.gd` →
    `239 passed, 0 failed`, exit 0;
  - `tools/validate_content.gd` → exit 0, 0 warnings, 285 ключей;
  - `tests/probe_ui_nav.tscn --quit-after 600` → 65/65 OK, 0 failures
    (+6 к M6B-итогам: +2 раскладка вкладки «Способности» арсенала, фикс
    `82bcf2a`; +4 раскладка/кнопки RunResult, фикс `7c94649`;
    секция боя: белые клик-клик + drag через GUI-пайплайн + РЕАЛЬНЫЙ ответ
    AI с ожиданием по таймеру → пауза открыт/снят → F5 очередь из 6
    черновиков → F6 цикл unlock/draft → BattleResult → «Продолжить» → map
    (узел visited, снимок очищен) → F8);
  - boot-смоук `--quit-after 5` — без ошибок; `tools/board_preview.tscn`
    headless — без ошибок; CLI-симулятор `--seeds=1..3 --policy=random` —
    exit 0, 0 ошибок (RunState round-trip с unlock_log через полный забег);
  - Ручной визуальный сценарий (окно) — ПОДТВЕРДИТЬ ЧЕЛОВЕКОМ (чек-лист
    ниже; headless покрывает логику, не пиксели и не «ощущение» управления).
- **Чек-лист ручного проигрывания (промпт M6C, 8 сценариев):**
  1. Новый забег → карта → узел → брифинг → «В бой» → доска.
  2. Ходы: клик-клик И drag; превращение пешки; HUD (очередь хода,
     счётчик ходов, статус шаха).
  3. Взятие → UnlockOverlay («Подвиг получен!», Enter/кнопка) → DraftOverlay
     (бейдж «Новое!», счётчик «Черновик i из N», клавиши 1–3).
  4. Победа в встрече → BattleResult (XP/подвиги/взятия) → «Продолжить» →
     карта (узел отмечен пройденным).
  5. Выход из боя на середине («В меню» из паузы) → «Продолжить» в меню →
     бой возобновляется БЕЗ брифинга (стадия перезапускается — см. решения).
  6. Поражение (любой draw) → RunResult (путь/герои/seed/разблокировки
     забега) → «Новый забег»/«В меню»; run.json удалён.
  7. Босс: фаза 1 → PHASE_TRANSITION (оверлей intro фазы 2) → фаза 2 →
     победа в акте (BattleResult → RunResult).
  8. RunResult → «Арсенал» → назад (минимальный итог без run) → «В меню».
  Headless НЕ покрывает: визуал в реальном окне, ощущение Esc/паузы, настройки/
  справка поверх боя, двухфазный босс целиком, звук.
- **Принятые решения / отклонения от промпта:**
  1. **Порядок шагов хода AI:** AI-секция промпта давала исход → черновики;
     выбрана цепочка СПЕЦИФИКАЦИИ 13.7 (анимация → подвиги → разблокировки →
     черновики → исход) — ЕДИНЫЙ конвейер для обеих сторон (меньше ветвей,
     согласуется с finish_stage).
  2. **finish_stage реплицирован в контроллере** (черновики по одному с
     темпом UI); `EncounterRunner.finish_stage` оставлен синхронным —
     RunSimulator/тесты не тронуты (контракт M5 цел).
  3. **complete_node ОТЛОЖЕН до «Продолжить»** (`finalize_encounter`:
     complete_node + очистка снимка + save → map). Выход до «Продолжить» →
     старый сейв → **перезапуск стадии** (согласованно: частичного прогресса
     встречи нет). Победа над боссом — та же отсрочка; BattleResult
     «Продолжить» → RunResult (показываются ОБА экрана). Поражение:
     mark_finished + drain + запись + save в контроллере → сразу RunResult
     (без BattleResult).
  4. **Журнал открытий забега в RunState** (`run_achievements`/
     `run_abilities`) — отклонение: в спецификации не было; нужен для
     бейджа «Новое!» (11.5, run-scoped — НЕ смешивать с профильным «Новое»
     M6A) и раздела RunResult. VERSION остаётся 1 (нет ключей → пустые
     списки; round-trip-тест).
  5. **Оверлеи собраны КОДОМ** (draft/unlock/pause/battle_result — без
     .tscn): промпт упоминал «/tscn» вольно; паттерн M6B (компоненты/
     board_preview — код). Анимации/звук подключаются из сцены по сигналам.
  6. **Пауза — ручной флаг**, НЕ `get_tree().paused`: AIService продолжает
     поиск (свой `_process`), результат удерживается в `_pending_ai_result`
     и применяется при снятии (13.7 «пауза ортогональна»); `_can_pause()` —
     только WAITING_INPUT/AI_THINKING/ANIMATING_* (не в черновиках/
     разблокировках/итогах).
  7. **Порядок ввода:** `_unhandled_input` распространяется СНАЧАЛА на
     детей, затем на родителей (проверено временным пробником, файл удалён)
     — PauseMenu сам обрабатывает Esc (сначала снимает подтверждение),
     настройки/справка в бою получают ввод первыми (`_is_overlay()` →
     сигнал `closed` вместо App.back_or_menu).
  8. **Паттерн anchors** (обход balloon-эффекта M6B): структура — в `_init`
     (вне дерева), все `set_anchors_preset(FULL_RECT)` — в `_ready` (внутри
     дерева); `grab_focus()` — под `is_inside_tree()`.
  9. **Анимации:** слайд-твинов НЕТ (M7) — звук на событие (capture/
     capture_heavy для Q/R, check, checkmate, promote, special_move, swap) +
     render + таймер-задержка `clampf(0.25+0.05*events, 0.25, 0.6)`,
     масштабированная настройкой `animation_speed` (×100/animation_speed).
  10. AI-сид: `battle_snapshot.ai_seed`, fallback `EncounterRunner.ai_seed_for
     (run.seed)` — на забег (Search mix'ует encounter/stage/ply через limits);
     overrides `{time_limit_ms, encounter_id}` из данных фазы.
- **Баги, найденные и исправленные в процессе:**
  1. `notice_box`/`center` — идентификаторы без `_`-префикса в
     draft_overlay.gd/pause_menu.gd (parse error; поймал
     test_all_scenes_load).
  2. Тест `build_encounter_context`: white_piece_counts — 16 белых фигур в
     стандартной позиции (было 32 — все фигуры).
  3. Тесты оверлеев падали без контента: в `--script` режиме `_ready`
     автозагрузок выполняется ПОСЛЕ `_initialize` раннера — добавлен
     явный `ContentDB.load_all()` (тот же класс грабель, что
     `ensure_localization()` в M6A).
- **Исправления по ручной проверке человека (первый запуск в окне, фикс `82bcf2a`):**
  1. **«В арсенале вкладка «Способности» пустая»:** `_abilities_view` (VBox)
     создавался БЕЗ `size_flags_vertical = SIZE_EXPAND_FILL` — с M6A (в
     отличие от `_achievements_view` — у неё флаг был; отсюда асимметрия
     вкладок: «Подвиги» выглядела нормально, «Способности» — нет). Без флага
     VBox-потомок получает МИНИМАЛЬНУЮ высоту: headless-замер 103 px при
     720p, остаток ~476 px пустел, область карточек (ScrollContainer с
     EXPAND внутри вкладки) сжималась до ~0 px — видны только переключатель
     героя, счётчик и подсказка. Probe/тесты проверяли только КОЛИЧЕСТВО
     карточек (5) — раскладку не покрывали (поэтому баг дожил до ручной
     проверки). Исправлено: флаг добавлен (замер после: вкладка 590 px,
     область карточек 487 px — карточки + скролл). Probe: +2 раскладочные
     проверки (61/61). Временная репро-проба (3 пути в арсенал + дампы
     размеров) после использования удалена.
  2. **RunResult — латентная runtime-ошибка типа:** `_items_label(path_names
     if not ... else [tr("UI_RESULT_NONE")])` — ternary возвращал untyped
     `Array` (ветка `[tr(...)]`) в параметр `Array[String]` → «Invalid type
     in function» при ПУСТОМ пути забега (в игровых забегах путь непустой —
     не проявлялось; поймано репро-пробой с синтетическим забегом без
     посещённых узлов). Фолбэк «—» уже есть внутри `_items_label` —
     ternary удалён.
  3. **«Пустое окно» итогов забега (финальная стадия/поражение → RunResult):**
     переписанный в M6C RunResult ставил ScrollContainer с якорями
     `FULL_RECT` ВНУТРИ `CenterContainer` — CenterContainer ИГНОРИРУЕТ якоря
     детей (меряет ребёнка в МИНИМУМ и центрирует) → scroll получал размер
     **319×0** (замер headless) и весь контент (заголовок, путь, герои, seed,
     разблокировки, кнопки) был невидим — «просто пустое окно» (фон +
     контент нулевой высоты). Заглушка M6A работала (ScrollContainer там не было —
     баг внесён переписыванием M6C; до ручной проверки экран не открывался
     ни разу: probe покрывал только BattleResult-оверлей в бою). Исправлено
     паттерном help.gd: ScrollContainer — ПРЯМОЙ ребёнок корня (там якоря
     работают) → MarginContainer (EXPAND horizontal) → box. Замер после:
     scroll 1280×720, box 1200×490, 3 кнопки. Probe: +4 проверки RunResult
     (65/65). Временные репро-пробы (арсенал/босс-конвейер) после
     использования удалены. Босс-конвейер целиком проверен репро-пробой:
     фаза 1 → PHASE_TRANSITION → оверлей интро → «Продолжить» → фаза 2 →
     unlock/draft → BattleResult (boss_won) → «Продолжить» → RunResult —
     зелёный. eval=-99929 в консоли игрока — НЕ баг: терминальный счёт
     поиска (повторение/мат в ветке: `ply - MATE_BASE`, ply=71) на фоне
     «шумования» чёрных — повторения в поиске, то же поведение, что в
     симуляторе M5.
- **Что дальше:** M7 — «Отдача», звук и визуальные ассеты
  (`prompts/M7_juice_sound.md`): слайд-твины фигур, частицы, тряска экрана,
  полный звуковой слой, vignette-pulse шаха, 9-slice-тема, иконки способностей,
  карта-фон (M6C оставил базовые tweens + вызовы `AudioService.play_sfx`).

### 2026-12-25 — M6B «Карта и бой» (принят, коммит `0635fa6` + фиксы `9ce7e55`/`7afdbc7`/`4852028`/`c857da4`)

- **Что сделано:** presentation-слой доски — `PieceArt` (процедурный
  пиксель-арт 6 силуэтов 20×20 → текстура 40×40, автоконтур, палитры 12.1),
  `PieceView` (80×80, тень, подъём/наклон/возврат), `BoardView` (раскладка
  11.3: доска 640px в (40,40), координаты a–h/1–8 из настроек, маркеры
  точка/кольцо/ромб+иконка/стрелки обмена, подсветки выбора/шаха/последнего
  хода, пипсы использований; ЧИСТЫЕ функции координат и приоритета маркеров),
  `DragLean` (формулы 12.4), `BoardInputController` (drag-and-drop И
  click-click И клавиатура в ОДНОМ контроллере; оверлей превращения Q/R/B/N;
  контракт M6C — только сигналы, без apply_move; `resolve_move` — точный Move
  из кэша легальных для `Rules.apply_move`), `BattleController` (каркас FSM
  13.7). Компоненты `AbilityTooltip` и `HeroCard`. `AssetCatalog.piece_texture`
  — файл-first (M7: PNG кладётся по пути без правок кода). Экран карты
  (MapCanvas: 6 этажей снизу вверх, узлы/рёбра/маркеры, форма != цвет 11.6,
  панель героев, seed, «Продолжить бой», выход с подтверждением + сохранением,
  клавиатура, невалидный run.json → меню). Экран боя (брифинг со способностями
  врага по целям → «В бой» отмечает узел → доска + HUD x≈720…1240 +
  контекстная подсказка; ходы игрока применяются локально с live-XP/подвигами;
  resume из battle_snapshot). Debug-хоткеи 14.4: F5 (+10 XP), F6 (пропустить
  бой), F7 (оверлей врага + debug-состояние), F8 (перегенерация карты), F9
  (открыть все подвиги — `ProfileService.debug_unlock_all`). Отладочная
  сцена `tools/board_preview.tscn` (позиции: стандарт/превращение).
  Локализация: +54 ключа UI_* (−2 заглушки; всего 262); валидатор и
  test_ui_smoke сканируют tools/.
- **Как проверено (Godot 4.8.stable.mono):**
  - `godot --headless --path . --script res://tests/run_tests.gd` →
    `233 passed, 0 failed`, exit 0; `-- --full` — так же;
  - `tools/validate_content.gd` → exit 0, 0 warnings, 262 ключа;
  - `tests/probe_ui_nav.tscn --quit-after 240` → 40/40 OK, 0 failures
    (секции: map → брифинг → «В бой» → доска → **мышь: клик-клик
    e2->e4 + drag e7->e5 через GUI-пайплайн** → счётчик 1/50 → **превращение: оверлей/фон 640×640 + панель внутри доски**
    → «В меню» → F8);
  - boot-смоук `--quit-after 5` — без ошибок; `tools/board_preview.tscn`
    headless — без ошибок; `tools/print_piece_art.gd` — все 12 силуэтов
    (6 фигур × 2 цвета) читаемы и симметричны;
  - Ручной визуальный сценарий (окно): drag-and-drop + наклон, promotion-
    оверлей, клавиатура/фокус, маркеры/пипсы/координаты, «показ координат»
    в настройках, menu → map → бой — ПОДТВЕРДИТЬ ЧЕЛОВЕКОМ (headless
    покрывает логику, не пиксели).
- **Баги, найденные и исправленные в процессе:**
  1. Половинки пиксель-арта: 6 строк («широкое основание» king/queen/bishop)
     были длины 11 вместо 10 → полная строка 22 символа, ось зеркала ломалась,
     build_image молча обрезал → ассиметрия; исправлено на 10 (тест
     симметрии поймал).
  2. `AcceptDialog.cancel_button_text` — свойства нет (ошибка при каждом
     построении map) → ConfirmationDialog для выхода.
  3. Лишние скобки в battle.gd (4 строки format-цепочек) — parse error.
  4. Счётчик ходов: `ply/2` — полные ходы (после первого хода белых 0/50 —
     корректно; probe проверяет 1/50 после ответа чёрных).
- **Исправления по ручной проверке человека (первый запуск в окне):**
  1. **«Максимум 1 ход, противник не ходит»:** `_interactive_color` был
     захардкожен белым и никогда не обновлялся — после хода белых
     `side_to_move` чёрные, у белых нет легальных ходов, чёрные отбрасывались
     фильтром цвета (и мышью, и клавиатурой). Исправлено: сцена вызывает
     `set_interactive_color(_stage.side_to_move)` при показе доски и после
     каждого хода (M6B: ходят обе стороны; M6C: чёрные — ИИ).
  2. **Вертикальный текст + карта не помещалась:** `UiFactory.label` ставит
     `AUTOWRAP_WORD_SMART`; в `HBoxContainer` лейбл без EXPAND получает
     МИНИМАЛЬНУЮ ширину — с autowrap это ~1 символ → текст столбиком,
     минимальная высота строки взрывается (~490 px) → тело карты выдавливало
     вниз. Исправлено: `AUTOWRAP_OFF` у лейблов горизонтальных строк
     (map: заголовок/seed; battle: фаза/очередь/ходы/статус). Панель героев
     map — в вертикальный ScrollContainer (6 карточек ~620 px > 720p-окно).
  3. **Мышь не брала фигуры (клавиатура — да):** у `BoardInputController`
     и оверлея превращения размер задавался ТОЛЬКО anchors —
     `set_anchors_preset(FULL_RECT)` по умолчанию `keep_sizes=true`: у
     свежего 0×0 контрола смещения становятся отрицательными → rect 0×0 →
     GUI-хит-тест мимо (клавиатура работала через фокус). Исправлено: явный
     `size = 640×640` у контроллера и поддерева оверлея (паттерн PieceView).
     Probe теперь проверяет мышь синтетическими событиями (клик-клик + drag).
   4. **Runtime-ошибка на первом же превращении** (`Trying to assign an array
     of type "Array" to a variable of type "Array[Move]"`): `_open_promotion`
     клал `moves.duplicate()` — `duplicate()` untyped-`Array` (параметр)
     возвращает `Array`, а НЕ `Array[Move]` → присваивание в типизированное
     поле падало (клик-клик И drag). Исправлено: `.assign()` (сохраняет
     типизацию). `grab_focus()` вне дерева ERR_FAIL-ится — под
     `is_inside_tree()`-страховкой (тесты). Регрессия:
     `test_board_input_promotion_overlay_open` (233 теста).
   5. **Оверлей превращения: темнеет весь экран, карточки не видно** («окно
     где-то вне области видимости»): `_build_promotion_overlay` вызывается
     из `_init` — ВНЕ дерева; `set_anchors_preset(FULL_RECT)` (keep_sizes=true)
     вычисляет смещения от неизвестного родителя → offset_right/bottom = +size
     → в дереве rect раздувается на размер каждого уровня (замер: overlay
     1280×1280 у родителя 640×640, bg/center 1920×1920) → панель карточек
     центрировалась в 1920×1920 и уезжала на y≈922 при окне 720 px, а bg
     темнил ВЕСЬ экран, а не доску. Исправлено: убраны anchors у overlay/bg/
     center — только явный size 640×640 (паттерн PieceView). probe: +3
     раскладочные проверки (40/40).
   6. **Вертикальный текст в арсенале** (та же болячка, что п.2, но эпохи
     M6A): autowrap-лейбл в HBox без EXPAND сжимается до 1 px (замер
     size=(1, N)): 4 счётчика верхней панели, «Награда:» и имена способностей
     в строке наград подвига, статус «Не выполнено». Исправлено: AUTOWRAP_OFF
     у этих лейблов (arsenal.gd); временный сканер сцены на вертикальные
     лейблы чист на арсенале (2 вкладки), справке, настройках, main_menu.
- **Принятые решения:** tools/ добавлен в скан валидатора и test_ui_smoke
  (правило «без русских литералов» сохраняется для отладочных сцен);
  F5–F9 реализованы в M6B (спецификация 14.4; в промпте M6B не упомянуты);
  F6 в M6B — только status=WHITE_WON (полный finish_stage с XP/подвигами/
  черновиками — M6C); бейдж черновика «Новое!» — run-scoped (RunState),
  НЕ смешивать с профильным «Новое» (M6A); пипсы per_piece ленивые (нет
  записи = доступна), per_side строгие (выдача = 1); маркеры дедуплицируются
  по клетке через marker_rank (swap > special > capture > normal);
  координаты — Label-узлы (draw_string не даёт базовой линии шрифта);
  рамка доски — ColorRect сцены (не BoardView).
- **Что дальше:** M6C — «Оверлеи и итоги» (`prompts/M6C_ui_overlays_results.md`):
  полный цикл боя (BattleController: AI-ходы, анимации, CHECKING_OUTCOME),
  черновики/разблокировки (бейдж «Новое!» — RunState), итоги встречи/забега,
  меню паузы, sound-слой (вызовы play_sfx уже на месте: pickup/drop/invalid),
  vignette-pulse шаха.

### 2026-12-25 — M6A «UI-оболочка» (принят, коммиты `7c42944` + `8e1cf05`)

**Сделано** (по `prompts/M6A_ui_shell.md`; подробности контрактов — в разделе «Контракты» выше, подраздел M6A):

- **Тема и компоненты (12.1):** `UiTheme` (палитра, StyleBox-билдеры панелей/кнопок 5 состояний/карточек/XP-баров/вкладок, `build_theme` — default_font_size 16: основной текст ≥ 16 px); встроенные шрифты PixelifySans (заголовки) / Rubik (текст) — оба OFL (файлы лицензий в `assets/fonts/`), кириллица подтверждена — пункт M7 про шрифты фактически закрыт; `AssetCatalog` (отсутствующий файл → процедурный плейсхолдер 32×32, кэш, без падений); `AbilityText` (ручная замена `{key}`, неизвестный параметр → плейсхолдер); `UiFactory` (билдеры контролов + `play_ui_sound`: ui_click/ui_hover/ui_back через AudioService — заглушка допустима по промпту); `AbilityCard` (открытая/закрытая: силуэт + «Открывается подвигом: {название}» + условие; бейджи «Открыто»/«Новое» — «Новое» до просмотра: наведение 0,5 с → сигнал `card_viewed`, `set_new()` для живого обновления; фокус/клик/Enter; сигналы); `XpBar` (наложенная метка — у ProgressBar нет `text`). Отклонение: панели/кнопки/карточки — StyleBoxFlat (масштабируются без 9-slice); текстурные 9-slice — M7 с ассетами (12.2).
- **Автозагрузки:** `App` — тема на root; `goto_scene`/`go_back`/`back_or_menu` с ОТЛОЖЕННОЙ сменой сцен (call_deferred — немедленная смена из `_ready` падает с ошибкой busy); `take_params`; `parse_seed` (число/строка → hash); `start_new_run`/`continue_run`/`has_unfinished_run`. `ProfileService` (ДОПОЛНЕНИЕ M6A) — бейдж «Новое» «до просмотра»: `evaluate_event` помечает выданные способности в `Profile.new_abilities` (поле профиля — переживает перезапуск); `is_ability_new`/`get_new_abilities`/`mark_ability_seen` (снять бейдж + запись в файл + сигнал `ability_seen`); `reset_profile` очищает список. `Settings` — полная реализация: дефолты 80/60/80/70, `user://settings.cfg` (ConfigFile, запись сразу), clamp/нормализация, `settings_changed`, `apply_to_audio` (Master/Music/SFX/UI), `ensure_localization`, window mode, «Сбросить прогресс» с двойным подтверждением (ввод «СБРОС»), run.json НЕ удаляется, `set_path_for_tests`/`reload_from_disk`. `AudioService` — шины Music/SFX/UI + `play_sfx` no-op.
- **Сцены:** boot; main_menu (seed-поле: число/строка → hash + инфо-метка; «Случайный seed» — явный refresh метки; overwrite-подтверждение; «Продолжить» по валидному run.json; сводка «Подвиги: X/11 · Способности: Y/30»); settings (4 слайдера, 3 CheckButton, скорость 100%/150%, язык только ru, Esc); help (правила, отличия от шахмат, все 30 способностей по HERO_ORDER с отметками, управление 11.2, мета-прогресс, прокрутка, возврат); arsenal (строго 11.8: верхняя панель 4 счётчика; «Способности» — 6 переключателей героев, 5 карточек `ability_pool`, locked → «Подвиги» + подсветка 0,2 с, счётчик «Открыто Y из 30» + подсказка про черновики; бейдж «Новое» до просмотра — клик/Enter/наведение 0,5 с снимают его (`ProfileService.mark_ability_seen`, живое обновление карточки); «Подвиги» — 11 строк 6.8 + награда + печать «Выполнено» золотом; Tab/стрелки/Enter/колесо, видимый фокус); заглушки map/battle/run_result. UI не хранит копию профиля/забега.
- **Локализация:** +74 ключа `UI_*` (итого 208); все строки через `tr(key)`; `ContentDB._validate_localization` — рекурсивный скан закавыченных литералов `"UI_*"` в scenes/ui/presentation/autoload (строгий `tr("...")`-regex давал ложные «лишний ключ» — ключи уходят через массивы/хелперы).
- **Тесты:** `test_ui_smoke.gd` (8 тестов, группа `ui_smoke`) + `test_meta.gd` (+3 теста бейджа «Новое»: lifecycle/сигнал/запись в файл, переживание перезагрузки + reset, round-trip + терпимое чтение; всего 226) + счётчик ключей test_content 134 → 208; `tests/probe_ui_nav.tscn` — headless-аналог ручного сценария (20 проверок, Driver на root переживает смену сцен).

**Как проверено:**

- `godot --headless --path . --script res://tests/run_tests.gd` → **226 passed, 0 failed** (exit 0).
- `-- --full` → **226 passed, 0 failed** (exit 0, deep perft — ядро не менялось).
- `-- --filter=ui_smoke` → 8 passed.
- `tools/validate_content.gd` → exit 0, **0 warnings** (6/30/11/11/208 ключей).
- Boot-смокт: `--quit-after 5` → 0 ошибок (boot → меню работает в обычном режиме).
- `res://tests/probe_ui_nav.tscn --quit-after 120` → **20/20 OK, 0 failures** (boot → меню; «Случайный seed» обновляет метку; seed-инфо; сводка; новый забег → map + run.json + seed 12345; last_scene; «Продолжить» активна; continue → map; overwrite-диалог; Арсенал — 5 карт/панель/счётчик/locked → вкладка; Настройки; Справка — 30 карточек).
- Шрифт/локаль: пробники подтвердили кириллицу встроенных шрифтов и `translate → «Гамбит Бессмертных»` в игровом режиме (пробники удалены после диагностики).

**Найденные баги/нюансы (выучены):**

- **Godot 4 НЕ загружает `res://localization/` автоматически** (в отличие от Godot 3): `get_loaded_locales() == []`. При этом `ResourceLoader.load("res://localization/ru.csv")` НЕ РАБОТАЕТ в рантайме (remap импорта не применяется к translation-файлам — падают и source-путь, и uid); грузится только dest-файл `ru.ru.translation` (OptimizedTranslation, locale="ru" уже выставляет импортёр). Решение: `Settings.ensure_localization()` грузит dest → `add_translation` → `set_locale`.
- **В `--script` режиме `_ready` автозагрузок выполняется ПОСЛЕ `_initialize` раннера тестов** (кадры не крутятся; доказано пробником) — тесты вызывают `Settings.ensure_localization()` явно (метод сделан публичным).
- **Программная установка `LineEdit.text` НЕ эмитит `text_changed`** в Godot 4.8 (микро-пробник: fired=0; пользовательский ввод — эмитит). Кнопка «Случайный seed» вызывает `_refresh_seed_info()` явно.
- **`change_scene_to_file` из `_ready` текущей сцены** → «Parent node is busy adding/removing children» — ломало и пробник, и реальный boot → меню. Фикс: отложенная смена в `App` (`_switch_scene.call_deferred`).
- **`quit()` в сцене-пробнике:** наследник Control — `quit()` не найден → parse error → процесс вечно крутит кадры (зависание без вывода). Фикс: `get_tree().quit()`.
- **API-грабли (подтверждены на практике):** `AudioServer.add_bus()` — void; `StyleBoxFlat` — `border_width_*` свойства (сета нет); `ScrollContainer.ensure_control_visible` (у Control нет `ensure_visible`); `translate()` → обёртка `String()`; `super()` в `_init` у нативных родителей — ошибка; ProgressBar без `text`; `var x :=` от Variant — parse error; `.uid` для поздних скриптов — через `--import`.

**Решения (зафиксированы):**

- **Локализация** — через dest-файл `ru.ru.translation` (source `.csv` не резолвится в рантайме); ru.csv остаётся источником истины; `ru.ru.translation` уже отслеживался git'ом — коммитится как обычно (регенерируется импортом).
- **Смена сцен отложена** (call_deferred) — безопасно из любого `_ready`; `scene_changed` эмитится после фактической смены.
- **Бейдж «Новое» — «до просмотра»** (правило получено при разборе записи; заменяет эфемерный `App.session_new_abilities`): список `new_abilities` живёт В ПРОФИЛЕ (переживает перезапуск — бейдж активен, пока способность не просмотрена); `ProfileService.evaluate_event` дополняет его при выдаче наград; клик/Enter по карточке или наведение с задержкой 0,5 с снимают бейдж (`mark_ability_seen` — запись в файл + сигнал `ability_seen`, живое обновление карточки `set_new`). Задержка наведения — защита от случайного снятия при проходе мышью. Бейдж «Новое!» в черновиках (M6C, «открыта подвигом в этом забеге») — отдельный механизм (run-скиоп, RunState), не путать.
- **F9 («открыть все подвиги»)** — отложен до M6B (вместе с боевыми хоткеями F5–F8).
- **9-slice** — StyleBoxFlat-билдеры сейчас; текстурные 9-slice — M7 с ассетами (12.2).
- **Шрифты** — PixelifySans + Rubik (OFL) встроены; пункт M7 «шрифты» фактически закрыт.
- **probe_ui_nav** оставлен в репозитории как повторяемая headless-проверка ручного сценария (единоразовые пробники диагностики удалены).

**Открытые вопросы (приняты вместе с этапом 2026-12-25 — приёмка без возражений):**

- Бейдж «Новое»: правило «до просмотра» (клик/наведение по конкретной карте; иначе — пока способность не просмотрена) получено при разборе записи и реализовано (см. решения); `new_abilities` в профиле — аддитивное поле, версия 1 сохранена (старый файл → пустой список, миграция не нужна). Принято.
- F9 отложен до M6B (принято).

**Дальше:** M6B — «Карта и бой» (`prompts/M6B_ui_map_battle.md`): доска/карта/бой поверх готового слоя забега (RunState/EncounterRunner/`battle_snapshot`/`refresh_outcome` — без зависимостей от сцен; F9 сюда же). UI-оболочка M6A даёт навигацию/тему/компоненты; AIService не autoload — создаётся сценой боя.

### 2026-12-24 — M5 «Слой забега» (принят, коммит `0bf617c`)

**Сделано** (по `prompts/M5_run_layer.md`; подробности контрактов — в разделе «Контракты» выше, подраздел M5):

- **`core/run/run_state.gd` (RunState):** состояние забега (10.4/14.3): `new_run(seed)` — 16 узлов + 6 героев `{xp:0, level:1, abilities:[]}`; frontier-модель (`enter_node` — «назад нельзя»; `complete_node` — дети available, сиблинги demoted, босс → finished won); `to_dict/from_dict` (version 1, round-trip); `run_stats`/`encounter_stats`/`draft_counter`/`battle_snapshot`; `clone`. Отклонения: `current_node_id` — String `""` (не «-1» промпта); `run_stats` дублируется на верхнем уровне `to_dict` (переживает очистку снимка после итогов).
- **`core/run/map_generator.gd` (MapGenerator):** `generate(seed)` — этажи `[1,3,4,4,3,1]`, 16 узлов, id `f<этаж>_<индекс>`, tier по этажу; инварианты 10.2 (монотонность, входящие ≥ 1, достижимость, этажи 1–3: 2–3 исходящих); фикс-проход + доп. рёбра (p=0.45, cap 3) + явные соединения; `map_rng = hash(seed, "map")`. Отклонение: «2–3 варианта» недостижимо для n≥m — генератор максимизирует варианты (нижняя граница max(0, n−m+1) узлов степени 1); см. открытые вопросы.
- **`core/run/encounter_picker.gd` (EncounterPicker):** `assign_encounters(seed, map)` — 11 встреч на 16 узлов по 7.3–7.4: этаж 0 — militia; этажи 1–2 — общий мешок regular с перетасовкой БЕЗ встреч текущего этажа (этаж 2 = все 4 regular); этаж 3 — elite-узлы → elite-пул, остальные → veteran; этаж 4 — [неиспользованный veteran] + regular + militia (filler); этаж 5 — босс; `encounter_rng = hash(seed, "encounter")`. Пулы захардкожены (7.3) — контент не нужен.
- **`core/run/encounter_runner.gd` (EncounterRunner):** драйвер боя (4.3/5.2–5.3/9.1/13.8/14.3): `prepare_stage` (FEN фазы + способности героев + enemy_upgrades ГРУППИРОВКОЙ по цели + параметры стадии + battle_snapshot), `after_move` (взятия/превращения → статистика + подвиг `white_capture`), `finish_stage` → `{outcome: stage_advance|encounter_won|run_lost, ...}` (порядок 13.8: XP → подвиги (босс — финальная фаза, вложенный ctx `boss {white_piece_counts, queen_captured_count}` с позицией финала) → drain → черновики → complete_node), `resolve_pending_drafts` (draft_counter += 1 на каждый, включая пропуск), `restore_stage` (из снимка — ТЕКУЩАЯ фаза), `ai_seed_for`. Профиль duck-typed (null → черновики пропускаются); чистый класс.
- **`autoload/SaveService.gd` (РЕАЛИЗАЦИЯ):** `user://run.json` — `save_run` атомарно (tmp → rename; ошибка — старый файл цел); `load_run` → RunState|null (corrupt → rename `run.corrupt.<ts>.json` + null; версия ≠ 1 → null БЕЗ rename); `delete_run`/`finish_run`/`has_run`; `set_run_path_for_tests`. Не зависит от profile.json.
- **`core/rules/rules.gd` (АДДИТИВНО):** `refresh_outcome(state, events=[])` — перепроверка исхода после внешнего изменения состояния не через `apply_move` (черновик выдал способность после хода — карта атак изменилась, status устарел: иначе «чёрные без ходов при status=0»). Повторения не пересчитываются, триггеры не переигрываются.
- **`core/run/run_simulator.gd` (RunSimulator) + `tools/simulate_run.gd` (CLI):** полный цикл забега (15.6–15.7): зависимости внедряются; политики random (равномерно, `sim_rng = hash(seed, "sim")`) и greedy (1-ply с полной оценкой `Evaluator` — апгрейд с capture-greedy: старая политика гоняла коня b1 по кругу → 0/10 побед, забеги застревали на узле 1); чёрные — `Search` (реальные профили/лимиты, `ai_seed = hash(seed, "ai")`); сохранения на входе в узел + начале стадии + после встречи + итог; статистика профиля runs_started/runs_finished/runs_won/bosses_defeated. CLI: `--seeds=a..b|N`, `--policy`, `--profile=new|full`, `--sandbox` (по умолчанию) /`--no-sandbox`; exit 0/1.
- **Тесты (группа `run`, +28, итого 215):** `test_run_map.gd` (2 × 1000 сидов: инварианты карты + правила picker'а), `test_run_battle.gd` (15: RunState, подготовка стадии, порядок победы (elite-разблокировка ДО черновиков), фазы босса + подвиги по финальной позиции, snapshot restore (текущая фаза), `ach_queen_fallen` ± Феникс, поражение сохраняет профиль, превращения, быстрый симулятор (new+full, детерминизм, реальные user:// целы)), `test_run_save.gd` (11: round-trip, атомарность, corrupt → rename, версия → null без rename, delete, finish-флаг, снимок, независимость от profile.json).

**Как проверено:**

- `godot --headless --path . --script res://tests/run_tests.gd` → **215 passed, 0 failed** (exit 0).
- `-- --full` → **215 passed, 0 failed** (exit 0, deep perft — ядро правил не менялось, кроме аддитивного `refresh_outcome`).
- `-- --filter=test_run` → 28 passed (map 2 + battle 15 + save 11).
- `tools/validate_content.gd` → exit 0 (6/30/11/11/134) — данные M5 не затрагивает.
- CLI-симулятор (реальные AI/данные): `--seeds=1..20 --policy=random --profile=new` → exit 0, 20/20, 0 ошибок, 35.7 c; `--profile=full` → exit 0, 20/20, 35.5 c; `--policy=greedy` new → exit 0, 20/20, 629.6 c (узлы до 3); greedy full → exit 0, 20/20, 490.9 c. Win-rate 0/20 во всех конфигурациях — допустимо по 15.6; детали/исходы/рычаги — `docs/balance_report.md` (раздел M5).
- Реальные `user://run.json`/`profile.json` не затрагиваются тестами (`test_real_user_files_untouched`); песочницы `test_run_*`/`test_sim_*` убираются.

**Найденные баги/нюансы (выучены):**

- **`set_piece_abilities`: target 0..63 с занятой клеткой = КЛЕТКА**, иначе UID — bare uid < 64 молча апгредил бы фигуру на `board[uid]` (encounter_runner передавал uid → апгрейд «не той» фигуры; фикс: `piece.square`).
- **FEN: первое поле = 8-я горизать** — `P7/8/...` = пешка НА a8 → «pawn on rank 8» (тест-FEN белого превращения был задом наперёд).
- **`JSON.parse` → float для всех чисел**: `from_dict` приводит int явно, а `battle_snapshot` хранится как есть (потребители приводит сами) — строгое round-trip сравнение требует нормализации float→int (тест).
- **Устаревший статус после черновиков**: выдача способности после `apply_move` меняет карту атак (доп. атаки способностей), но status остаётся ONGOING → чёрные могут потерять все ходы при status=0. Фикс: `Rules.refresh_outcome` после `resolve_pending_drafts`.
- **Подвиги копятся между прогонами** (мета-прогрессия): в отчётах симулятора — только НОВЫЕ разблокировки; два одновременно запущенных симулятора — конфликт общих файлов песочницы (замечено на практике; запускать последовательно).
- **Процессы-сироты (повтор урока M4):** 10-сидовый greedy-прогон эпохи INF_SCORE висел (ошибка компиляции → `quit()` не достигался); снят через tasklist перед коммитом.
- Ловушки тест-позиций: FEN пата/превращения требует правильной стороны хода и регистра фигур; «Феникс» возвращает ферзя на первую свободную клетку 1-й горизонтали (a1) — сценарий взятия ферзя строился вокруг этого.

**Решения (зафиксированы):**

- **Карта:** «2–3 варианта следующего узла» — нижняя граница max(0, n−m+1) узлов степени 1 (математически: строгая монотонность + входящие ≥ 1 при n≥m); генератор максимизирует варианты (добавление + перенос рёбер); фактический профиль: этаж 0 → 3, этаж 1 → 2–3, этаж 2 (4→4) → ровно 1 хвост (2,2,2,1), этаж 3 (4→3) → ровно 2 хвоста (2,2,1,1), этаж 4 → по 1, босс → 0. Тесты проверяют документированные нижние границы. Открытый вопрос — см. ниже.
- **Picker:** пулы захардкожены по 7.3 (детерминированно и тестируемо; ContentDB не нужен); этажи 1–2 — общий мешок с исключением текущего этажа при перетасовке; militia — filler (защитная ветка, при текущих пулах не срабатывает).
- **EncounterRunner:** `evaluate_event("encounter_won")` — ТОЛЬКО финальная стадия (босс — вложенный ctx с позицией финала); черновики ДО `complete_node` (сид использует current_node_id, 9.1); `draft_counter` в battle_snapshot (отклонение: детерминизм сидов при восстановлении); чёрное превращение — статистика забега не меняется.
- **RunState:** `current_node_id` — String `""` (отклонение от «-1» промпта — JSON-friendly); `run_stats` на верхнем уровне to_dict (отклонение: переживает очистку снимка после итогов; также внутри снимка по 14.3).
- **Greedy-политика:** 1-ply с полной `Evaluator.evaluate` (переиспользует протестированный код M4, без новой шахматной логики); статусные ходы ±MATE_SCORE; ничьи — первый легальный в порядке генерации (детерминизм).
- **SaveService:** версия ≠ 1 → null БЕЗ переименования (файл может прочитать будущая версия); corrupt → rename (игра не теряет «след»).
- **Симулятор:** зависимости внедряются (content/profile/save/AI-override); результат включает диагностику для balance_report (captures/queen_captured/promotions/last_end_reason/last_encounter_white_losses).
- Числа 7.2/7.3/7.4 НЕ менялись (замеры M4 в силе; симуляции подтверждают работу таймера 1500 мс).

**Открытые вопросы (приняты вместе с этапом 2026-12-24 — приёмка без возражений):**

- **Карта:** «2–3 варианта следующего узла» недостижимо для n≥m при строгой монотонности + входящие ≥ 1 (нижняя граница = max(0, n−m+1) узлов степени 1; этаж 2 (4→4) — ровно 1 хвост). Принят вариант (а): ослабление задокументировано (генератор максимизирует варианты; тесты проверяют нижние границы); SPECIFICATION.md не менялся. Вариант (б) (рёбра в пределах этажа / ослабить монотонность) — если когда-нибудь понадобится.
- **`midrun_white.json`** (фикстура boss-баланса, 15.6) — отложен до M8 (принято). Win-rate 0/20 в симуляторе: политики белых — дымовой тест, а не оптимальная игра; для честного boss-баланса нужна более сильная белая сторона.
- Отклонения (`current_node_id` = `""`, top-level `run_stats`, `draft_counter` в снимке) — приняты.

**Дальше:** M6A — «UI-оболочка» (`prompts/M6A_ui_shell.md`): boot/меню/настройки. Слой забега готов к интеграции (RunState/EncounterRunner/SaveService — без зависимостей от сцен; `refresh_outcome` понадобится UI-циклу боя после ходов с черновиками).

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

