class_name GameSettings
extends RefCounted
# Settings values with a schema (technical design §14). Every setting has a
# type, a default and, for numbers, a range; set_value() rejects unknown keys
# and clamps numbers. Defaults favour comfort: the horror comes from content,
# not from punishing options. Keys are "section/name".

const SPEC := {
	"audio/master": {"type": TYPE_FLOAT, "default": 1.0, "min": 0.0, "max": 1.0},
	"audio/music": {"type": TYPE_FLOAT, "default": 0.8, "min": 0.0, "max": 1.0},
	"audio/sfx": {"type": TYPE_FLOAT, "default": 1.0, "min": 0.0, "max": 1.0},
	"audio/voice": {"type": TYPE_FLOAT, "default": 1.0, "min": 0.0, "max": 1.0},
	"audio/dread": {"type": TYPE_FLOAT, "default": 1.0, "min": 0.0, "max": 1.0},
	"audio/ambience": {"type": TYPE_FLOAT, "default": 1.0, "min": 0.0, "max": 1.0},
	"audio/ui": {"type": TYPE_FLOAT, "default": 0.8, "min": 0.0, "max": 1.0},
	"display/window_mode": {"type": TYPE_STRING, "default": "windowed", "options": ["windowed", "fullscreen", "exclusive_fullscreen"]},
	"display/vsync": {"type": TYPE_BOOL, "default": true},
	"display/max_fps": {"type": TYPE_INT, "default": 0, "min": 0, "max": 360},
	"display/retro_scale": {"type": TYPE_FLOAT, "default": 0.5, "min": 0.2, "max": 1.0},
	"display/retro_look": {"type": TYPE_BOOL, "default": true},
	"display/vertex_snap": {"type": TYPE_FLOAT, "default": 1.0, "min": 0.0, "max": 1.0},
	"display/fov": {"type": TYPE_FLOAT, "default": 70.0, "min": 55.0, "max": 100.0},
	"comfort/camera_shake": {"type": TYPE_FLOAT, "default": 1.0, "min": 0.0, "max": 1.0},
	"comfort/distortion": {"type": TYPE_FLOAT, "default": 1.0, "min": 0.0, "max": 1.0},
	"comfort/warp": {"type": TYPE_FLOAT, "default": 1.0, "min": 0.0, "max": 1.0},
	"comfort/chromatic": {"type": TYPE_FLOAT, "default": 1.0, "min": 0.0, "max": 1.0},
	"comfort/ghosting": {"type": TYPE_FLOAT, "default": 1.0, "min": 0.0, "max": 1.0},
	"comfort/vignette": {"type": TYPE_FLOAT, "default": 1.0, "min": 0.0, "max": 1.0},
	"comfort/grain": {"type": TYPE_FLOAT, "default": 1.0, "min": 0.0, "max": 1.0},
	"comfort/fov_effects": {"type": TYPE_FLOAT, "default": 1.0, "min": 0.0, "max": 1.0},
	"comfort/uncanny_motion": {"type": TYPE_FLOAT, "default": 1.0, "min": 0.0, "max": 1.0},
	"comfort/flash_reduction": {"type": TYPE_BOOL, "default": false},
	"comfort/photosensitivity_mode": {"type": TYPE_BOOL, "default": false},
	"comfort/haptics": {"type": TYPE_FLOAT, "default": 1.0, "min": 0.0, "max": 1.0},
	"comfort/heartbeat_haptics": {"type": TYPE_BOOL, "default": true},
	"gameplay/boss_vitals": {"type": TYPE_STRING, "default": "bar", "options": ["bar", "diegetic", "hidden"]},
	"gameplay/guard_mode": {"type": TYPE_STRING, "default": "hold", "options": ["hold", "toggle"]},
	"gameplay/lock_on_mode": {"type": TYPE_STRING, "default": "toggle", "options": ["toggle", "hold"]},
	"gameplay/camera_invert_x": {"type": TYPE_BOOL, "default": false},
	"gameplay/camera_invert_y": {"type": TYPE_BOOL, "default": false},
	"gameplay/camera_sensitivity": {"type": TYPE_FLOAT, "default": 1.0, "min": 0.1, "max": 3.0},
	"gameplay/mouse_sensitivity": {"type": TYPE_FLOAT, "default": 1.0, "min": 0.1, "max": 3.0},
	"gameplay/skip_seen_cinematics": {"type": TYPE_BOOL, "default": true},
	"captions/enabled": {"type": TYPE_BOOL, "default": true},
	"captions/sound_captions": {"type": TYPE_BOOL, "default": true},
	"captions/speaker_names": {"type": TYPE_BOOL, "default": true},
	"captions/size": {"type": TYPE_FLOAT, "default": 1.0, "min": 0.75, "max": 2.0},
	"captions/background_opacity": {"type": TYPE_FLOAT, "default": 0.6, "min": 0.0, "max": 1.0},
	"controls/remaps": {"type": TYPE_DICTIONARY, "default": {}},
}

var _values: Dictionary = {}


func _init() -> void:
	reset_all()


static func has_key(key: String) -> bool:
	return SPEC.has(key)


static func default_of(key: String) -> Variant:
	if not SPEC.has(key):
		return null
	var spec: Dictionary = SPEC[key]
	var value: Variant = spec["default"]
	if value is Dictionary or value is Array:
		return value.duplicate(true)
	return value


func reset_all() -> void:
	_values.clear()
	for key: String in SPEC.keys():
		_values[key] = default_of(key)


func reset_section(section: String) -> void:
	for key: String in SPEC.keys():
		if key.begins_with(section + "/"):
			_values[key] = default_of(key)


func get_value(key: String) -> Variant:
	if _values.has(key):
		return _values[key]
	return default_of(key)


func get_float(key: String) -> float:
	return float(get_value(key))


func get_bool(key: String) -> bool:
	return bool(get_value(key))


func set_value(key: String, value: Variant) -> bool:
	# Returns false when the key is unknown or the value has the wrong type.
	if not SPEC.has(key):
		return false
	var coerced: Variant = coerce(key, value)
	if coerced == null:
		return false
	_values[key] = coerced
	return true


static func coerce(key: String, value: Variant) -> Variant:
	# Converts a value (for example from JSON, where every number is a float)
	# to the setting's type, clamps it, or returns null when it cannot fit.
	var spec: Dictionary = SPEC[key]
	var wanted: int = spec["type"]
	match wanted:
		TYPE_FLOAT:
			if not (value is float or value is int):
				return null
			return clampf(float(value), float(spec["min"]), float(spec["max"]))
		TYPE_INT:
			if not (value is float or value is int):
				return null
			return clampi(int(value), int(spec["min"]), int(spec["max"]))
		TYPE_BOOL:
			if value is bool:
				return value
			return null
		TYPE_STRING:
			var text: String = str(value)
			var options: Array = spec.get("options", [])
			if not options.is_empty() and not options.has(text):
				return null
			return text
		TYPE_DICTIONARY:
			if value is Dictionary:
				return value.duplicate(true)
			return null
	return null


func to_dict() -> Dictionary:
	return _values.duplicate(true)


func load_dict(data: Dictionary) -> PackedStringArray:
	# Applies stored values; unknown or invalid entries are skipped and
	# reported, so an old or edited settings file never breaks startup.
	var skipped: PackedStringArray = PackedStringArray()
	for raw_key: Variant in data.keys():
		var key: String = str(raw_key)
		if key == "schema_version" or key == "kind":
			continue
		if not set_value(key, data[raw_key]):
			skipped.append(key)
	return skipped
