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
#   With a face provider (S3.F3b) the rig also turns behind the climber, to
#   look along the direction they face into the surface: eased on the grab,
#   and again whenever the climbed body turns under them, after the player
#   has left the look stick alone for climb_recenter_delay seconds.
# - Device camera (set_device_view): blends to a mounted weapon's eye.
# Dread (S4.F2): `dread_fov_deg` and `dread_roll` are added to the orbit view
# (the fight's feel sets them from the Dread Director's camera channels, which
# already carry their comfort scales). A cinematic shot covers them.
# Cinematic shots (set_cinematic_shot, S3.7d): a fixed eye that keeps looking
# at its target, laid over the orbit; end_cinematic() blends back. The orbit
# goes on underneath (it follows the player), but ignores look input.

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
# Climbing: half-life of the turn behind the climber, and how long the look
# input must rest before the rig turns back behind them.
@export var climb_face_half_life: float = 0.3
@export var climb_recenter_delay: float = 1.2
@export_flags_3d_physics var collision_mask: int = 1 | (1 << 4)

var yaw: float = 0.0
var pitch: float = deg_to_rad(12.0)
var shake: CameraShake = CameraShake.new()
var camera: Camera3D
# The last lock framing solved (null when not locked or while climbing).
var framing: ScaleFraming.Result = null
var climb: ClimbFrame = ClimbFrame.new()
var dread_fov_deg: float = 0.0
# Radians about the view axis, so the centre of the screen does not move.
var dread_roll: float = 0.0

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
# climb_face() -> Vector3: the direction the climber faces (into the climbed
# surface) in world space; empty = keep the player's yaw.
var _climb_face: Callable = Callable()
# Seconds since the last look input (stick or mouse).
var _look_idle: float = 1000.0
# device_eye() -> Transform3D: where the camera sits on a mounted weapon,
# looking along -Z.
var _device_eye: Callable = Callable()
var _device_blend: float = 0.0
var _last_eye: Transform3D = Transform3D.IDENTITY
# The cinematic shot: its eye, look() -> Vector3 and FOV, and the pose the
# blend started from. _shot_releasing blends back to the orbit.
var _shot_active: bool = false
var _shot_releasing: bool = false
var _shot_eye: Vector3 = Vector3.ZERO
var _shot_look: Callable = Callable()
var _shot_fov: float = 60.0
var _shot_from: Transform3D = Transform3D.IDENTITY
var _shot_from_fov: float = 70.0
var _shot_time: float = 0.0
var _shot_blend: float = 0.0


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
# in world space (from CombatActor.climb_zone_world(zone).basis.y), and
# face() the direction the climber faces into the surface (the zone's -Z,
# whose +Z face is climbed). Without face() the rig keeps the player's yaw.
func set_climb_frame(provider: Callable, face: Callable = Callable()) -> void:
	_climb_up = provider
	_climb_face = face
	# The grab turns the camera behind the climber even mid-orbit.
	_look_idle = climb_recenter_delay
	climb.reset(global_basis * Basis(Vector3.UP, -yaw))


func clear_climb_frame() -> void:
	_climb_up = Callable()
	_climb_face = Callable()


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


# A cinematic shot: the camera goes to `eye` and looks at look() (re-read
# every frame), blending over blend_time from what it shows now (0 = a cut).
func set_cinematic_shot(eye: Vector3, look: Callable, fov: float, blend_time: float) -> void:
	_start_blend(blend_time)
	_shot_eye = eye
	_shot_look = look
	_shot_fov = fov
	_shot_active = true
	_shot_releasing = false


# Blends back to the orbit over blend_time; nothing happens without a shot.
func end_cinematic(blend_time: float = 0.25) -> void:
	if not _shot_active or _shot_releasing:
		return
	_start_blend(blend_time)
	_shot_releasing = true
	if blend_time <= 0.0:
		_shot_active = false


# True while a shot (or its blend back) is on screen.
func is_cinematic() -> bool:
	return _shot_active


