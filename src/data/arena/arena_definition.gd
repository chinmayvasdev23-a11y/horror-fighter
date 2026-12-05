class_name ArenaDefinition
extends Resource
# An arena (D-31, S3.9, S3.15): its scene, its devices, and render distances.
# Shadow distance, fog depth and far plane default from the boss's scale tier
# (S3.9); a value of -1 keeps that default.

@export var arena_id: StringName = &""
@export_file("*.tscn") var scene: String = ""
@export var devices: Array[ArenaDeviceDef] = []
@export var shadow_distance: float = -1.0
@export var fog_depth: float = -1.0
@export var far_plane: float = -1.0


func device(id: StringName) -> ArenaDeviceDef:
	for d: ArenaDeviceDef in devices:
		if d != null and d.device_id == id:
			return d
	return null


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, arena_id != &"", "arena_id is empty")
	DataValidation.check(errors, shadow_distance == -1.0 or shadow_distance > 0.0, "shadow_distance must be above 0, or -1 for the tier default")
	DataValidation.check(errors, fog_depth == -1.0 or fog_depth > 0.0, "fog_depth must be above 0, or -1 for the tier default")
	DataValidation.check(errors, far_plane == -1.0 or far_plane > 0.0, "far_plane must be above 0, or -1 for the tier default")
	var ids: PackedStringArray = PackedStringArray()
	for d: ArenaDeviceDef in devices:
		if d != null:
			ids.append(String(d.device_id))
	for i: int in devices.size():
		var d: ArenaDeviceDef = devices[i]
		if d == null:
			errors.append("device %d is empty" % i)
			continue
		DataValidation.merge(errors, "device %s" % d.device_id, d.validate())
		DataValidation.check(errors, ids.count(String(d.device_id)) == 1, "device id %s is used twice" % d.device_id)
		for req: String in d.requires_devices:
			var parts: PackedStringArray = ArenaDeviceDef.split_requirement(req)
			var other: ArenaDeviceDef = device(StringName(parts[0]))
			DataValidation.check(errors, other != null, "device %s requires unknown device %s" % [d.device_id, parts[0]])
			if other != null and not parts[1].is_empty():
				DataValidation.check(errors, other.states.has(parts[1]), "device %s requires state %s that %s does not have" % [d.device_id, parts[1], parts[0]])
		for e: DeviceEffectDef in d.effects:
			if e != null and e.kind == DeviceEffectDef.Kind.REVEAL_DEVICE:
				DataValidation.check(errors, ids.has(String(e.target)), "device %s reveals unknown device %s" % [d.device_id, e.target])
	DataValidation.check(errors, not _has_requirement_cycle(), "device requirements form a cycle, so some device can never be used")
	return errors


func _has_requirement_cycle() -> bool:
	# Depth-first search over requires_devices; 1 = on the stack, 2 = done.
	var marks: Dictionary = {}
	for d: ArenaDeviceDef in devices:
		if d != null and _visit(d.device_id, marks):
			return true
	return false


func _visit(id: StringName, marks: Dictionary) -> bool:
	var mark: int = marks.get(id, 0)
	if mark == 1:
		return true
	if mark == 2:
		return false
	marks[id] = 1
	var d: ArenaDeviceDef = device(id)
	if d != null:
		for req: String in d.requires_devices:
			var parts: PackedStringArray = ArenaDeviceDef.split_requirement(req)
			if _visit(StringName(parts[0]), marks):
				return true
	marks[id] = 2
	return false
