class_name ClimbZoneDef
extends Resource
# A climbable surface on a boss's body (D-30, used by S3.13). The zone is a
# box in the space of `bone` (centre `offset`, size `half_extents` * 2), so it
# rides the animated body. Grip stamina drains at grip_cost per second while
# holding on; a rest spot refills it. shake_resistance is how hard the zone is
# to be thrown from (1 = normal). connects lists zones the player can climb or
# jump into from here. weak_point_region names a hurt-capsule region reachable
# from this zone (a stab target), or empty.

@export var zone_id: StringName = &""
@export var bone: StringName = &""
@export var offset: Vector3 = Vector3.ZERO
@export var half_extents: Vector3 = Vector3(1.0, 1.0, 0.25)
@export var grip_cost: float = 8.0
@export var shake_resistance: float = 1.0
@export var rest_spot: bool = false
@export var connects: PackedStringArray = PackedStringArray()
@export var weak_point_region: StringName = &""


func local_transform() -> Transform3D:
	return Transform3D(Basis.IDENTITY, offset)


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, zone_id != &"", "zone_id is empty")
	DataValidation.check(errors, bone != &"", "bone is empty")
	DataValidation.check(errors, half_extents.x > 0.0 and half_extents.y > 0.0 and half_extents.z > 0.0, "half_extents must be above 0 on every axis")
	DataValidation.check(errors, grip_cost >= 0.0, "grip_cost cannot be negative")
	DataValidation.check(errors, shake_resistance > 0.0, "shake_resistance must be above 0")
	DataValidation.check(errors, not connects.has(String(zone_id)), "zone connects to itself")
	return errors
