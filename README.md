# Гамбит Бессмертных (Immortal Gambit)

Классические шахматы против AI, оформленные как рогалик: ветвящаяся карта боёв,
опыт и способности фигур-героев, мета-прогресс между забегами.

**Источник истины по правилам и архитектуре:** [`SPECIFICATION.md`](SPECIFICATION.md).
**Журнал разработки:** [`docs/PROGRESS.md`](docs/PROGRESS.md); решения, меняющие
спецификацию, — [`docs/DECISIONS.md`](docs/DECISIONS.md); замеры и баланс —
[`docs/balance_report.md`](docs/balance_report.md).

## Движок

- Godot **4.8 stable** (проверено: `4.8.stable.mono.official`).
- GDScript 2.0, табы для отступов, UTF-8. Никаких внешних зависимостей/аддонов.
- Окно 1280×720, stretch `canvas_items`, aspect `keep`, фильтр текстур `Nearest`.

## Как играть

Забег: `меню → новый забег (seed) → карта → выбор узла → брифинг → бой →
итоги боя → карта → … → босс (две фазы) → победа/поражение → итоги забега`.

- Вы всегда играете **белыми** и ходите первыми. Забег — 6 этажей карты (16
  узлов): 5 боёв + босс. Победа в MVP — победить босса (обе фазы).
- Шахматы расширены **способностями** (30 штук: 18 стартовых + 12 открываются
  за подвиги): спецходы, обмены, иммунитеты, триггеры («Феникс», «Последний
  рубеж»), XP-пассивки. У врага — только помеченные `enemy_allowed`.
- За взятия/победы герои получают **XP и уровни** (пороги 6/16/30). Повышение
  уровня → **черновик**: выбор 1 из до 3 открытых способностей героя.
- **Мета-прогресс:** 11 подвигов открывают 12 способностей между забегами
  (экран «Арсенал» — все способности и подвиги, включая закрытые с условием).
- Исходы стадии: мат, пат, троекратное повторение, лимит 100 полуходов;
  любая ничья — поражение белых (13.3).

Управление:

- Ход — **drag-and-drop** или **клик-клик** (взять фигуру → поставить).
- **ПКМ / F1** по фигуре — справка: способности + остатки использований
  (работает для любой фигуры, включая чёрные).
- **Esc** — пауза (настройки/справка — оверлеи боя). **Space** — ×3 скорость
  анимаций. **F7** — FPS и debug-состояние (только debug-сборка).
- F5 (+10 XP всем), F6 (пропустить бой), F8 (перегенерировать карту),
  F9 (открыть все подвиги) — только debug-сборка (14.4).
- Настройки: громкости (SFX/музыка), «Уменьшить движение», скорость
  анимаций, язык (MVP: русский), сброс прогресса (двойное подтверждение:
  окно → ввести слово СБРОС).

## Запуск

```powershell
# из корня проекта (godot должен быть в PATH, либо укажите путь в $env:GODOT)
godot --path .
```

Запасной вариант, если `godot` не в PATH:

```powershell
D:\Godot\bin\godot.cmd --path .
```

## Тесты

Headless-раннер без внешних плагинов:

```powershell
godot --headless --path . --script res://tests/run_tests.gd
```

- Запуск одной группы/файла: добавить `-- --filter=<подстрока>` (фильтр по имени
  файла или метода теста), например:
  `godot --headless --path . --script res://tests/run_tests.gd -- --filter=chess_rules`
- Exit code: `0` — все тесты зелёные, `1` — есть провалы.
- Сводка: `X passed, Y failed`. Полный набор (глубокий perft): `-- --full=1`.

Полный набор проверки (15.1: headless-загрузка + валидация + тесты + 20 забегов):

```powershell
powershell -ExecutionPolicy Bypass -File tools/check.ps1   # Windows
```

```bash
bash tools/check.sh                                        # Linux (GODOT=<путь> — при необходимости)
```

Интеграционные пробы (сценарии целиком, вне раннера):

```powershell
# Навигация UI (headless): меню->забег->карта->бой->итог->меню; exit 0 = ок
godot --headless --path . res://tests/probe_ui_nav.tscn --quit-after 600
# Производительность (ТОЛЬКО оконный режим, headless-FPS бессмысленен):
godot --path . res://tests/probe_perf.tscn
```

## Проверка контента

```powershell
godot --headless --path . --script res://tools/validate_content.gd
```

Валидация `data/` (герои/способности/подвиги/встречи — 14.1) и
`localization/ru.csv` (все ключи ссылаются, сиротских нет). Exit 0 — контент
валиден; ошибки и предупреждения печатаются.

## Симулятор забегов (15.6)

```powershell
godot --headless --path . --script res://tools/simulate_run.gd -- --seeds=1..100 --policy=random
godot --headless --path . --script res://tools/simulate_run.gd -- --seeds=1..50 --policy=greedy --profile=full
```

- `--seeds=N` / `--seeds=a..b` — семена; `--policy=random|greedy|strong`
  (strong — M8: белые через Search veteran, наблюдение «забег проходим»);
  `--profile=new|full`; `--tag=X` — изолированная песочница `user://test_sim_X_*`
  (параллельные прогоны не конфликтуют за файлы). Песочница по умолчанию —
  реальные `run.json`/`profile.json` не затрагиваются (`--no-sandbox` — отключить).

