extends Node
# Autoload "SettingsService": loads, applies and saves GameSettings.
# Systems read values with get_value("section/name") and listen to changed
# for live updates. Writes are saved half a second after the last change.

signal changed(key: String, value: Variant)

const SAVE_DELAY: float = 0.5
const BUS_KEYS := {
	"audio/master": "Master",
	"audio/music": "Music",
	"audio/sfx": "SFX",
	"audio/voice": "Voice",
	"audio/dread": "Dread",
	"audio/ambience": "Ambience",
	"audio/ui": "UI",
}

var settings: GameSettings = GameSettings.new()

var _save_countdown: float = -1.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var stored: Dictionary = SaveService.load_slot(SaveService.SLOT_SETTINGS)
	if not stored.is_empty():
		var skipped: PackedStringArray = settings.load_dict(stored)
		if not skipped.is_empty():
			GameLog.warn(&"settings", "ignored invalid settings: " + ", ".join(skipped))
	apply_all()


func get_value(key: String) -> Variant:
	return settings.get_value(key)


func get_float(key: String) -> float:
	return settings.get_float(key)


func get_bool(key: String) -> bool:
	return settings.get_bool(key)


func set_value(key: String, value: Variant) -> bool:
	if not settings.set_value(key, value):
		GameLog.warn(&"settings", "rejected %s = %s" % [key, str(value)])
		return false
	var stored: Variant = settings.get_value(key)
	_apply(key, stored)
	changed.emit(key, stored)
	_save_countdown = SAVE_DELAY
	return true


func reset_section(section: String) -> void:
	settings.reset_section(section)
	apply_all()
	for key: String in GameSettings.SPEC.keys():
		if key.begins_with(section + "/"):
			changed.emit(key, settings.get_value(key))
	_save_countdown = SAVE_DELAY


func save_now() -> void:
	_save_countdown = -1.0
	SaveService.save_slot(SaveService.SLOT_SETTINGS, settings.to_dict())


func _process(delta: float) -> void:
	if _save_countdown < 0.0:
		return
	_save_countdown -= delta
	if _save_countdown <= 0.0:
		save_now()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _save_countdown >= 0.0:
		save_now()


func apply_all() -> void:
	for key: String in GameSettings.SPEC.keys():
		_apply(key, settings.get_value(key))


func _apply(key: String, value: Variant) -> void:
	if BUS_KEYS.has(key):
		var bus: int = AudioServer.get_bus_index(StringName(str(BUS_KEYS[key])))
		if bus >= 0:
			AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(float(value), 0.0001)))
		return
	if DisplayServer.get_name() == "headless":
		return
	match key:
		"display/window_mode":
			var mode: DisplayServer.WindowMode = DisplayServer.WINDOW_MODE_WINDOWED
			if value == "fullscreen":
				mode = DisplayServer.WINDOW_MODE_FULLSCREEN
			elif value == "exclusive_fullscreen":
				mode = DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
			DisplayServer.window_set_mode(mode)
		"display/vsync":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if bool(value) else DisplayServer.VSYNC_DISABLED)
		"display/max_fps":
			Engine.max_fps = int(value)
