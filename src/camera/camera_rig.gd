class_name CameraRig
extends Node3D
# Third-person camera (D-15, technical design §9).
# Orbit with the right stick or the mouse; lock-on frames a target point
# supplied by lock_target (see set_lock_target). A sphere-cast spring arm
# (0.35 m) keeps the camera out of walls. Shake uses the trauma model; FOV
# widens and the arm pulls back near giants. Pitch is the camera's elevation
# above the target, clamped to [pitch_min_deg, pitch_max_deg].
# The rig follows in _process using the target's interpolated transform, so
# it stays smooth with physics interpolation on.
# Camera for scale (S3.14):
# - Lock framing by the target's scale tier (ScaleFraming.solve): L pulls back
#   and raises, XL frames the player and the locked part together with a wide
#   pull-back. Overhead targets widen the pitch range downward.
# - Climb camera (set_climb_frame): orbit in the tilt of the climbed zone,
#   smoothed by ClimbFrame so the body can move hard without throwing the view.
# - Device camera (set_device_view): blends to a mounted weapon's eye.

const GROUP: StringName = &"camera_rig"

@export var target_path: NodePath
@export var distance: float = 4.2
@export var height: float = 1.55
@export var shoulder_offset: float = 0.3
@export var pitch_min_deg: float = -15.0
@export var pitch_max_deg: float = 35.0
@export var default_pitch_deg: float = 12.0
@export var stick_speed_deg: float = 170.0
@export var mouse_degrees_per_pixel: float = 0.12
@export var follow_half_life: float = 0.04
@export var lock_half_life: float = 0.09
@export var base_fov: float = 70.0
# Lock framing is re-solved at most this often (seconds); the result is
# smoothed, so a slower solve does not show.
@export var framing_interval: float = 0.05
@export var device_blend_time: float = 0.25
@export_flags_3d_physics var collision_mask: int = 1 | (1 << 4)

var yaw: float = 0.0
var pitch: float = deg_to_rad(12.0)
var shake: CameraShake = CameraShake.new()
var camera: Camera3D
# The last lock framing solved (null when not locked or while climbing).
var framing: ScaleFraming.Result = null
var climb: ClimbFrame = ClimbFrame.new()

# lock_target() -> Dictionary with "position" (Vector3) and optional
# "giant" (bool); an empty Dictionary means no target.
var _lock_target: Callable = Callable()
var _pivot: Node3D
var _arm: SpringArm3D
var _mouse_delta: Vector2 = Vector2.ZERO
var _fov_punch: float = 0.0
var _initialized: bool = false
var _want_arm: float = 4.2
var _raise: float = 0.0
var _want_raise: float = 0.0
var _fov_bonus: float = 0.0
var _want_fov_bonus: float = 0.0
var _framing_timer: float = 0.0
# climb_frame() -> Vector3: the climbed zone's up direction in world space.
var _climb_up: Callable = Callable()
# device_eye() -> Transform3D: where the camera sits on a mounted weapon,
# looking along -Z.
var _device_eye: Callable = Callable()
var _device_blend: float = 0.0
var _last_eye: Transform3D = Transform3D.IDENTITY


func _ready() -> void:
	add_to_group(GROUP)
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	pitch = deg_to_rad(default_pitch_deg)
	_want_arm = distance
	_pivot = Node3D.new()
	_pivot.name = "Pivot"
	add_child(_pivot)
	_arm = SpringArm3D.new()
	_arm.name = "Arm"
	var probe: SphereShape3D = SphereShape3D.new()
	probe.radius = 0.35
	_arm.shape = probe
	_arm.spring_length = distance
	_arm.collision_mask = collision_mask
	_arm.position = Vector3(shoulder_offset, 0.0, 0.0)
	_pivot.add_child(_arm)
	# The spring arm rewrites its children's transforms, so the camera sits
	# under a mount and keeps its own rotation for shake.
	var mount: Node3D = Node3D.new()
	mount.name = "Mount"
	_arm.add_child(mount)
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.fov = base_fov
	camera.near = 0.05
	camera.far = 300.0
	mount.add_child(camera)
	camera.make_current()
	var target: Node3D = _target()
	if target is CollisionObject3D:
		_arm.add_excluded_object((target as CollisionObject3D).get_rid())


func set_lock_target(provider: Callable) -> void:
	_lock_target = provider


func clear_lock_target() -> void:
	_lock_target = Callable()


