# ui/draft_overlay.gd
# DraftOverlay — оверлей черновика способности (SPECIFICATION.md, 11.5; M6C).
# Заголовок «{Имя героя} достигает уровня {N}!», подзаголовок, 1-3 карточки
# (AbilityCard) в ряд по центру: бейдж «Новое!» — способность открыта подвигом
# В ЭТОМ забеге (run-scoped; payload.new_ids), закрытые никогда не показываются.
# Наведение/фокус — подъём+звук ui_hover (AbilityCard); выбор — card_pick,
# вспышка, draft_picked. Клавиши 1-3 по позиции; клик вне карточек игнорируется
# (root STOP, вне карточек ничего не закрывается). Счётчик «Черновик 1 из N»
# (только при N>1). 0 кандидатов — уведомление «Все доступные способности уже
# изучены» без выбора (кнопка «Продолжить»).
#
# Раскладка: структура в _init (ВНЕ дерева), ВСЕ anchors — в _ready (ВНУТРИ):
# грабли M6B — set_anchors_preset(FULL_RECT) вне дерева раздувает rect.
class_name DraftOverlay
extends Control

## Выбор способности (пусто — пропуск: 0 кандидатов).
signal draft_picked(ability_id: StringName)

var _bg: ColorRect = null
var _center: CenterContainer = null
var _panel: PanelContainer = null
var _counter_label: Label = null
var _title_label: Label = null
var _subtitle_label: Label = null
var _cards_container: Control = null
var _cards_box: HBoxContainer = null
var _notice_box: VBoxContainer = null
var _notice_button: Button = null
var _cards: Array[AbilityCard] = []
var _picked := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_bg = ColorRect.new()
	_bg.color = Color(0, 0, 0, 0.55)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)
	_center = CenterContainer.new()
	_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_center)
	_panel = UiFactory.panel(UiTheme.PANEL, UiTheme.PURPLE)
	_center.add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_panel.add_child(box)
	_counter_label = UiFactory.label("")
	_counter_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_counter_label.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	_counter_label.visible = false
	box.add_child(_counter_label)
	_title_label = UiFactory.title_label("")
	box.add_child(_title_label)
	_subtitle_label = UiFactory.label(tr("UI_DRAFT_SUBTITLE"))
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_label.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	box.add_child(_subtitle_label)
	# Контейнер карточек/уведомления (фикс-размер: карточки пересобираются
	# на каждый черновик; панель не дёргается между черновиками).
	_cards_container = Control.new()
	_cards_container.custom_minimum_size = Vector2(720, 280)
	box.add_child(_cards_container)
	_cards_box = HBoxContainer.new()
	_cards_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards_box.add_theme_constant_override("separation", 16)
	_cards_container.add_child(_cards_box)
	_notice_box = VBoxContainer.new()
	_notice_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_notice_box.add_theme_constant_override("separation", 12)
	_notice_box.visible = false
	_cards_container.add_child(_notice_box)
	var notice := UiFactory.label(tr("UI_DRAFT_ALL_STUDIED"))
	notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notice.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	_notice_box.add_child(notice)
	_notice_button = UiFactory.button(tr("UI_CONTINUE"))
	_notice_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_notice_button.pressed.connect(func(): _pick_id(StringName("")))
	_notice_box.add_child(_notice_button)


func _ready() -> void:
	# Anchors ТУТ (в дереве) — см. грабли в шапке файла.
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cards_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	_notice_box.set_anchors_preset(Control.PRESET_FULL_RECT)


