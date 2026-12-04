class_name DeadBlend
extends RefCounted
# Dead blending (Holden 2023; D-11, technical design §8.3), as plain maths so
# it can be tested without a skeleton. DeadBlendModifier feeds it bone poses.
#
# Each frame the owner calls, per bone, evaluate() with the animation's pose
# and store() with the pose actually output, then end_frame(dt) once.
# capture() at a hard cut freezes the last output pose and its velocity; for
# blend_time seconds after that, the output blends from the decaying
# extrapolation of the captured motion to the new animation:
#   e      = (1 - exp(-lambda t)) / lambda,   lambda = ln 2 / half_life
#   p_ext  = p0 + v0 * e
#   q_ext  = rot(w0 * e) * q0
#   out    = lerp/slerp(ext, anim, smoothstep(0, 1, t / blend_time))
# Because capture reads the last OUTPUT (which may itself be mid-blend), a
# cancel during a blend stays continuous.

var blend_time: float = 0.18
var max_linear_velocity: float = 8.0
var max_angular_velocity: float = 25.0
var active: bool = false
var elapsed: float = 0.0

var _count: int = 0
var _half_lives: PackedFloat32Array = PackedFloat32Array()
var _cur_pos: PackedVector3Array = PackedVector3Array()
var _cur_rot: Array[Quaternion] = []
var _cur_scale: PackedVector3Array = PackedVector3Array()
var _last_pos: PackedVector3Array = PackedVector3Array()
var _last_rot: Array[Quaternion] = []
var _last_scale: PackedVector3Array = PackedVector3Array()
var _prev_pos: PackedVector3Array = PackedVector3Array()
var _prev_rot: Array[Quaternion] = []
var _frames_recorded: int = 0
var _last_dt: float = 0.0
var _p0: PackedVector3Array = PackedVector3Array()
var _q0: Array[Quaternion] = []
var _s0: PackedVector3Array = PackedVector3Array()
var _v0: PackedVector3Array = PackedVector3Array()
var _w0: PackedVector3Array = PackedVector3Array()


func resize(count: int, half_life: float = 0.08) -> void:
	_count = maxi(count, 0)
	_half_lives.resize(_count)
	_half_lives.fill(half_life)
	_cur_pos.resize(_count)
	_cur_scale.resize(_count)
	_last_pos.resize(_count)
	_last_scale.resize(_count)
	_prev_pos.resize(_count)
	_p0.resize(_count)
	_s0.resize(_count)
	_v0.resize(_count)
	_w0.resize(_count)
	_cur_rot = _identity_list(_count)
	_last_rot = _identity_list(_count)
	_prev_rot = _identity_list(_count)
	_q0 = _identity_list(_count)
	_frames_recorded = 0
	active = false


func bone_count() -> int:
	return _count


func set_half_life(index: int, half_life: float) -> void:
	if index >= 0 and index < _count:
		_half_lives[index] = maxf(half_life, 0.001)


func capture() -> void:
	# Call at a hard cut, before the new animation's first evaluate().
	if _count == 0 or _frames_recorded == 0:
		return
	var have_velocity: bool = _frames_recorded >= 2 and _last_dt > 0.000001
	for i: int in _count:
		_p0[i] = _last_pos[i]
		_q0[i] = _last_rot[i]
		_s0[i] = _last_scale[i]
		if have_velocity:
			_v0[i] = (_last_pos[i] - _prev_pos[i]) / _last_dt
			_v0[i] = _v0[i].limit_length(max_linear_velocity)
			var w: Vector3 = rotation_vector(_last_rot[i] * _prev_rot[i].inverse()) / _last_dt
			_w0[i] = w.limit_length(max_angular_velocity)
		else:
			_v0[i] = Vector3.ZERO
			_w0[i] = Vector3.ZERO
	active = true
	elapsed = 0.0


func evaluate(index: int, anim_pos: Vector3, anim_rot: Quaternion, anim_scale: Vector3) -> Array:
	# Returns [position, rotation, scale] to output for this bone this frame.
	if not active or index < 0 or index >= _count:
		return [anim_pos, anim_rot, anim_scale]
	var lam: float = log(2.0) / _half_lives[index]
	var e: float = (1.0 - exp(-lam * elapsed)) / lam
	var p_ext: Vector3 = _p0[index] + _v0[index] * e
	var q_ext: Quaternion = from_rotation_vector(_w0[index] * e) * _q0[index]
	var alpha: float = smoothstep(0.0, 1.0, elapsed / maxf(blend_time, 0.0001))
	return [p_ext.lerp(anim_pos, alpha), q_ext.slerp(anim_rot.normalized(), alpha).normalized(), _s0[index].lerp(anim_scale, alpha)]


func store(index: int, pos: Vector3, rot: Quaternion, scale: Vector3) -> void:
	if index < 0 or index >= _count:
		return
	_cur_pos[index] = pos
	_cur_rot[index] = rot
	_cur_scale[index] = scale


func end_frame(dt: float) -> void:
	# The stored poses become "last"; the old last becomes "previous".
	_prev_pos = _last_pos.duplicate()
	_prev_rot = _last_rot.duplicate()
	_last_pos = _cur_pos.duplicate()
	_last_rot = _cur_rot.duplicate()
	_last_scale = _cur_scale.duplicate()
	_last_dt = dt
	_frames_recorded += 1
	if active:
		elapsed += dt
		if elapsed >= blend_time:
			active = false


static func rotation_vector(q: Quaternion) -> Vector3:
	# Axis times angle (radians) of the shortest rotation q represents.
	var r: Quaternion = q.normalized()
	if r.w < 0.0:
		r = -r
	var angle: float = r.get_angle()
	if angle < 0.000001:
		return Vector3.ZERO
	return r.get_axis() * angle


static func from_rotation_vector(v: Vector3) -> Quaternion:
	var angle: float = v.length()
	if angle < 0.000001:
		return Quaternion.IDENTITY
	return Quaternion(v / angle, angle)


static func _identity_list(count: int) -> Array[Quaternion]:
	var out: Array[Quaternion] = []
	out.resize(count)
	out.fill(Quaternion.IDENTITY)
	return out
