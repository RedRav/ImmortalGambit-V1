# M3A — Данные, валидатор и мета-прогресс (ядро профиля и подвигов)

Ты — ведущий разработчик Godot-проекта «Гамбит Бессмертных» (GDScript 2.0, Godot 4.8).
`SPECIFICATION.md` — источник истины. Прочитай разделы 2.1, 5.4–5.5, 6.7–6.9, 13.1–13.2, 13.8, 14.1–14.3, 15.4 (блок «Мета-прогресс»), 16.2 (M3). Используй каркас из M0–M2 (см. `docs/PROGRESS.md`).

## ЗАДАЧА M3A: данные контента, профиль, движок подвигов и `ProfileService` — без UI и без XP/черновиков

### 1. Данные (`data/`)
- **`data/heroes.json`** — 6 героев: `king`, `queen`, `rook`, `bishop`, `knight`, `pawn`. Каждый: `name_key` (`HERO_KING_NAME` и т.п.), `xp_thresholds: [0, 6, 16, 30]`, `ability_pool` из 5 ID. Порядок пула: сначала 3 стартовые способности в порядке строк таблицы 6.7, затем 2 открываемые в порядке строк таблицы 6.7. Пример короля — в 14.1.
- **`data/abilities.json`** — все 30 способностей из 6.1–6.6. Поля по 14.1: `id`, `hero`, `name_key` (`ABL_<ID>_NAME`), `desc_key` (`ABL_<ID>_DESC`), `kind` (`active` для ходов/обменов/перестроения, `passive` для пассивок/иммунитетов/марша/штыка, `trigger` для `queen_phoenix` и `king_last_stand`), `icon` (`res://assets/ui/abilities/<id>.png`), `enemy_allowed`, `usage_scope` (`per_piece` для «1/бой на фигуру», `per_side` для «1/бой на героя», `none` для пассивок и триггеров, у которых счётчик ведётся отдельно — для `queen_phoenix` и `king_last_stand` поставь `per_side`), `unlocked_by_default` (3 стартовые у героя — `true`, 2 открываемые — `false`), `params` (числа из правил: дальности, бонусы XP и т.п. — на твоё усмотрение, но они не должны дублироваться магическими числами в коде там, где это разумно).
  - `enemy_allowed = false` ровно для: XP-пассивок (`king_royal_decree`, `queen_harvest`, `queen_inspiration`, `rook_siege`, `bishop_duelist`, `bishop_blessing`, `knight_raider`, `knight_banner`, `pawn_veterans`, `pawn_phalanx`), `queen_phoenix`, `king_last_stand`. Для остальных 18 — `true` (включая иммунитеты `rook_knight_bane`, `knight_phantom` и `pawn_bayonet`, `pawn_forced_march`).
- **`data/achievements.json`** — 11 подвигов из 6.8. Поля: `id`, `name_key` (`ACH_<ID>_NAME`), `desc_key` (`ACH_<ID>_DESC`), `event` (`white_capture` / `encounter_won` / `boss_defeated`), `reward_abilities` (1–2 ID), `condition` — декларативное условие по типам из 13.8/14.1: `capture_any`, `encounter_won` (фильтры `encounter_id`, `tier`, флаги `require_promoted_to_queen`, `max_white_losses`), `boss_defeated` (фильтры `max_total_pieces`, `min_pieces_of_type: {type: n}`, `min_queen_captured_count`). Награды:
  - `ach_first_capture` → `pawn_bayonet`;
  - `ach_pawn_queen` → `pawn_reform`;
  - `ach_flawless` → `rook_bastion`;
  - `ach_elite_first` → `king_swap`;
  - `ach_elite_towers` → `rook_ghost_step`;
  - `ach_elite_shadows` → `queen_mirror_swap`, `knight_circus`;
  - `ach_king_edge` → `king_last_stand`;
  - `ach_queen_fallen` → `queen_phoenix`;
  - `ach_two_bishops` → `bishop_leap`;
  - `ach_faithful_pawns` → `bishop_blessing`;
  - `ach_two_knights` → `knight_phantom`.