func is_locked() -> bool:
	return _lock_target.is_valid()


# While the player climbs: provider() returns the climbed zone's up vector
# in world space (from CombatActor.climb_zone_world(zone).basis.y).
func set_climb_frame(provider: Callable) -> void:
	_climb_up = provider
	climb.reset(global_basis * Basis(Vector3.UP, -yaw))


func clear_climb_frame() -> void:
	_climb_up = Callable()


func is_climbing() -> bool:
	return _climb_up.is_valid()


# While the player works a mounted weapon: provider() returns the camera's
# transform on the weapon (S3.15 aims it). The view blends over
# device_blend_time each way.
func set_device_view(provider: Callable) -> void:
	_device_eye = provider


func clear_device_view() -> void:
	_device_eye = Callable()


func device_blend() -> float:
	return _device_blend


func add_trauma(amount: float) -> void:
	shake.add(amount)


func punch_fov(degrees: float) -> void:
	_fov_punch = maxf(_fov_punch, degrees)


func forward() -> Vector3:
	return -global_basis.z


func _target() -> Node3D:
	return get_node_or_null(target_path) as Node3D


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_mouse_delta += (event as InputEventMouseMotion).relative


func _process(delta: float) -> void:
	advance(delta)


# One camera update; _process calls it every frame. Tests that stop the rig's
# processing call it with a fixed delta.
func advance(delta: float) -> void:
	var target: Node3D = _target()
	if target == null:
		return
	var frame: Basis = _frame(delta)
	_raise = lerpf(_raise, _want_raise, _blend(0.2, delta))
	var anchor: Vector3 = target.get_global_transform_interpolated().origin + frame * Vector3(0.0, height + _raise, 0.0)
	if not _initialized:
		global_position = anchor
		yaw = target.global_rotation.y
		_initialized = true
	else:
		global_position = global_position.lerp(anchor, _blend(follow_half_life, delta))
	var comfort: float = SettingsService.get_float("comfort/camera_shake")
	shake.comfort_scale = comfort
	var lock: Dictionary = {}
	if _lock_target.is_valid():
		var got: Variant = _lock_target.call()
		if got is Dictionary:
			lock = got
	if lock.is_empty():
		framing = null
		_want_arm = distance
		_want_raise = 0.0
		_want_fov_bonus = 0.0
		_free_look(delta)
	else:
		_lock_look(lock, frame, target, delta)
	_arm.spring_length = lerpf(_arm.spring_length, _want_arm, _blend(0.15, delta))
	global_basis = frame * Basis(Vector3.UP, yaw)
	_pivot.rotation = Vector3(-pitch, 0.0, 0.0)
	camera.transform = Transform3D.IDENTITY
	var offset: Vector3 = shake.tick(delta)
	camera.rotation = offset
	_fov_punch = move_toward(_fov_punch, 0.0, 40.0 * delta)
	_fov_bonus = lerpf(_fov_bonus, _want_fov_bonus, _blend(0.15, delta))
	var fov_scale: float = SettingsService.get_float("comfort/fov_effects")
	camera.fov = SettingsService.get_float("display/fov") + (_fov_bonus + _fov_punch) * fov_scale
	_apply_device_view(delta)


func _frame(delta: float) -> Basis:
	# World up, or the smoothed tilt of the zone being climbed.
	if not _climb_up.is_valid():
		if climb.is_active():
			# Ease back upright after climbing.
			var back: Basis = climb.step(Basis.IDENTITY, delta)
			if ClimbFrame.angle_between_deg(back, Basis.IDENTITY) < 0.5:
				climb.clear()
				return Basis.IDENTITY
			return back
		return Basis.IDENTITY
	var got: Variant = _climb_up.call()
	var up: Vector3 = got if got is Vector3 else Vector3.UP
	return climb.step(ClimbFrame.tilt_basis(up), delta)


func _apply_device_view(delta: float) -> void:
	var want: float = 1.0 if _device_eye.is_valid() else 0.0
	var rate: float = 1.0 / device_blend_time if device_blend_time > 0.0 else 1000.0
	_device_blend = move_toward(_device_blend, want, rate * delta)
	if _device_eye.is_valid():
		var got: Variant = _device_eye.call()
		if got is Transform3D:
			_last_eye = got
	if _device_blend <= 0.0:
		return
	var t: float = smoothstep(0.0, 1.0, _device_blend)
	var orbit: Transform3D = camera.global_transform
	var eye: Transform3D = Transform3D(_last_eye.basis * camera.transform.basis, _last_eye.origin)
	camera.global_transform = orbit.interpolate_with(eye, t)