## Показ черновика (payload BattleController._build_draft_payload): пересборка
## карточек в момент показа (13.7 — свежий профиль, без кэша).
func setup(payload: Dictionary) -> void:
	_picked = false
	visible = true
	for card in _cards:
		if is_instance_valid(card):
			card.queue_free()
	_cards.clear()
	var hero := StringName(str(payload.get("hero", "")))
	var cards: Array = payload.get("cards", [])
	var new_ids: Array = payload.get("new_ids", [])
	var total := int(payload.get("total", 1))
	var index := int(payload.get("index", 1))
	_counter_label.text = tr("UI_DRAFT_COUNTER").format({"current": index, "total": total})
	_counter_label.visible = total > 1
	_title_label.text = tr("UI_DRAFT_TITLE").format({
		"hero": tr("HERO_" + str(hero).to_upper() + "_NAME"),
		"level": int(payload.get("level", 1)),
	})
	var abilities: Dictionary = ContentDB.abilities
	for card_id_variant in cards:
		var card_id := StringName(str(card_id_variant))
		var card := AbilityCard.new()
		var is_new: bool = new_ids.has(card_id)
		card.setup(abilities.get(card_id, {}), hero, true, is_new)
		if is_new:
			card.set_new_label(tr("UI_DRAFT_NEW_BADGE"))
		card.card_clicked.connect(_on_card_clicked)
		_cards_box.add_child(card)
		_cards.append(card)
	_cards_box.visible = not cards.is_empty()
	_notice_box.visible = cards.is_empty()
	# M7 (12.3 строка 11): карточки «выезжают снизу» — ряд скользит вверх +
	# проявление (0.22 с). _cards_box — ребёнок обычного Control (позиция
	# свободна, контейнер её не перетирает).
	if not cards.is_empty():
		_cards_box.modulate.a = 0.0
		_cards_box.position = Vector2(0, 24)
		var entrance := create_tween()
		entrance.set_parallel(true)
		entrance.tween_property(_cards_box, "modulate:a", 1.0, 0.22)
		entrance.tween_property(_cards_box, "position", Vector2(0, 0), 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	# Фокус на первую карточку (Tab/стрелки/Enter — 11.2); guard: вне дерева
	# grab_focus ERR_FAILs (грабли M6B).
	if not _cards.is_empty() and _cards[0].is_inside_tree():
		_cards[0].grab_focus()


func _on_card_clicked(card: AbilityCard) -> void:
	_pick(card)


func _pick(card: AbilityCard) -> void:
	if _picked or card == null:
		return
	_picked = true
	UiFactory.play_ui_sound("card_pick")
	_fly_card_to_hero(card)


func _pick_id(ability_id: StringName) -> void:
	if _picked:
		return
	_picked = true
	UiFactory.play_ui_sound("card_pick")
	draft_picked.emit(ability_id)


## M7 (12.3 строка 12): выбор карточки — вспышка + «улёт в панель героя»
## (0.18 с). Перерод из HBox (контейнер управляет позицией) в корень оверлея;
## сигнал — ПОСЛЕ полёта (черновик не «прыгает» под карточкой).
func _fly_card_to_hero(card: AbilityCard) -> void:
	var ability_id := card.ability_id
	# --script режим (тесты): оверлей вне дерева — твины не выполняются,
	# emit сразу (иначе draft_picked не дошёл бы до раннера).
	if not is_inside_tree():
		draft_picked.emit(ability_id)
		return
	var start := card.get_global_position()
	var parent := card.get_parent()
	if parent != null:
		parent.remove_child(card)
	add_child(card)
	card.position = start
	card.pivot_offset = card.size * 0.5
	card.modulate = Color(1.8, 1.7, 1.4)
	var target := Vector2(980, 320)  # панель героев (11.3: x≈720…1240).
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(card, "position", target, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(card, "scale", Vector2.ONE * 0.35, 0.18)
	tween.tween_property(card, "modulate", Color(1, 1, 1, 0), 0.18)
	tween.chain().tween_callback(func():
		if is_instance_valid(card):
			card.queue_free()
		draft_picked.emit(ability_id))


## ID карточек слева направо (клавиши 1-3; probe-тесты).
func get_card_ids() -> Array[StringName]:
	var result: Array[StringName] = []
	for card in _cards:
		if is_instance_valid(card):
			result.append(card.ability_id)
	return result


func _unhandled_input(event: InputEvent) -> void:
	if not visible or _picked:
		return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var index := -1
	match (event as InputEventKey).keycode:
		KEY_1:
			index = 0
		KEY_2:
			index = 1
		KEY_3:
			index = 2
		_:
			return
	if index >= 0 and index < _cards.size():
		_pick(_cards[index])
		get_viewport().set_input_as_handled()