- **`localization/ru.csv`** — ключи и русские тексты для героев (`HERO_*_NAME`), способностей (`ABL_*_NAME`, `ABL_*_DESC` — полные описания из раздела 6 с числами; при числах используй `{...}`-параметры, если так решено в 14.2) и подвигов (`ACH_*_NAME`, `ACH_*_DESC` — названия и условия из 6.8). Строки интерфейса добавятся в M6. CSV в UTF-8, заголовок `keys,ru`.

### 2. `autoload/ContentDB.gd` и `tools/validate_content.gd`
- `ContentDB` загружает и валидирует `heroes.json`, `abilities.json`, `achievements.json`, `localization/ru.csv` (встречи добавит M3B). При ошибке — понятное сообщение в лог и на экран (в debug — файл и поле), загрузка прерывается.
- Валидатор (метод `validate_all()` + отдельный скрипт `tools/validate_content.gd`, запускаемый headless, exit code 1 при ошибках) проверяет:
  - 6 героев, у каждого 5 способностей в пуле, ровно 3 с `unlocked_by_default = true` и 2 с `false`; все ID из пула существуют; `hero` способности совпадает с героем, в пуле которого она стоит;
  - все 30 способностей: метаданные, тип, usage_scope, иконка (файл может ещё не существовать — проверяй только путь), `enemy_allowed` по списку выше; у каждой способности есть обработчик в `AbilitySystem`;
  - 11 подвигов: уникальные ID, `event == condition.type`, каждая открываемая способность (`unlocked_by_default = false`) встречается в наградах ровно одного подвига, ни один подвиг не награждает стартовую способность, наград всего 12, `reward_abilities` существуют, условия валидны для своего типа (существование `encounter_id` проверяется в M3B, пока — формат строки);
  - все ключи `HERO_*`, `ABL_*`, `ACH_*` из данных существуют в `ru.csv` (и наоборот — предупреждение о лишних ключах);
  - нет лишних/неизвестных полей там, где это критично.

### 3. `core/meta/profile.gd` — чистая модель профиля
- `class_name Profile`, `extends RefCounted`. Поля: `version = 1`, `completed_achievements: Array[StringName]`, `stats: Dictionary` (см. схему в 13.8: `runs_started`, `runs_finished`, `runs_won`, `bosses_defeated`, `elites_defeated`, `total_captures`, `total_promotions`).
- `to_dict()` / `from_dict(data)`; `from_dict` игнорирует неизвестные ID подвигов с предупреждением, отсутствующие известные не добавляет.
- `get_unlocked_abilities(content) -> Array[StringName]` = все способности с `unlocked_by_default = true` ∪ награды всех `completed_achievements` (в порядке каталога/пулов, без дублей). `get_unlocked_for_hero(hero_id, content) -> Array[StringName]` — в порядке `ability_pool` героя.
- `is_achievement_completed(id)`, `complete_achievement(id)`. Никаких файлов, autoload-ов и сцен; `Profile` не знает про Godot UI.

