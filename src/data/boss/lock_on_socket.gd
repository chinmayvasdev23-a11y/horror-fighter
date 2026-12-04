class_name LockOnSocket
extends Resource
# A lock-on target point on a boss (D-15, D-29). Giants expose several
# (ankles, torso, head); lower-limb sockets are preferred when the player is
# close. Colossi list their climbable or breakable parts as lock points; the
# lock-on switch input cycles between them (S3.14).
# socket names a skeleton bone, or an authored offset on rigs without one.
# enabled_phases lists the boss phases in which the point can be targeted
# (empty = every phase). A point tied to a part_id stops being a target once
# that part is broken when disable_when_broken is set.

@export var socket: StringName = &"torso"
@export var weight: float = 1.0
@export var lower_limb: bool = false
# Higher priority wins ties and is picked first when the lock starts.
@export var priority: int = 0
@export var enabled_phases: PackedInt32Array = PackedInt32Array()
@export var part_id: StringName = &""
@export var disable_when_broken: bool = false


func enabled_in_phase(phase_index: int) -> bool:
	return enabled_phases.is_empty() or enabled_phases.has(phase_index)


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, socket != &"", "socket is empty")
	DataValidation.check(errors, weight > 0.0, "weight must be above 0")
	DataValidation.check(errors, not disable_when_broken or part_id != &"", "disable_when_broken needs a part_id")
	return errors