func _free_look(delta: float) -> void:
	var look: Vector2 = Input.get_vector(InputActions.CAMERA_LEFT, InputActions.CAMERA_RIGHT, InputActions.CAMERA_DOWN, InputActions.CAMERA_UP)
	var stick: float = SettingsService.get_float("gameplay/camera_sensitivity")
	var mouse: float = SettingsService.get_float("gameplay/mouse_sensitivity")
	var invert_x: float = -1.0 if SettingsService.get_bool("gameplay/camera_invert_x") else 1.0
	var invert_y: float = -1.0 if SettingsService.get_bool("gameplay/camera_invert_y") else 1.0
	yaw -= deg_to_rad(look.x * stick_speed_deg * stick * delta + _mouse_delta.x * mouse_degrees_per_pixel * mouse) * invert_x
	pitch -= deg_to_rad(look.y * stick_speed_deg * stick * delta) * invert_y
	pitch += deg_to_rad(_mouse_delta.y * mouse_degrees_per_pixel * mouse) * invert_y
	# A pitch left beyond the clamp by an overhead lock eases back in.
	var low: float = deg_to_rad(pitch_min_deg)
	if pitch < low:
		pitch = lerpf(pitch, low, _blend(0.15, delta))
		if low - pitch < 0.001:
			pitch = low
	pitch = clampf(pitch, minf(pitch, low), deg_to_rad(pitch_max_deg))
	_mouse_delta = Vector2.ZERO


func _lock_look(lock: Dictionary, frame: Basis, target: Node3D, delta: float) -> void:
	_mouse_delta = Vector2.ZERO
	var p: Vector3 = lock.get("position", global_position)
	# Directions in the rig's frame (world, or the climbed zone's tilt).
	var to: Vector3 = frame.transposed() * (p - global_position)
	var flat: float = Vector2(to.x, to.z).length()
	var want_yaw: float = yaw
	if flat > 0.05:
		want_yaw = atan2(-to.x, -to.z)
		yaw = lerp_angle(yaw, want_yaw, _blend(lock_half_life, delta))
	var elevation: float = rad_to_deg(atan2(to.y, maxf(flat, 0.1)))
	if is_climbing() or climb.is_active():
		# On a climbed body: the ordinary bias, with the overhead widening.
		framing = null
		_want_arm = distance
		_want_raise = 0.0
		_want_fov_bonus = 0.0
		var low: float = ScaleFraming.pitch_min_for(elevation, pitch_min_deg)
		var want_pitch: float = deg_to_rad(clampf(ScaleFraming.preferred_pitch_deg(default_pitch_deg, elevation), low, pitch_max_deg))
		pitch = lerpf(pitch, want_pitch, _blend(lock_half_life * 2.0, delta))
		return
	_framing_timer -= delta
	if framing == null or _framing_timer <= 0.0:
		_framing_timer = framing_interval
		var giant_flag: bool = bool(lock.get("giant", false))
		var req: ScaleFraming.Request = ScaleFraming.Request.new()
		req.player_feet = target.get_global_transform_interpolated().origin
		req.anchor_height = height
		req.target = p
		req.tier = int(lock.get("tier", BossDefinition.ScaleTier.L if giant_flag else BossDefinition.ScaleTier.S))
		req.yaw = want_yaw
		req.arm = distance
		req.shoulder = shoulder_offset
		req.default_pitch_deg = default_pitch_deg
		req.pitch_min_deg = pitch_min_deg
		req.pitch_max_deg = pitch_max_deg
		req.base_fov_deg = SettingsService.get_float("display/fov")
		var size: Vector2 = get_viewport().get_visible_rect().size
		req.aspect = size.x / size.y if size.y > 0.0 else 16.0 / 9.0
		framing = ScaleFraming.solve(req)
		_want_arm = framing.arm
		_want_raise = framing.raise
		_want_fov_bonus = framing.fov_deg - req.base_fov_deg
	pitch = lerpf(pitch, framing.pitch, _blend(lock_half_life * 2.0, delta))


func _blend(half_life: float, delta: float) -> float:
	if half_life <= 0.0:
		return 1.0
	return 1.0 - exp(-log(2.0) / half_life * delta)
