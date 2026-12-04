class_name HurtCapsuleDef
extends Resource
# A hurt capsule attached to a bone (or the actor root when bone is empty).
# Region multipliers work like hit zones: a weak head or a hard shell
# (technical design §4.4). LOWER capsules are skipped by lower-body
# invulnerability. part_id joins the capsule to a breakable part
# (BodyPartDef) with its own HP pool (S2.6, D-34); empty = main body only.

enum HeightClass { UPPER, LOWER }

@export var region_id: StringName = &"body"
@export var bone: StringName = &""
@export var point_a: Vector3 = Vector3(0.0, 0.3, 0.0)
@export var point_b: Vector3 = Vector3(0.0, 1.5, 0.0)
@export var radius: float = 0.35
@export var damage_mult: float = 1.0
@export var posture_mult: float = 1.0
@export var hitstop_mult: float = 1.0
@export var height_class: HeightClass = HeightClass.UPPER
@export var priority: int = 0
@export var part_id: StringName = &""


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, radius > 0.0, "radius must be above 0")
	DataValidation.check(errors, region_id != &"", "region_id is empty")
	return errors
