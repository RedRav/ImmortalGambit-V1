# Credits — «Гамбит Бессмертных»

Файл заполняется по мере подключения ассетов; предпочтение — CC0/OFL
(SPECIFICATION.md, 12.2). До подключения финальных художественных ассетов
используются процедурные плейсхолдеры (генератор `tools/gen_placeholders.gd`,
CC0, фиксированный сид); код не зависит от конкретных файлов: все пути
file-first через AssetCatalog — замена файла тем же именем не требует
правок кода.

## Шрифты

| Шрифт | Назначение | Лицензия | Источник |
|---|---|---|---|
| Pixelify Sans | заголовки, пиксельный, кириллица | OFL 1.1 | https://github.com/eifetx/Pixelify-Sans (также Google Fonts); © 2021 The Pixelify Sans Project Authors |
| Rubik | основной текст, кириллица | OFL 1.1 | https://github.com/googlefonts/rubik (также Google Fonts); © 2015 The Rubik Project Authors |

Тексты лицензий — рядом со шрифтами (`assets/fonts/*-OFL.txt`); полный текст
OFL: https://scripts.sil.org/OFL. Подключены с M6A (`assets/fonts/*.ttf`).

## Спрайты фигур

- 6 типов × 2 цвета = 12 спрайтов 40×40 px (отрисовка 2×, Nearest);
  для босса допустима перекраска/оверлей. — подключены (M7, процедурные
  плейсхолдеры из `PieceArt`, `assets/pieces/{w,b}_{type}.png`; финальная
  рисовка заменяет файлы без правок кода).

## Иконки

- 30 иконок способностей + иконки типов (активная/пассивная/триггер). —
  подключены (M7, процедурные: тёмный фон + рамка цвета типа + силуэт фигуры
  + значок типа; `assets/ui/abilities/`, `assets/ui/kinds/`).
- UI: 9-slice панелей, кнопок, карточек, полос XP, вкладок «Арсенала»,
  рамки/печати подвига, оверлей закрытой способности. — подключены (M7,
  процедурные 32×32, поле 8 px; `assets/ui/textures/` — panel/card/row/
  button_normal/hover/pressed/disabled/focus/frame/seal/tab/tab_active/
  locked/xp_bar_bg/xp_bar_fill; фолбэк StyleBoxFlat в коде сохранён).

## Доска и карта

- Тайлы светлой/тёмной клетки, рамка, подсветки (выбор, последний ход, шах,
  ход, взятие, спецход, обмен). — тайлы подключены (M7, процедурные 80×80,
  `assets/board/tile_light/dark.png`); рамка и подсветки — рисуются кодом
  (BoardView/Juice), текстуры не требуются.
- Фон карты, узлы (обычный/элита/босс/пройденный/доступный), линии, маркер. —
  фон и 4 медальона узлов подключены (M7, процедурные, `assets/map/`);
  линии/маркер/декор (череп/корона/галочка) — рисуются кодом поверх.

## Частицы

- Квадратные «пылинки» 4–8 px (2–3 цвета), искры, вспышка. — подключены
  (M7, процедурные `assets/particles/dust/spark/flash/vignette.png`;
  код имеет квадратный fallback без файла; виньетка шаха — текстура или
  градиент кодом).

## Аудио

- SFX (см. 12.5): `ui_click`, `ui_hover`, `ui_back`, `pickup` ×3, `drop` ×3,
  `capture` ×3, `capture_heavy`, `invalid`, `check`, `checkmate`,
  `special_move`, `swap`, `promote`, `level_up`, `card_pick`,
  `achievement_unlock`, `victory`, `defeat`, `boss_intro`, `boss_phase`. —
  подключены (M7, 26 процедурных WAV 16-bit 44.1 kHz, `assets/audio/sfx/`;
  при отсутствии файла AudioService играет процедурный fallback-тон).
- Музыка: меню, карта, обычный бой, бой с боссам (в MVP допускается одна боевая
  тема и одна тема босса). — подключены (M7, 4 процедурных WAV-лупа,
  `assets/audio/music/`; цикл выставляется кодом `AudioStreamWAV.loop_mode` —
  у Godot 4 нет OGG-энкодера; для финальных ассетов — OGG/MP3-лупы, заметка
  в PROGRESS.md M7).

## Сторонние библиотеки

- Пока нет: раннер тестов и тулзы — собственные скрипты без зависимостей.

## Заметки M8 (стабилизация)

- Экспорт проверен (Godot 4.8.stable.mono, пресеты Windows/Linux, вывод
  `build/`; шаблон mono — 1.2 ГБ, держится на D: через junction
  `%APPDATA%\Godot\export_templates` — см. README «Экспорт»). Windows:
  single-file exe (embed_pck=true, ~101 МБ); Linux: single-file (~74 МБ).
  `tests/` и `tools/` исключены из сборок (exclude_filter).
- Экспортная сборка smoke-тестирована (headless + оконный режим, exit 0,
  0 ошибок). Три корня проблем packaged-сборки найдены и исправлены (M8):
  1. **Литерал `"\ufeff"` в упакованной сборке компилируется в пустую строку**
     (ошибка компилятора Godot 4.8; в проекте литерал цел) — все проверки BOM
     replacements переведены на сравнение кодовой точки `unicode_at(0) == 0xFEFF`
     (ContentDB ×2, SaveService, ProfileService).
  2. **`FileAccess.file_exists` не видит remap-ы экспорта** (исходники заменяются
     импортированными ресурсами PNG→ctex / WAV→sample / TTF→fontdata +
     remap-таблица; `ResourceLoader.exists/load` — видит) — 8 замен в
     AssetCatalog/UiTheme/AudioService; до фикса ВСЕ ассеты падали в
     плейсхолдеры в packaged-сборке.
  3. **ru.csv не попадал в pck** (csv-импортёр упаковывал только translation) —
     `importer="keep"` в `localization/ru.csv.import`: в сборку упакованы и
     сырой csv (чтение ContentDB), и translation.
- Остаточное предупреждение headless-прогона packaged-сборки («2 ObjectDB
  instances leaked at exit; menu.wav in use») — гонка audio-драйвера Dummy при
  завершении headless-процесса (AudioStreamWAV + playback, refcount 1); в
  оконном режиме отсутствует; движковый артефакт, не утечка игры (детали —
  docs/PROGRESS.md M8).
