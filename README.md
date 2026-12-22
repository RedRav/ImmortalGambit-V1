# Гамбит Бессмертных (Immortal Gambit)

Классические шахматы против AI, оформленные как рогалик: ветвящаяся карта боёв,
опыт и способности фигур-героев, мета-прогресс между забегами.

**Источник истины по правилам и архитектуре:** [`SPECIFICATION.md`](SPECIFICATION.md).
**Журнал разработки:** [`docs/PROGRESS.md`](docs/PROGRESS.md); решения, меняющие
спецификацию, — [`docs/DECISIONS.md`](docs/DECISIONS.md).

## Движок

- Godot **4.8 stable** (проверено: `4.8.stable.mono.official`).
- GDScript 2.0, табы для отступов, UTF-8.
- Окно 1280×720, stretch `canvas_items`, aspect `keep`, фильтр текстур `Nearest`.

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
  `godot --headless --path . --script res://tests/run_tests.gd -- --filter=constants`
- Exit code: `0` — все тесты зелёные, `1` — есть провалы.
- Сводка: `X passed, Y failed`.

Скрипты проверки (запускают тот же раннер из корня проекта):

```powershell
powershell -ExecutionPolicy Bypass -File tools/check.ps1   # Windows
```

```bash
bash tools/check.sh                                        # Linux (GODOT=<путь> — при необходимости)
```

## Проверка контента

`tools/validate_content.gd` (валидация `data/` по разделу 14.1) появится на этапе
M3A; до этого этап проверка контента ограничена тестами выше.

## Экспорт

Экспортные пресеты и команды появятся на этапе M8 (стабилизация).

## Структура проекта

```
res://
  autoload/        # App, Settings, ContentDB, AudioService, SaveService,
                   # ProfileService, EventBus (заглушки; реализация по этапам)
  core/
    rules/         # ядро правил: константы, состояние, генератор ходов, apply_move
    ai/            # оценка, поиск, сервис AI (M4)
    run/           # забег: карта, встречи, черновики (M3B/M5)
    meta/          # профиль и движок подвигов (M3A)
  data/            # JSON-данные: герои, способности, подвиги, встречи (M3A)
  scenes/          # boot.tscn (заглушка); остальные экраны — M6
  ui/              # тема и компоненты UI (M6)
  presentation/    # BattleController, доска, FX (M6/M7)
  assets/          # спрайты, аудио, шрифты, шейдеры (плейсхолдеры → M7)
  localization/    # ru.csv и другие ключи (M6)
  tests/           # headless-раннер и тесты (test_*.gd), fixtures/
  tools/           # check.ps1, check.sh; validate_content.gd — M3A
docs/              # PROGRESS.md, DECISIONS.md, balance_report.md (M8)
prompts/           # тексты задач по этапам M0–M8
```

Подробная цель — раздел 13.2 SPECIFICATION.md.

## Этапы разработки

M0 каркас → M1 базовые шахматы → M2 способности → M3A/M3B прогрессия и данные →
M4 AI → M5 слой забега → M6A/B/C UI → M7 отдача и звук → M8 стабилизация.
