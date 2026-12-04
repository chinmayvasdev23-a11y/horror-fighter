class_name HitFlinch
extends RefCounted
# Pure maths for the additive light-hit flinch (technical design §8.6, S2.7).
# hit_direction_world is the direction the blow TRAVELS (attacker to victim).
# The upper body leans along it, i.e. away from the attacker: the rotation
# axis is up x hit direction, so a blow travelling toward -X (a hit from +X)
# tips the top of the spine and head toward -X.
# Total peak angle = strength * PEAK_DEGREES, split over the bones by weights.
# Envelope: smooth rise over RISE_TIME, smooth fall to zero at DURATION.
# A new start() keeps the current rotation and rises from it, so nothing pops.

const DURATION: float = 0.3
const RISE_TIME: float = 0.06
const PEAK_DEGREES: float = 18.0
const DEFAULT_WEIGHTS := {
	&"spine": 0.30,
	&"chest": 0.30,
	&"neck": 0.15,
	&"head": 0.25,
}

# Bone name -> share of the peak angle.
var weights: Dictionary = DEFAULT_WEIGHTS.duplicate()

var _time: float = DURATION
var _from: Vector3 = Vector3.ZERO
var _peak: Vector3 = Vector3.ZERO


func start(hit_direction_world: Vector3, strength: float) -> void:
	var from: Vector3 = _current_vector()
	var flat: Vector3 = Vector3(hit_direction_world.x, 0.0, hit_direction_world.z)
	var peak: Vector3 = Vector3.ZERO
	if flat.length_squared() > 0.000001:
		var axis: Vector3 = Vector3.UP.cross(flat.normalized())
		peak = axis * deg_to_rad(PEAK_DEGREES * maxf(strength, 0.0))
	_from = from
	_peak = peak
	_time = 0.0


func advance(dt: float) -> void:
	if _time >= DURATION:
		return
	_time = minf(_time + maxf(dt, 0.0), DURATION)


func is_active() -> bool:
	return _time < DURATION


# World-space rotation vector (axis * total peak-scaled angle) right now.
func world_vector() -> Vector3:
	return _current_vector()


func weight_for(bone: StringName) -> float:
	if not weights.has(bone):
		return 0.0
	var w: float = weights[bone]
	return w


# Rotation of one bone in the character's local frame (character_basis maps
# local to world). Identity when inactive or the bone is not weighted.
func rotation_for(bone: StringName, character_basis: Basis) -> Quaternion:
	var share: float = weight_for(bone)
	if share <= 0.0 or not is_active():
		return Quaternion.IDENTITY
	var local_vec: Vector3 = character_basis.orthonormalized().inverse() * _current_vector()
	var angle: float = local_vec.length() * share
	if angle < 0.000001:
		return Quaternion.IDENTITY
	return Quaternion(local_vec.normalized(), angle)


func _current_vector() -> Vector3:
	if _time >= DURATION:
		return Vector3.ZERO
	if _time < RISE_TIME:
		var s: float = smoothstep(0.0, 1.0, _time / RISE_TIME)
		return _from.lerp(_peak, s)
	var f: float = smoothstep(0.0, 1.0, (_time - RISE_TIME) / (DURATION - RISE_TIME))
	return _peak * (1.0 - f)
