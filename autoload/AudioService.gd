# autoload/AudioService.gd
# AudioService — звук (SPECIFICATION.md, 12.5; задача M7).
# Шины Master -> Music/SFX/UI создаются ЗДЕСЬ (Settings._ready выполняется
# раньше — порядок автозагрузок 13.2 — и применяет громкости после нас).
# SFX: пул голосов <= 16 (round-robin, старый голос «крадётся» при серии),
# у pickup/drop/capture по 3 WAV-варианта + разброс высоты +/-3%, процедурный
# fallback-тон при отсутствии файла (неизвестный id не роняет игру).
# Музыка: кроссфейд 0.6-1.0 c между темами menu/map/battle/boss ( WAV-лупы,
# loop выставляется здесь — у Godot 4 нет кодировщика OGG). Limiter Master
# <= -1 dBFS (пики, 12.5). Громкости — из Settings (применяются на лету).
# Все вызовы звука в проекте — ТОЛЬКО через play_sfx/play_music (прямой звук
# из Rules запрещён, 12.5).
extends Node

const BUS_NAMES := ["Music", "SFX", "UI"]
const SFX_DIR := "res://assets/audio/sfx/"
const MUSIC_DIR := "res://assets/audio/music/"
## Пул голосов SFX (12.5: <= 16).
const MAX_VOICES := 16
## Семьи с тремя WAV-вариантами + разброс высоты +/-3% (12.5).
const VARIANT_FAMILIES := ["pickup", "drop", "capture"]
## Префикс интерфейсных SFX -> шина UI (остальное -> SFX).
const UI_SFX_PREFIX := "ui_"
## Сцены -> тема музыки (12.5). battle: сцена сама играет boss/battle (tier).
const SCENE_MUSIC := {
	"main_menu": "menu",
	"map": "map",
	"run_result": "menu",
	"arsenal": "map",
	"battle": "battle",
}
## Кроссфейд музыки по умолчанию (12.5: 0.6-1.0 c).
const MUSIC_FADE := 0.8

var _players: Array[AudioStreamPlayer] = []
var _stream_cache: Dictionary = {}
var _next_voice := 0
var _music_a: AudioStreamPlayer = null
var _music_b: AudioStreamPlayer = null
var _current_music := ""
var _music_fade: Tween = null
var _missing_warned: Dictionary = {}


func _ready() -> void:
	_ensure_buses()
	_ensure_pool()
	_ensure_music_players()
	Settings.apply_to_audio()
	if not Settings.settings_changed.is_connected(_on_settings_changed):
		Settings.settings_changed.connect(_on_settings_changed)
	if not App.scene_changed.is_connected(_on_scene_changed):
		App.scene_changed.connect(_on_scene_changed)
	# Текущая сцена могла смениться до нашего _ready (порядок автозагрузок).
	_apply_current_scene_music()


func _exit_tree() -> void:
	# Остановить музыку и твин кроссфейда ПРИ выходе: иначе играющий
	# AudioStreamWAV + его playback висят в ObjectDB (утечка при завершении).
	if _music_fade != null and _music_fade.is_valid():
		_music_fade.kill()
	_music_fade = null
	for player in [_music_a, _music_b]:
		if player != null and is_instance_valid(player):
			player.stop()
	_music_a = null
	_music_b = null


func _ensure_buses() -> void:
	for bus_name in BUS_NAMES:
		if AudioServer.get_bus_index(bus_name) < 0:
			# add_bus() в Godot 4 возвращает void — новый bus в конце списка.
			AudioServer.add_bus()
			var index := AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, bus_name)
			AudioServer.set_bus_send(index, "Master")
	# Limiter Master: пики <= -1 dBFS (12.5) — серия быстрых ходов не клиппит.
	var master := AudioServer.get_bus_index("Master")
	if master >= 0 and AudioServer.get_bus_effect_count(master) == 0:
		var limiter := AudioEffectLimiter.new()
		# Пики <= -1 dBFS (12.5); мягкое сжатие верха — параметрами лимитера
		# (в Godot 4.8 у AudioEffectLimiter НЕТ булева soft_clip).
		limiter.ceiling_db = -1.0
		limiter.soft_clip_db = -6.0
		limiter.soft_clip_ratio = 6.0
		AudioServer.add_bus_effect(master, limiter)


func _ensure_pool() -> void:
	for i in _players.size():
		var player := _players[i]
		if not is_instance_valid(player):
			_players[i] = _make_voice()
	while _players.size() < MAX_VOICES:
		_players.append(_make_voice())


func _make_voice() -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = &"SFX"
	add_child(player)
	return player


func _ensure_music_players() -> void:
	if _music_a == null or not is_instance_valid(_music_a):
		_music_a = _make_music_player()
	if _music_b == null or not is_instance_valid(_music_b):
		_music_b = _make_music_player()


