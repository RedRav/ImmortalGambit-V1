# core/run/draft_service.gd
# Черновики способностей (SPECIFICATION.md, 5.3, 13.7): кандидаты, детерминированный
# выбор 3 карточек, применение выбора. ЧИСТЫЙ СЕРВИС: НЕ импортирует
# ProfileService/сцены/autoload-ы. Открытые способности (unlocked_ids) НЕ
# кэшируются — их передаёт вызывающий код в момент формирования каждого
# черновика (в бою — ProfileService.get_unlocked_for_hero(hero); 13.7). Сервис
# хранит только пулы героев (ability_pool — статичны, из data/heroes.json через
# ContentDB.get_content()).
#
# Детерминизм: сид черновика = hash(run_seed, "draft", node_id, stage_index,
# draft_counter, signature_of_unlocked). одинаковые seed+профиль → одинаковые
# карточки; повторное формирование с тем же draft_counter предложение не меняет.
class_name DraftService
extends RefCounted

const DRAFT_TAG := "draft"

var _content: Dictionary = {}
## hero_id (StringName) -> ability_pool (Array[StringName], порядок пула).
var _pools: Dictionary = {}


func _init(content: Dictionary = {}) -> void:
	set_content(content)


## Установить контент (контракт ContentDB.get_content()); пересобрать пулы.
func set_content(content: Dictionary) -> void:
	_content = content
	_pools.clear()
	var heroes: Dictionary = _content.get("heroes", {})
	for hero_key in heroes.keys():
		var hero_id := StringName(str(hero_key))
		var record = heroes[hero_key]
		if record is Dictionary:
			_pools[hero_id] = (record as Dictionary).get("ability_pool", [])


## Пул способностей героя (порядок ability_pool; пусто — герой неизвестен).
func pool_for(hero_id: StringName) -> Array:
	return _pools.get(StringName(str(hero_id)), [])


## Кандидаты черновика: способности пула героя, которые (а) открыты в профиле
## (unlocked_ids) и (б) ещё не взяты героем в забеге (taken_ids). Порядок —
## как в ability_pool (5.3).
func get_candidates(hero_id: StringName, unlocked_ids: Array, taken_ids: Array) -> Array[StringName]:
	var result: Array[StringName] = []
	var hero := StringName(str(hero_id))
	for id in pool_for(hero):
		var sn := StringName(str(id))
		if _contains_id(unlocked_ids, sn) and not _contains_id(taken_ids, sn):
			result.append(sn)
	return result


## Способности, уже взятые героем в этом забеге (state.heroes[hero].abilities).
static func taken_for_hero(state: GameState, hero_id: StringName) -> Array[StringName]:
	var result: Array[StringName] = []
	var hero := StringName(str(hero_id))
	if state.heroes.has(hero):
		var hero_data: Dictionary = state.heroes[hero]
		for id in hero_data.get("abilities", []):
			result.append(StringName(str(id)))
	return result


## Детерминированный выбор карточек (5.3): если кандидатов <= 3 — все (в порядке
## пула); если > 3 — выбрать 3 разные по seed и вернуть В ПОРЯДКЕ ПУЛА.
## candidates должны быть в порядке пула (как возвращает get_candidates).
static func select_cards(candidates: Array, rng_seed: int) -> Array[StringName]:
	var ordered: Array[StringName] = []
	for id in candidates:
		ordered.append(StringName(str(id)))
	if ordered.size() <= 3:
		return ordered
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var available: Array[int] = []
	for index in ordered.size():
		available.append(index)
	var picked: Array[int] = []
	while picked.size() < 3:
		var k := rng.randi_range(0, available.size() - 1)
		picked.append(available[k])
		available.remove_at(k)
	picked.sort()
	var result: Array[StringName] = []
	for index in picked:
		result.append(ordered[index])
	return result


## Сид черновика (5.3): hash(run_seed, "draft", node_id, stage_index,
## draft_counter, signature_of_unlocked). Детерминирован (в пределах версии).
static func draft_seed(run_seed: int, node_id: String, stage_index: int, draft_counter: int, unlocked_ids: Array) -> int:
	var signature := signature_of_unlocked(unlocked_ids)
	var payload := "%d,%s,%s,%d,%d,%s" % [run_seed, DRAFT_TAG, node_id, stage_index, draft_counter, signature]
	return hash(payload)


## Детерминированная строка из ID открытых способностей (отсортированные через
## запятую): одинаковый профиль → одинаковая подпись → одинаковый сид.
static func signature_of_unlocked(unlocked_ids: Array) -> String:
	var ids: Array[String] = []
	for id in unlocked_ids:
		ids.append(str(id))
	ids.sort()
	return ",".join(ids)


## Применить выбор черновика: ability_id добавляется герою (state.heroes[hero].
## abilities) и ВСЕМ живым белым фигурам его типа (и будущим превращённым —
## через heroes[hero].abilities; GameState.grant_hero_ability). Запись убирается
## из pending_drafts. Если ability_id пуст (0 кандидатов / нет выбора) — черновик
## ПРОПУСКАЕТСЯ без выбора (событие DraftSkipped; это не ошибка; 5.3).
## Возвращает {hero, ability, picked, skipped, removed_draft, events}.
func resolve_pick(state: GameState, hero_id: StringName, ability_id: StringName, _content: Dictionary = {}) -> Dictionary:
	var hero := StringName(str(hero_id))
	var ability := StringName(str(ability_id))
	var events: Array = []
	var result := {
		"hero": hero, "ability": ability,
		"picked": false, "skipped": false, "removed_draft": false,
		"events": events,
	}
	result["removed_draft"] = _remove_pending_draft(state, hero)
	# Мягкая проверка: способность должна быть в пуле героя (иначе — ошибка вызова).
	var pool: Array = pool_for(hero)
	if ability != StringName("") and not pool.is_empty() and not _contains_id(pool, ability):
		push_warning("DraftService: способность '%s' не в пуле героя '%s'" % [ability, hero])
	if ability == StringName(""):
		result["skipped"] = true
		events.append({"type": GameEvents.DRAFT_SKIPPED, "hero": str(hero)})
		return result
	state.grant_hero_ability(hero, ability)
	result["picked"] = true
	events.append({"type": GameEvents.DRAFT_RESOLVED, "hero": str(hero), "ability": str(ability)})
	return result


## Убрать первую запись черновика этого героя из очереди; true — если удалена.
static func _remove_pending_draft(state: GameState, hero: StringName) -> bool:
	var hero_string := str(hero)
	for index in state.pending_drafts.size():
		var entry = state.pending_drafts[index]
		if entry is Dictionary and str((entry as Dictionary).get("hero", "")) == hero_string:
			state.pending_drafts.remove_at(index)
			return true
	return false


static func _contains_id(ids: Array, id: StringName) -> bool:
	for candidate in ids:
		if StringName(str(candidate)) == id:
			return true
	return false