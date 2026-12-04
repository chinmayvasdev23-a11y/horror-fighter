class_name HitContact
extends RefCounted
# One detected contact between an attack volume and a hurt capsule.

var attacker_id: StringName = &""
var target_id: StringName = &""
var hit_group: int = 0
var sweep: SweptVolume
var region: HurtCapsuleDef
var point: Vector3 = Vector3.ZERO
var direction: Vector3 = Vector3.FORWARD
var substep: int = 0
var action_time: float = 0.0