func _make_music_player() -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = &"Music"
	add_child(player)
	return player


func _on_settings_changed(_key: String, _value: Variant) -> void:
	Settings.apply_to_audio()


# ============================================================================
# SFX (12.5)
# ============================================================================

## Воспроизведение SFX. pitch_variation — добавка к pitch_scale (0 = без
## сдвига); volume_db — добавка к громкости голоса. Неизвестный id / отсутствующий
## файл -> процедурный fallback-тон (тихий, 0.1 c), без падения и без спама
## в логе (предупреждение — один раз на id).
func play_sfx(sfx_id: String, pitch_variation: float = 0.0, volume_db: float = 0.0) -> void:
	_ensure_buses()
	_ensure_pool()
	var stream := _resolve_sfx_stream(sfx_id)
	if stream == null:
		return
	var player := _take_voice()
	player.bus = &"UI" if sfx_id.begins_with(UI_SFX_PREFIX) else &"SFX"
	player.stream = stream
	var pitch := 1.0 + pitch_variation
	# Разброс высоты +/-3% для pickup/drop/capture (12.5).
	if VARIANT_FAMILIES.has(sfx_id):
		pitch += randf_range(-0.03, 0.03)
	player.pitch_scale = clampf(pitch, 0.5, 2.0)
	player.volume_db = volume_db
	# В --script режиме (тесты) автозагрузки ВНЕ дерева — play() ругался бы
	# «Playback can only happen...»; в игре автозагрузка в дереве -> играет.
	if player.is_inside_tree():
		player.play()


## Свободный голос round-robin; все заняты — крадём старый (серия быстрых
## ходов не растит пул, 12.5/12.6).
func _take_voice() -> AudioStreamPlayer:
	for offset in _players.size():
		var index := (_next_voice + offset) % _players.size()
		var player := _players[index]
		if not player.playing:
			_next_voice = (index + 1) % _players.size()
			return player
	_next_voice = (_next_voice + 1) % _players.size()
	return _players[_next_voice]


## Поток SFX: варианты pickup/drop/capture (_1.._3, случайный существующий)
## -> одиночный файл -> fallback-тон. Кэш по пути.
func _resolve_sfx_stream(sfx_id: String) -> AudioStreamWAV:
	if VARIANT_FAMILIES.has(sfx_id):
		var candidates: Array[String] = []
		for suffix in ["1", "2", "3"]:
			candidates.append(sfx_id + "_" + suffix)
		candidates.shuffle()
		for candidate in candidates:
			var variant := _load_sfx_file(candidate)
			if variant != null:
				return variant
	else:
		var single := _load_sfx_file(sfx_id)
		if single != null:
			return single
	return _fallback_tone(sfx_id)


func _load_sfx_file(sfx_id: String) -> AudioStreamWAV:
	var path := SFX_DIR + sfx_id + ".wav"
	if _stream_cache.has(path):
		return _stream_cache[path] as AudioStreamWAV
	# M8 (экспорт): ResourceLoader.exists — WAV подменяется AudioStreamWAV-
	# ресурсом (+ remap) в упакованной сборке; FileAccess.file_exists слеп.
	if not ResourceLoader.exists(path):
		return null
	var loaded: Variant = load(path)
	if loaded is AudioStreamWAV:
		_stream_cache[path] = loaded
		return loaded as AudioStreamWAV
	return null


