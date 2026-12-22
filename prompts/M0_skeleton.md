# M0 — Каркас проекта

Ты — ведущий разработчик Godot-проекта «Гамбит Бессмертных» (GDScript 2.0, Godot 4.8).
`SPECIFICATION.md` в корне проекта — источник истины. Прочитай разделы 0, 13.2, 15.1, 16.1–16.4, 16.8 и просмотри остальное оглавление.

## ЗАДАЧА M0: создать каркас проекта

1. **Структура папок из раздела 13.2.** Создай папки и файлы-заглушки:
   - `autoload/App.gd`, `Settings.gd`, `AudioService.gd`, `ContentDB.gd`, `SaveService.gd`, `ProfileService.gd`, `EventBus.gd` — минимальные заглушки с комментарием, за что отвечает файл (реализация — на следующих этапах);
   - `core/rules/constants.gd` — реальные константы: цвета `WHITE = 0`, `BLACK = 1`; типы фигур (`king`, `queen`, `rook`, `bishop`, `knight`, `pawn`); коды клеток `a1 = 0 … h8 = 63` (функции `square(file, rank)` и `file_of`/`rank_of` при необходимости); битовая маска рокировки;
   - остальные будущие папки (`core/ai`, `core/run`, `core/meta`, `data/encounters`, `scenes`, `ui/theme`, `ui/components`, `presentation/fx`, `assets/sprites`, `assets/audio`, `assets/fonts`, `assets/shaders`, `localization`, `tests/fixtures`, `tools`, `docs`) — создай пустыми или с `.gitkeep`, если нужно.
2. **`project.godot` для Godot 4.8:**
   - имя проекта «Гамбит Бессмертных» (латиницей в `config/name` — `Immortal Gambit`);
   - окно 1280×720, `canvas_items` stretch, `keep` aspect;
   - фильтр текстур `Nearest` по умолчанию (`rendering/textures/canvas_textures/default_texture_filter`);
   - автозагрузки в порядке: `App`, `Settings`, `ContentDB`, `AudioService`, `SaveService`, `ProfileService`, `EventBus`;
   - главная сцена — минимальный `scenes/boot.tscn` (например, `Control` с `Label` «Гамбит Бессмертных»), чтобы проект запускался без ошибок;
   - табы для отступов, UTF-8.
3. **`tests/run_tests.gd`** — headless-раннер без внешних плагинов:
   - автопоиск `res://tests/test_*.gd`, в каждом файле запускаются методы, начинающиеся с `test_`;
   - поддержка `--filter=<подстрока>` (фильтр по имени файла или теста) через аргументы после `--`;
   - вывод `PASS`/`FAIL` по каждому тесту, понятное сообщение и стек/значения при падении, итоговая сводка `X passed, Y failed`;
   - exit code 0 при успехе и 1 при любом провале;
   - базовый класс/хелперы для проверок (`assert_true`, `assert_eq`, `assert_ne`, `assert_has` и т.п.) — на твоё усмотрение, но с понятными сообщениями;
   - запуск: `godot --headless --path . --script res://tests/run_tests.gd` (в этой среде `godot` доступен в PATH; запасной путь — `D:\Godot\bin\godot.cmd`).
4. **`tests/test_constants.gd`** — тривиальный тест: `a1 == 0`, `h1 == 7`, `a8 == 56`, `h8 == 63`, `square(0, 0) == 0`, `square(7, 7) == 63`, корректность цветов.
5. **`tools/check.ps1` и `tools/check.sh`** — запуск раннера headless; в PowerShell: `$godot = if ($env:GODOT) { $env:GODOT } else { 'godot' }`, затем `& $godot --headless --path . --script res://tests/run_tests.gd`; exit code пробрасывается. В bash — аналогично (`${GODOT:-godot}`).
6. **`.gitignore`**: `.godot/`, `*.tmp`, `export/`, `build/`, `.mono/`, `data_*/` (экспортные кэши).
7. **`README.md`**: версия Godot (4.8 stable), команды запуска, тестов, проверки контента, структура проекта. **`CREDITS.md`** — заготовка со списком будущих ассетов.
8. **`docs/PROGRESS.md`**: добавь запись об этапе M0 — дата, что создано, как запустить тесты, что дальше (M1). Файл `docs/DECISIONS.md` уже существует — не удаляй.

## ОГРАНИЧЕНИЯ

- Не реализуй шахматные правила, способности, AI, UI, мета-прогресс и сохранения на этом этапе — только каркас и заглушки.
- Никаких внешних плагинов и зависимостей (GUT и т.п. не подключать).
- Не меняй `SPECIFICATION.md`.
- Никаких строк на русском в `.gd` вне комментариев/логов — интерфейсные строки пойдут через локализацию начиная с M6 (для boot-заглушки допустим ключ-заглушка).

## КРИТЕРИИ ГОТОВНОСТИ

- [ ] `godot --headless --path . --script res://tests/run_tests.gd` возвращает exit code 0 и печатает `PASS` для теста констант.
- [ ] При намеренно сломанном тесте (проверь и верни обратно) раннер возвращает exit code 1 и печатает `FAIL`.
- [ ] `--filter=constants` запускает только тесты констант.
- [ ] Проект открывается в Godot 4.8 без ошибок в консоли; автозагрузки загружаются.
- [ ] `tools/check.ps1` возвращает 0.
- [ ] `README.md`, `docs/PROGRESS.md`, `.gitignore` заполнены.

## В ОТВЕТЕ

Список созданных файлов, команды запуска, фактический вывод тестов, принятые решения, открытые вопросы.