### 4. `core/meta/achievement_engine.gd` — чистый движок подвигов
- `class_name AchievementEngine`, статическая функция `evaluate(profile: Profile, event_type: StringName, context: Dictionary, content) -> Array[StringName]` возвращает ID подвигов, которые становятся выполненными ВПЕРВЫЕ (уже выполненные не включаются; идемпотентно; порядок — порядок каталога).
- Типы событий и контекст (13.8):
  - `white_capture`: контекст `{capturing_hero, captured_type, target_square}` → условие `capture_any` (подвиг «Первая кровь»).
  - `encounter_won`: контекст `{encounter_id, tier, white_losses, promoted_to_queen, boss: {...}}`. Условия `encounter_won` (в т.ч. фильтр по `encounter_id`/`tier` и флаги) и при `tier == "boss"` — `boss_defeated`.
  - `boss_defeated`: контекст `{encounter_id, tier, white_piece_counts: {king, queen, rook, bishop, knight, pawn, total}, queen_captured_count}` → условия `boss_defeated`:
    - `ach_king_edge`: `white_piece_counts.total <= 3` (включая короля);
    - `ach_queen_fallen`: `queen_captured_count >= 1`;
    - `ach_two_bishops`: `white_piece_counts.bishop >= 2` (превращённые учитываются);
    - `ach_faithful_pawns`: `white_piece_counts.pawn >= 5` (превращённые пешки не считаются пешками);
    - `ach_two_knights`: `white_piece_counts.knight >= 2` (превращённые учитываются).
  - `ach_pawn_queen`: `promoted_to_queen == true` в контексте победы во встрече;
  - `ach_flawless`: `tier` — `regular` или `elite` (не `boss`) и `white_losses == 0`;
  - `ach_elite_first`: `tier == "elite"` (любая элита);
  - `ach_elite_towers` / `ach_elite_shadows`: победа в конкретной встрече `act1_iron_towers` / `act1_court_shadows`.
- Никаких обращений к файлам/сценам/autoload-ам; все данные — из аргументов. Допустимо передавать `event_type` и `context` так, чтобы `boss_defeated`-условия проверялись и внутри `encounter_won` при `tier == "boss"` и наличии полей `boss` (см. 13.8) — выбери один способ и покрой тестами.

### 5. `core/run/run_stats.gd` — статистика для подвигов
- `class_name RunStats`: `queen_captured_count: int`, `total_captures: int`, `captures_by_hero: Dictionary`, `promotions_total: int`; `to_dict`/`from_dict`/`clone`.
- `class_name EncounterStats`: `encounter_id: StringName`, `white_losses: int`, `promoted_to_queen: bool`, `stage_index: int`; `to_dict`/`from_dict`/`clone`.
- Методы-инкременты (например, `on_white_capture`), чтобы M3B/M5 только вызывали их. Сброс: `EncounterStats` — при входе в новый узел, `RunStats` — при новом забеге.

### 6. `autoload/ProfileService.gd` — реальная реализация (замени заглушку M0)
- Путь по умолчанию `user://profile.json`; для тестов — переопределяемый путь (`set_profile_path_for_tests(path)` или аналог), чтобы тесты НИКОГДА не трогали реальный профиль игрока.
- При старте (`_ready`): загрузить профиль или создать по умолчанию (18 открытых способностей, 0 подвигов), опубликовать сигнал `profile_loaded(profile)`.
- API (13.8): `get_profile()`, `get_unlocked_for_hero(hero_id) -> Array[StringName]`, `get_unlocked_abilities() -> Array[StringName]`, `is_ability_unlocked(id) -> bool`, `get_completed_achievements() -> Array[StringName]`, `is_achievement_completed(id) -> bool`, `evaluate_event(event_type, context) -> Dictionary` (`{new_achievements: Array[StringName], new_abilities: Array[StringName]}`), `drain_unlock_notifications() -> Array`, `reset_profile()`, `set_profile_path_for_tests(path)`.
- `evaluate_event`: вызвать `AchievementEngine.evaluate`, добавить новые подвиги, вычислить новые способности (награды новых подвигов, исключая уже открытые), **сразу** сохранить профиль атомарно (`profile.json.tmp` → `rename`; при ошибке — лог, предупреждение игроку через сигнал/флаг, игра не падает), положить уведомление в FIFO-очередь (`{achievements: [...], abilities: [...]}`), испустить `unlocks_granted(new_achievements, new_abilities)` и вернуть результат. Повторный вызов с тем же событием после сохранения — пустой результат.
- Дополнительно: `reset_profile()` (сброс к стартовому состоянию, запись на диск — но НЕ трогать `run.json`), метод обновления сводной статистики (например, `update_stats(delta: Dictionary)`) с немедленной атомарной записью.
- Загрузка: повреждённый/нечитаемый файл → переименовать в `profile.corrupt.<timestamp>.json`, создать профиль по умолчанию, предупреждение в лог и сигнал; неизвестные ID — игнор с предупреждением; `version` больше текущей — предупреждение и чтение известных полей; меньше — миграция (в MVP только версия 1).
- `ProfileService` — тонкая обёртка: вся логика условий — в `AchievementEngine`, модель — в `Profile`. `core/meta/*` не импортирует `ProfileService`.