## Процедурный fallback (12.5: «плейсхолдер-тон при отсутствии файла»):
## тихий тон 0.1 c, частота — от хэша id (разные id звучат по-разному).
func _fallback_tone(sfx_id: String) -> AudioStreamWAV:
	var cache_key := "fallback|" + sfx_id
	if _stream_cache.has(cache_key):
		return _stream_cache[cache_key] as AudioStreamWAV
	if not _missing_warned.has(sfx_id):
		_missing_warned[sfx_id] = true
		push_warning("AudioService: SFX '%s' не найден — fallback-тон" % sfx_id)
	var freq := 300.0 + fmod(float(absi(sfx_id.hash())), 500.0)
	var n := int(0.1 * 44100.0)
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in n:
		var t := float(i) / 44100.0
		var env := clampf(float(i) / 176.0, 0.0, 1.0) * exp(-6.0 * t / 0.1)
		var sample := sin(TAU * freq * t) * 0.2 * env
		var v := int(clampf(sample, -1.0, 1.0) * 32767.0)
		bytes[i * 2] = v & 0xFF
		bytes[i * 2 + 1] = (v >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 44100
	wav.stereo = false
	wav.data = bytes
	_stream_cache[cache_key] = wav
	return wav


# ============================================================================
# Музыка (12.5)
# ============================================================================

## Играет тему (menu/map/battle/boss) с кроссфейдом fade секунд. Повторный
## вызов той же темы — no-op. Нет файла — текущая тема гаснет, тишина (без
## падения; предупреждение один раз на тему).
func play_music(track: String, fade: float = MUSIC_FADE) -> void:
	if track.is_empty():
		return
	if track == _current_music and (_music_a != null and _music_a.playing or _music_b != null and _music_b.playing):
		return
	_ensure_buses()
	_ensure_music_players()
	var stream := _load_music_stream(track)
	if stream == null:
		if not _missing_warned.has("music|" + track):
			_missing_warned["music|" + track] = true
			push_warning("AudioService: музыка '%s' не найдена — тишина" % track)
		_fade_out_current(maxf(fade, 0.2))
		_current_music = track
		return
	var fade_sec := clampf(fade, 0.6, 1.0)
	var target := _music_a
	var old := _music_b
	if old != null and old.playing and not target.playing:
		target = _music_b
		old = _music_a
	if _music_fade != null and _music_fade.is_valid():
		_music_fade.kill()
	target.stream = stream
	target.volume_db = -40.0
	target.pitch_scale = 1.0
	if target.is_inside_tree():
		target.play()
		_music_fade = create_tween()
		_music_fade.tween_property(target, "volume_db", 0.0, fade_sec)
		if old != null and old.playing:
			_music_fade.parallel().tween_property(old, "volume_db", -40.0, fade_sec)
			_music_fade.chain().tween_callback(old.stop)
	else:
		# --script режим (тесты): дерева нет — старт мгновенный, без твина.
		target.volume_db = 0.0
		if old != null:
			old.stop()
	_current_music = track


func _fade_out_current(fade_sec: float) -> void:
	if _music_fade != null and _music_fade.is_valid():
		_music_fade.kill()
	var any_playing := false
	for player in [_music_a, _music_b]:
		if player != null and player.playing:
			any_playing = true
	if not any_playing:
		return
	if not is_inside_tree():
		# --script режим (тесты): стоп мгновенно.
		for player in [_music_a, _music_b]:
			if player != null:
				player.stop()
		return
	_music_fade = create_tween()
	for player in [_music_a, _music_b]:
		if player != null and player.playing:
			_music_fade.parallel().tween_property(player, "volume_db", -40.0, fade_sec)
	_music_fade.chain().tween_callback(func():
		if _music_a != null:
			_music_a.stop()
		if _music_b != null:
			_music_b.stop())


## Загрузка темы: WAV-луп (loop выставляется ЗДЕСЬ — у Godot 4 нет OGG-
## кодировщика; финальные ассеты — OGG с лупом в импорте, файл заменяется
## без правок кода).
func _load_music_stream(track: String) -> AudioStreamWAV:
	var path := MUSIC_DIR + track + ".wav"
	if _stream_cache.has(path):
		var cached: Variant = _stream_cache[path]
		if cached is AudioStreamWAV:
			return cached as AudioStreamWAV
		return null
	# M8 (экспорт): ResourceLoader.exists — см. _load_sfx_file.
	if not ResourceLoader.exists(path):
		return null
	var loaded: Variant = load(path)
	if loaded is AudioStreamWAV:
		var wav := loaded as AudioStreamWAV
		if wav.loop_mode == AudioStreamWAV.LOOP_DISABLED:
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = wav.data.size() / 2
		_stream_cache[path] = wav
		return wav
	return null


## Смена сцены (App.scene_changed): тема по сцене; неизвестная (settings/help)
## — текущая не меняется.
func _on_scene_changed(scene_label: String) -> void:
	var track: String = str(SCENE_MUSIC.get(scene_label, ""))
	if not track.is_empty():
		play_music(track)


func _apply_current_scene_music() -> void:
	var current := get_tree().current_scene
	if current == null:
		return
	for scene_label in SCENE_MUSIC.keys():
		var path: String = str(App.SCENE_PATHS.get(scene_label, ""))
		if current.scene_file_path == path:
			play_music(str(SCENE_MUSIC[scene_label]))
			return


# ============================================================================
# Тестовые хуки (M7)
# ============================================================================

## Количество голосов пула (<= 16, 12.5/12.6).
func voice_count() -> int:
	return _players.size()


## Сколько голосов сейчас звучат.
func active_voice_count() -> int:
	var count := 0
	for player in _players:
		if player.playing:
			count += 1
	return count


## Текущая тема музыки ("" — нет).
func current_music() -> String:
	return _current_music


## Есть ли файл SFX (файл ИЛИ варианты семьи — для тестов 12.2/12.5).
## M8: ResourceLoader.exists — видит remap-ы упакованной сборки.
func has_sfx(sfx_id: String) -> bool:
	if VARIANT_FAMILIES.has(sfx_id):
		for suffix in ["1", "2", "3"]:
			if ResourceLoader.exists(SFX_DIR + sfx_id + "_" + suffix + ".wav"):
				return true
		return false
	return ResourceLoader.exists(SFX_DIR + sfx_id + ".wav")