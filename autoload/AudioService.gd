# autoload/AudioService.gd
# AudioService — звук: шины Master → Music/SFX/UI (SPECIFICATION.md, 12.5).
# Шины создаются ЗДЕСЬ: Settings._ready выполняется раньше (порядок
# автозагрузок 13.2), когда шин ещё нет; после создания применяем громкости
# из Settings и подписываемся на его изменения. Воспроизведение SFX — no-op
# заглушка до M7 (ассеты); UI уже вызывает play_sfx — контракт зафиксирован.
extends Node

const BUS_NAMES := ["Music", "SFX", "UI"]


func _ready() -> void:
	_ensure_buses()
	Settings.apply_to_audio()
	if not Settings.settings_changed.is_connected(_on_settings_changed):
		Settings.settings_changed.connect(_on_settings_changed)


func _ensure_buses() -> void:
	for bus_name in BUS_NAMES:
		if AudioServer.get_bus_index(bus_name) < 0:
			# add_bus() в Godot 4 возвращает void — новый bus в конце списка.
			AudioServer.add_bus()
			var index := AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, bus_name)
			AudioServer.set_bus_send(index, "Master")


func _on_settings_changed(_key: String, _value: Variant) -> void:
	Settings.apply_to_audio()


## Воспроизведение SFX (12.5). Заглушка до M7: ассеты отсутствуют — no-op.
## Сигнатура зафиксирована для UI (M6A): play_sfx(id, pitch_variation, volume_db).
func play_sfx(_sfx_id: String, _pitch_variation: float = 0.0, _volume_db: float = 0.0) -> void:
	pass