# Where a shot's eye may be: pulled toward `from` when the world (the rig's
# collision mask) is in the way. Call it from a physics step.
func clear_eye(from: Vector3, eye: Vector3) -> Vector3:
	if not is_inside_tree():
		return eye
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, eye, collision_mask)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return eye
	var at: Vector3 = hit["position"]
	var back: Vector3 = from - at
	return at + back.limit_length(0.35)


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
		_face_climb(frame, delta)
	else:
		_lock_look(lock, frame, target, delta)
	_arm.spring_length = lerpf(_arm.spring_length, _want_arm, _blend(0.15, delta))
	global_basis = frame * Basis(Vector3.UP, yaw)
	_pivot.rotation = Vector3(-pitch, 0.0, 0.0)
	camera.transform = Transform3D.IDENTITY
	var offset: Vector3 = shake.tick(delta)
	camera.rotation = offset + Vector3(0.0, 0.0, dread_roll)
	_fov_punch = move_toward(_fov_punch, 0.0, 40.0 * delta)
	_fov_bonus = lerpf(_fov_bonus, _want_fov_bonus, _blend(0.15, delta))
	var fov_scale: float = SettingsService.get_float("comfort/fov_effects")
	camera.fov = SettingsService.get_float("display/fov") + (_fov_bonus + _fov_punch) * fov_scale + dread_fov_deg
	_apply_device_view(delta)
	_apply_cinematic(delta, offset)


func _start_blend(blend_time: float) -> void:
	var live: bool = camera != null and camera.is_inside_tree()
	_shot_from = camera.global_transform if live else Transform3D.IDENTITY
	_shot_from_fov = camera.fov if live else base_fov
	_shot_time = 0.0
	_shot_blend = maxf(blend_time, 0.0)


# Lays the shot (or the blend back to the orbit computed above) over the
# camera. `shake_offset` keeps trauma shake on the shot.
func _apply_cinematic(delta: float, shake_offset: Vector3) -> void:
	if not _shot_active:
		return
	_shot_time += delta
	var w: float = 1.0 if _shot_blend <= 0.0 else smoothstep(0.0, 1.0, clampf(_shot_time / _shot_blend, 0.0, 1.0))
	var goal: Transform3D = camera.global_transform
	var goal_fov: float = camera.fov
	if not _shot_releasing:
		goal = Transform3D(Basis.IDENTITY, _shot_eye)
		var got: Variant = _shot_look.call() if _shot_look.is_valid() else null
		var look: Vector3 = got if got is Vector3 else _shot_eye + Vector3.FORWARD
		var toward: Vector3 = look - _shot_eye
		if toward.length_squared() > 0.0001:
			var up: Vector3 = Vector3.UP if absf(toward.normalized().y) < 0.99 else Vector3.FORWARD
			goal.basis = Basis.looking_at(toward, up)
		goal.basis = goal.basis * Basis.from_euler(shake_offset)
		goal_fov = _shot_fov
	camera.global_transform = _shot_from.interpolate_with(goal, w)
	camera.fov = lerpf(_shot_from_fov, goal_fov, w)
	if _shot_releasing and w >= 1.0:
		_shot_active = false
		_shot_releasing = false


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
	if _shot_active and not _shot_releasing:
		_mouse_delta = Vector2.ZERO
		return
	var look: Vector2 = Input.get_vector(InputActions.CAMERA_LEFT, InputActions.CAMERA_RIGHT, InputActions.CAMERA_DOWN, InputActions.CAMERA_UP)
	var stick: float = SettingsService.get_float("gameplay/camera_sensitivity")
	var mouse: float = SettingsService.get_float("gameplay/mouse_sensitivity")
	var invert_x: float = -1.0 if SettingsService.get_bool("gameplay/camera_invert_x") else 1.0
	var invert_y: float = -1.0 if SettingsService.get_bool("gameplay/camera_invert_y") else 1.0
	if look.length_squared() > 0.0001 or _mouse_delta.length_squared() > 0.0:
		_look_idle = 0.0
	else:
		_look_idle += delta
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


# The yaw (in the rig's frame) that puts the camera behind the climber, or
# NAN when there is none: not climbing, no face provider, or a face that
# points along the frame's up (a ceiling seen from below).
func climb_face_yaw(frame: Basis) -> float:
	if not _climb_up.is_valid() or not _climb_face.is_valid():
		return NAN
	var got: Variant = _climb_face.call()
	if not got is Vector3:
		return NAN
	var world_face: Vector3 = got
	var f: Vector3 = frame.transposed() * world_face
	if Vector2(f.x, f.z).length() < 0.2 * maxf(f.length(), 0.0001):
		return NAN
	return atan2(-f.x, -f.z)


# Free look while climbing: eases the yaw behind the climber unless the
# player is orbiting (look input in the last climb_recenter_delay seconds).
func _face_climb(frame: Basis, delta: float) -> void:
	if _look_idle < climb_recenter_delay:
		return
	var want: float = climb_face_yaw(frame)
	if is_nan(want):
		return
	yaw = lerp_angle(yaw, want, _blend(climb_face_half_life, delta))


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
