class_name WorldCapsule
extends RefCounted
# A hurt capsule resolved to world space for one tick.

var def: HurtCapsuleDef
var a: Vector3 = Vector3.ZERO
var b: Vector3 = Vector3.ZERO
var radius: float = 0.3


func _init(definition: HurtCapsuleDef = null, point_a: Vector3 = Vector3.ZERO, point_b: Vector3 = Vector3.ZERO, r: float = -1.0) -> void:
	def = definition
	a = point_a
	b = point_b
	if r > 0.0:
		radius = r
	elif definition != null:
		radius = definition.radius


static func from_def(definition: HurtCapsuleDef, xform: Transform3D) -> WorldCapsule:
	return WorldCapsule.new(definition, xform * definition.point_a, xform * definition.point_b, definition.radius)


func lowest_point() -> float:
	return minf(a.y, b.y) - radius
