# tests/test_piece_help.gd
# PieceHelp (M7 фикс ручной проверки, 11.2 «справка по фигуре»): build_rows —
# остатки использований per_piece (ленивый счётчик фигуры) и per_side (строгий
# счётчик стороны), порядок строк = порядок piece.abilities, пропуск способностей
# вне abilities.json, пустой список для пассивов/отсутствующих; инстанцирование
# панели и show_for/hide вне дерева (headless).
# Группа: piece_help (фильтр --filter=piece_help).
extends "res://tests/assertions.gd"

const C := preload("res://core/rules/constants.gd")

## Node-экземпляры, созданные тестами (освобождаются в _teardown).
var _created: Array = []


func _teardown() -> void:
	for item in _created:
		if is_instance_valid(item):
			item.free()
	_created.clear()


## Минимальная замена abilities.json: build_rows проверяет лишь наличие записи;
## scope берётся из встроенного реестра AbilitySystem (не из этой БД).
func _abilities_db() -> Dictionary:
	return {
		"bishop_glide": {"id": "bishop_glide", "name_key": "ABL_BISHOP_GLIDE_NAME", "kind": "active"},
		"bishop_duelist": {"id": "bishop_duelist", "name_key": "ABL_BISHOP_DUELIST_NAME", "kind": "passive"},
		"king_last_stand": {"id": "king_last_stand", "name_key": "ABL_KING_LAST_STAND_NAME", "kind": "trigger"},
		"pawn_reform": {"id": "pawn_reform", "name_key": "ABL_PAWN_REFORM_NAME", "kind": "active"},
	}


func _uses(n: int) -> String:
	return TranslationServer.translate("UI_USES_SIDE").format({"n": n})


func _find_piece(state: GameState, type: StringName, color: int) -> PieceState:
	for uid: int in state.pieces:
		var piece: PieceState = state.pieces[uid]
		if piece.type == type and piece.color == color:
			return piece
	return null


func test_build_rows_per_piece_remaining() -> void:
	var state := GameState.from_fen("4k3/8/8/8/3B4/8/8/4K3 w - - 0 1")
	state.set_hero_abilities(&"bishop", [&"bishop_glide"])
	var bishop := _find_piece(state, &"bishop", C.WHITE)
	assert_not_null(bishop, "белый слон найден на доске")
	if bishop == null:
		return
	var rows := PieceHelp.build_rows(state, bishop, _abilities_db())
	assert_eq(rows.size(), 1, "одна способность — одна строка")
	if rows.size() == 1:
		assert_eq(str(rows[0]["remaining_text"]), _uses(1), "per_piece доступна (нет записи = 1)")
	# Трата: запись 0 в счётчике фигуры (ленивая семантика consumption).
	state.usage[bishop.uid] = {&"bishop_glide": 0}
	var rows_used := PieceHelp.build_rows(state, bishop, _abilities_db())
	assert_eq(rows_used.size(), 1, "строка остаётся после траты")
	if rows_used.size() == 1:
		assert_eq(str(rows_used[0]["remaining_text"]), _uses(0), "per_piece израсходована: остаток 0")


func test_build_rows_per_side_remaining() -> void:
	var state := GameState.from_fen("4k3/8/8/8/8/8/8/4K3 w - - 0 1")
	state.set_hero_abilities(&"king", [&"king_last_stand"])
	var king := _find_piece(state, &"king", C.WHITE)
	assert_not_null(king, "белый король найден на доске")
	if king == null:
		return
	var rows := PieceHelp.build_rows(state, king, _abilities_db())
	assert_eq(rows.size(), 1, "per_side способность — строка")
	if rows.size() == 1:
		assert_eq(str(rows[0]["remaining_text"]), _uses(1), "per_side выдана: счётчик стороны 1")
	# Трата стороны: строгий счётчик в 0.
	state.side_usage[C.WHITE] = {&"king_last_stand": 0}
	var rows_used := PieceHelp.build_rows(state, king, _abilities_db())
	assert_eq(rows_used.size(), 1, "строка остаётся после траты стороны")
	if rows_used.size() == 1:
		assert_eq(str(rows_used[0]["remaining_text"]), _uses(0), "per_side израсходована: остаток 0")


func test_build_rows_skips_unknown_and_passive() -> void:
	var state := GameState.from_fen("4k3/8/8/8/3B4/8/8/4K3 w - - 0 1")
	# Неизвестная в abilities.json — пропускается; пассив — строка без остатка.
	state.set_hero_abilities(&"bishop", [&"bishop_duelist", &"nonexistent_ability"])
	var bishop := _find_piece(state, &"bishop", C.WHITE)
	assert_not_null(bishop, "белый слон найден на доске")
	if bishop == null:
		return
	var rows := PieceHelp.build_rows(state, bishop, _abilities_db())
	assert_eq(rows.size(), 1, "неизвестная способность пропущена")
	if rows.size() == 1:
		assert_eq(str(rows[0]["remaining_text"]), "", "пассив (scope none) — без остатка")
	# Фигура без способностей — пустой список.
	var king := _find_piece(state, &"king", C.WHITE)
	var rows_empty := PieceHelp.build_rows(state, king, _abilities_db())
	assert_eq(rows_empty.size(), 0, "фигура без способностей — 0 строк")


func test_piece_help_show_and_hide() -> void:
	var help := PieceHelp.new()
	_created.append(help)
	assert_not_null(help, "PieceHelp инстанцируется")
	var state := GameState.from_fen("4k3/8/8/8/3B4/8/8/4K3 w - - 0 1")
	state.set_hero_abilities(&"bishop", [&"bishop_glide"])
	var bishop := _find_piece(state, &"bishop", C.WHITE)
	if bishop == null:
		return
	help.show_for(bishop, state, _abilities_db(), Vector2(100.0, 100.0))
	assert_true(help.visible, "show_for — панель видима")
	help.hide_help()
	assert_false(help.visible, "hide_help — панель скрыта")


## Регрессия «вертикального текста» (M7 фикс 3 ручной проверки): лейбл в HBox
## БЕЗ EXPAND_FILL + AUTOWRAP_WORD_SMART (дефолт UiFactory.label) сжимается
## до минимальной ширины и рвётся по одной букве в строку (столбик — грабли
## задокументированы в battle.gd/map.gd). Все лейблы В HBox-строках (заголовок,
## имя способности, остаток) обязаны иметь AUTOWRAP_OFF; лейбл «Способностей
## нет» живёт в VBox — перенос слов там законен.
func test_row_labels_autowrap_off() -> void:
	var help := PieceHelp.new()
	_created.append(help)
	var state := GameState.from_standard()
	state.set_hero_abilities(&"pawn", [&"pawn_reform"])
	var pawn := _find_piece(state, &"pawn", C.WHITE)
	assert_not_null(pawn, "белая пешка найдена на доске")
	if pawn == null:
		return
	help.show_for(pawn, state, _abilities_db(), Vector2(100.0, 100.0))
	var hbox_labels := 0
	for label in _all_labels(help):
		if label.get_parent() is HBoxContainer:
			hbox_labels += 1
			assert_eq(label.autowrap_mode, TextServer.AUTOWRAP_OFF,
				"лейбл в HBox — autowrap OFF: '%s'" % label.text)
	assert_true(hbox_labels >= 3, "панель содержит заголовок + строки (лейблов в HBox >= 3)")


func _all_labels(node: Node) -> Array:
	var result: Array = []
	for child in node.get_children():
		if child is Label:
			result.append(child)
		result.append_array(_all_labels(child))
	return result