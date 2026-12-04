class_name HurtTarget
extends RefCounted
# Everything hit detection needs to know about one potential victim this tick.

var actor_id: StringName = &""
var team: int = 0
var position: Vector3 = Vector3.ZERO
var capsules: Array[WorldCapsule] = []


func _init(id: StringName = &"", team_index: int = 0) -> void:
	actor_id = id
	team = team_index


func set_from_defs(defs: Array[HurtCapsuleDef], xform: Transform3D) -> void:
	# Root-attached capsules only; bone-attached capsules are resolved by the
	# skeleton socket provider (build plan P2.6).
	capsules.clear()
	position = xform.origin
	for d: HurtCapsuleDef in defs:
		if d != null:
			capsules.append(WorldCapsule.from_def(d, xform))
