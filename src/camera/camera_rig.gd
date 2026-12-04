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
@export var giant_pullback: float = 2.0
@export var giant_fov_bonus: float = 12.0
@export_flags_3d_physics var collision_mask: int = 1 | (1 << 4)

var yaw: float = 0.0
var pitch: float = deg_to_rad(12.0)
var shake: CameraShake = CameraShake.new()
var camera: Camera3D

# lock_target() -> Dictionary with "position" (Vector3) and optional
# "giant" (bool); an empty Dictionary means no target.
var _lock_target: Callable = Callable()
var _pivot: Node3D
var _arm: SpringArm3D
var _mouse_delta: Vector2 = Vector2.ZERO
var _fov_punch: float = 0.0
var _initialized: bool = false


func _ready() -> void:
	add_to_group(GROUP)
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	pitch = deg_to_rad(default_pitch_deg)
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
	var target: Node3D = _target()
	if target == null:
		return
	var anchor: Vector3 = target.get_global_transform_interpolated().origin + Vector3(0.0, height, 0.0)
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
		_free_look(delta)
	else:
		_lock_look(lock, delta)
	var giant: bool = bool(lock.get("giant", false))
	var close: float = 0.0
	if giant:
		var p: Vector3 = lock.get("position", global_position)
		close = clampf(1.0 - CombatGeometry.horizontal_distance(p, global_position) / 8.0, 0.0, 1.0)
	_arm.spring_length = lerpf(_arm.spring_length, distance + giant_pullback * close, _blend(0.15, delta))
	rotation = Vector3(0.0, yaw, 0.0)
	_pivot.rotation = Vector3(-pitch, 0.0, 0.0)
	var offset: Vector3 = shake.tick(delta)
	camera.rotation = offset
	_fov_punch = move_toward(_fov_punch, 0.0, 40.0 * delta)
	var fov_scale: float = SettingsService.get_float("comfort/fov_effects")
	camera.fov = SettingsService.get_float("display/fov") + (giant_fov_bonus * close + _fov_punch) * fov_scale


func _free_look(delta: float) -> void:
	var look: Vector2 = Input.get_vector(InputActions.CAMERA_LEFT, InputActions.CAMERA_RIGHT, InputActions.CAMERA_DOWN, InputActions.CAMERA_UP)
	var stick: float = SettingsService.get_float("gameplay/camera_sensitivity")
	var mouse: float = SettingsService.get_float("gameplay/mouse_sensitivity")
	var invert_x: float = -1.0 if SettingsService.get_bool("gameplay/camera_invert_x") else 1.0
	var invert_y: float = -1.0 if SettingsService.get_bool("gameplay/camera_invert_y") else 1.0
	yaw -= deg_to_rad(look.x * stick_speed_deg * stick * delta + _mouse_delta.x * mouse_degrees_per_pixel * mouse) * invert_x
	pitch -= deg_to_rad(look.y * stick_speed_deg * stick * delta) * invert_y
	pitch += deg_to_rad(_mouse_delta.y * mouse_degrees_per_pixel * mouse) * invert_y
	pitch = clampf(pitch, deg_to_rad(pitch_min_deg), deg_to_rad(pitch_max_deg))
	_mouse_delta = Vector2.ZERO


func _lock_look(lock: Dictionary, delta: float) -> void:
	_mouse_delta = Vector2.ZERO
	var p: Vector3 = lock.get("position", global_position)
	var to: Vector3 = p - global_position
	var flat: float = Vector2(to.x, to.z).length()
	if flat > 0.05:
		var want_yaw: float = atan2(-to.x, -to.z)
		yaw = lerp_angle(yaw, want_yaw, _blend(lock_half_life, delta))
	# Tall targets tilt the camera up; elevation is biased, not followed fully.
	var elevation: float = atan2(to.y, maxf(flat, 0.1))
	var want_pitch: float = clampf(deg_to_rad(default_pitch_deg) - elevation * 0.5, deg_to_rad(pitch_min_deg), deg_to_rad(pitch_max_deg))
	pitch = lerpf(pitch, want_pitch, _blend(lock_half_life * 2.0, delta))


func _blend(half_life: float, delta: float) -> float:
	if half_life <= 0.0:
		return 1.0
	return 1.0 - exp(-log(2.0) / half_life * delta)