## Балансовый прогон босса (15.6/9.2)

```powershell
godot --headless --path . --script res://tools/balance_boss.gd -- --seeds=20 --configs=veteran,elite
```

20 партий `veteran` (белые) против `boss` (чёрные) и 20 партий `elite` против
`boss`; белые — фикстура `tests/fixtures/midrun_white.json` (3-й уровень + по 2
стартовые способности, черновики пропускаются); обе фазы босса через
EncounterRunner. Цель winrate белых 35–65% — вердикт в итоговой строке.
Итоговая строка также печатает тайминги ходов AI (15.7): медиана/p95/макс/<500 мс.

**Методика (M8):** у профилей veteran/elite/boss `margin_cp=0` и `noise_max=0`
=> поиск детерминирован, сид влияет только на порядок ходов/таймер-обрезку —
**эталонный прогон — `margin=0`** (как в команде выше). `--margin=N` —
инструментальный допуск (равномерный выбор из ходов в пределах N от лучшего):
партии расходятся по сидам статистически; использовать только как дополнительный
инструмент диагностики. Чёрные всегда эталонные. Результаты — в
`docs/balance_report.md`.

## Экспорт

Пресеты: **Windows Desktop** и **Linux** (`export_presets.cfg`, вывод в `build/`,
`tests/`+`tools/` исключены из сборки). Оба пресета — single-file: pck встроен
в исполняемый файл (`embed_pck=true`), рядом ничего класть не нужно:
`build/ImmortalGambit.windows.exe` (~101 МБ), `build/ImmortalGambit.x86_64`
(~74 МБ).

```powershell
godot --headless --path . --export-release "Windows Desktop"
godot --headless --path . --export-release "Linux"
```

**Шаблоны экспорта** (один раз): в редакторе `Editor → Manage Export
Templates → Download and Install`, либо вручную — скачать
`Godot_v4.8-stable_mono_export_templates.tpz` (или standard-вариант, если
редактор не .NET) с [релизов Godot 4.8](https://github.com/godotengine/godot/releases)
и распаковать в `%APPDATA%\Godot\export_templates\` (для .NET-редактора
ожидается папка `4.8.stable.mono\`). Без шаблонов экспорт завершается ошибкой
«Шаблоны экспорта не найдены по ожидаемому пути…».

## Структура проекта

```
res://
  autoload/        # App, Settings, ContentDB, AudioService, SaveService,
                   # ProfileService, EventBus
  core/
    rules/         # ядро правил: константы, состояние, генератор ходов, apply_move,
                   # способности, карта атак, события (чистые RefCounted-классы)
    ai/            # evaluator, поиск (iterative deepening), профили, AIService (поток)
    run/           # забег: карта, выбор встреч, EncounterRunner, черновики, симулятор
    meta/          # профиль и движок подвигов
  data/            # JSON-данные: герои, способности, подвиги, встречи
  scenes/          # boot, меню, карта, бой, настройки, справка, арсенал
  ui/              # тема (UiTheme), фабрика контролов, компоненты (карточки, тултипы)
  presentation/    # BattleController (FSM 13.7), доска, PieceArt, DragLean, Juice (FX)
  assets/          # спрайты, аудио, шрифты (плейсхолдеры — tools/gen_placeholders.gd)
  localization/    # ru.csv (287 ключей)
  tests/           # headless-раннер, тесты (test_*.gd), fixtures/ (midrun_white.json)
  tools/           # check.ps1/sh, validate_content, simulate_run, balance_boss,
                   # measure_ai, gen_placeholders, board_preview
docs/              # PROGRESS.md, DECISIONS.md, balance_report.md
prompts/           # тексты задач по этапам M0–M8
```

Подробная цель — раздел 13.2 SPECIFICATION.md.

## Известные ограничения MVP

- Художественные ассеты — процедурные плейсхолдеры (`tools/gen_placeholders.gd`,
  CC0, фиксированный сид); замена финальным артом — file-first, без правок кода
  (пути через AssetCatalog). Музыка — WAV-лупы (у Godot 4 нет OGG-энкодера;
  финальные ассеты — OGG/MP3).
- Локализация — только русская (английская — v1.0).
- Нет поддержки геймпада, достижений Steam, актов II–III, регалий, событий,
  лавки (v1.0 — раздел 2.2).
- Аварийный таймер AI завязан на системное время: результаты симуляций/
  балансных прогонов машинно-зависимы (детерминированы сиды и параметры,
  не wall-clock); зафиксировано в `docs/balance_report.md`.
- Headless-завершение иногда рапортит 2 leaked audio-инстанса (гонка
  Dummy-драйвера Godot 4.8; оконный режим чист) — артефакт движка, не утечка.

## Этапы разработки

M0 каркас → M1 базовые шахматы → M2 способности → M3A/M3B прогрессия и данные →
M4 AI → M5 слой забега → M6A/B/C UI → M7 отдача и звук → M8 стабилизация (MVP).