### 7. `autoload/ContentDB.gd` — не забудь обновить при изменении данных

## ТЕСТЫ (обязательно; группа `content` и `meta`)

- **Контент:** `validate_content` проходит на реальных данных; тесты на битые данные (дубль ID, стартовая способность в награде, непокрытая открываемая способность, неверный `enemy_allowed`, отсутствующий ключ локализации, неизвестный герой в пуле) возвращают ошибки.
- **Профиль:** новый профиль — 18 открытых (по 3 на героя), 0 подвигов; `get_unlocked_for_hero` в порядке пула; round-trip `to_dict/from_dict`; неизвестные ID игнорируются; открытые способности не хранятся отдельным списком и не могут расходиться с подвигами.
- **Подвиги (по парному позитивному и негативному тесту на каждый из 11):**
  - `ach_first_capture`: срабатывает при первом взятии; повторно не срабатывает;
  - `ach_pawn_queen`: превращение в ферзя + победа → да; превращение в другую фигуру → нет; превращение без победы → нет; превращение в проигранной стадии → нет;
  - `ach_flawless`: победа в regular/elite с `white_losses == 0` → да; с 1 потерей → нет; победа над боссом с 0 потерь → нет; потеря в любой стадии встречи → нет;
  - `ach_elite_first`: любая элита → да; обычная встреча/босс → нет;
  - `ach_elite_towers`: только `act1_iron_towers`; `act1_court_shadows` → нет;
  - `ach_elite_shadows`: только `act1_court_shadows`; открывает обе способности одной транзакцией;
  - боссовые: границы `total <= 3` / `total == 4`; `queen_captured_count >= 1` / `0`; `bishop >= 2` / `1`; `pawn >= 5` / `4`; `knight >= 2` / `1`; проверь, что превращённые пешки считаются слонами/конями, но не пешками (на уровне контекста — тесты движка);
  - идемпотентность: повторный `evaluate` с тем же событием → пусто.
- **`ProfileService`:** `evaluate_event` открывает способность и сразу пишет файл (проверь файл на диске до конца «забега»); новый забег/перезапись `run.json` не сбрасывают профиль; `reset_profile()` возвращает 18/0 и не трогает `run.json`; повреждённый файл переименовывается, создаётся профиль по умолчанию; уведомления в FIFO и `drain_unlock_notifications()` опустошает очередь; ошибка записи не роняет игру (эмулируй недоступный путь).
- Все тесты используют временные файлы (`user://test_...json`) и удаляют их за собой; реальный `user://profile.json` не затрагивается.

## ОГРАНИЧЕНИЯ

- НЕ реализуй: `XpSystem`, `DraftService`, черновики, встречи/босса (это M3B), AI (M4), карту и сохранение забега (M5), UI и звук (M6–M7).
- Не меняй правила в `core/rules/` и способности (M2), кроме мелких исправлений при необходимости.
- `core/meta/*` не импортирует autoload-ы/сцены; `ProfileService` не импортируется из `core/`.
- Не меняй `SPECIFICATION.md`.

## КРИТЕРИИ ГОТОВНОСТИ

- [ ] `validate_content` и все тесты (`content`, `meta`, старые группы) зелёные.
- [ ] В `docs/PROGRESS.md` — запись об M3A: схема данных, API `Profile`/`AchievementEngine`/`ProfileService`/`RunStats`, путь к тестовым профилям, решения.
- [ ] В ответе: файлы, API, результаты тестов, открытые вопросы.

## В ОТВЕТЕ

Файлы, публичные API, результаты тестов, принятые решения, открытые вопросы.
