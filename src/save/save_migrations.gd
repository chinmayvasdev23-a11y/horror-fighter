class_name SaveMigrations
extends RefCounted
# Version steps for save files (technical design §3.5).
# Each step upgrades a file of one kind from version N to N + 1. When a save
# format changes: bump its entry in CURRENT_VERSIONS and register a step in
# register_builtin_steps() that converts the old data. Never edit old steps.

const CURRENT_VERSIONS := {"settings": 1, "profile": 1, "run": 1, "run_story": 1}

var _steps: Dictionary = {}


func _init() -> void:
	register_builtin_steps()


func register_builtin_steps() -> void:
	# Version 1 is the first format for every kind, so there are no steps yet.
	pass


func register(kind: String, from_version: int, step: Callable) -> void:
	if not _steps.has(kind):
		_steps[kind] = {}
	var kind_steps: Dictionary = _steps[kind]
	kind_steps[from_version] = step


func current_version(kind: String) -> int:
	return int(CURRENT_VERSIONS.get(kind, 1))


func migrate(kind: String, data: Dictionary, target_version: int) -> Dictionary:
	# Returns {"ok": bool, "data": Dictionary, "error": String, "from": int}.
	var version: int = int(data.get("schema_version", 1))
	var current: Dictionary = data.duplicate(true)
	if version > target_version:
		return {"ok": false, "data": {}, "error": "save is from a newer version (%d > %d)" % [version, target_version], "from": version}
	var kind_steps: Dictionary = _steps.get(kind, {})
	var start_version: int = version
	while version < target_version:
		if not kind_steps.has(version):
			return {"ok": false, "data": {}, "error": "no migration step from version %d for %s" % [version, kind], "from": start_version}
		var step: Callable = kind_steps[version]
		var upgraded: Variant = step.call(current)
		if not upgraded is Dictionary:
			return {"ok": false, "data": {}, "error": "migration step from version %d returned no data" % version, "from": start_version}
		current = upgraded
		version += 1
		current["schema_version"] = version
	return {"ok": true, "data": current, "error": "", "from": start_version}
