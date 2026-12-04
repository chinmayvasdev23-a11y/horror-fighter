extends TestCase
# CameraRig with S3.14's camera for scale, in a real scene tree: an XL lock
# frames the player and the locked part, an overhead lock looks up past the
# normal clamp, the climb frame tilts the rig, the device view blends to the
# weapon's eye and back.

var _root: Node3D = null
var _player: Node3D = null
var _rig: CameraRig = null
var _lock: Dictionary = {}


func before_each() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	_root = Node3D.new()
	_root.name = "CameraScaleTest"
	tree.root.add_child(_root)
	_player = Node3D.new()
	_player.name = "Player"
	_root.add_child(_player)
	_rig = CameraRig.new()
	_rig.name = "Rig"
	_rig.target_path = _player.get_path()
	_root.add_child(_rig)
	# Stepped by hand at 60 Hz, so the result does not depend on how fast the
	# headless loop runs.
	_rig.set_process(false)


func after_each() -> void:
	if _root != null:
		_root.queue_free()
	await (Engine.get_main_loop() as SceneTree).process_frame


func lock_info() -> Dictionary:
	return _lock


func frames(n: int) -> void:
	for i: int in n:
		_rig.advance(1.0 / 60.0)
	# The spring arm places its child in its own physics update, before the
	# rig's frame update, as in a running game.
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	for i: int in 3:
		await tree.physics_frame
	_rig.advance(1.0 / 60.0)


func test_xl_lock_frames_player_and_part() -> void:
	_lock = {"position": Vector3(0.0, 18.0, -14.0), "giant": true, "tier": BossDefinition.ScaleTier.XL}
	_rig.set_lock_target(lock_info)
	await frames(90)
	var cam: Camera3D = _rig.camera
	assert_not_null(_rig.framing, "a framing was solved")
	assert_true(cam.is_position_in_frustum(_lock["position"]), "the locked part is on screen")
	assert_true(cam.is_position_in_frustum(Vector3(0.0, 0.1, 0.0)), "the player's feet are on screen")
	assert_true(cam.is_position_in_frustum(Vector3(0.0, 1.8, 0.0)), "the player's head is on screen")
	assert_gt(cam.global_position.distance_to(_player.global_position + Vector3(0, _rig.height, 0)), _rig.distance + 1.0, "pulled back")
	_rig.clear_lock_target()
	await frames(90)
	assert_null(_rig.framing)
	assert_almost(cam.fov, SettingsService.get_float("display/fov"), 0.5, "FOV back to normal")


func test_overhead_lock_looks_up() -> void:
	_lock = {"position": Vector3(0.0, 4.8, -1.2), "giant": false, "tier": BossDefinition.ScaleTier.S}
	_rig.set_lock_target(lock_info)
	await frames(90)
	assert_lt(rad_to_deg(_rig.pitch), _rig.pitch_min_deg - 1.0, "below the normal clamp")
	assert_true(_rig.camera.is_position_in_frustum(_lock["position"]), "the crawler overhead is on screen")
	assert_true(_rig.is_locked(), "the lock holds")


func test_climb_frame_tilts_the_rig() -> void:
	var wall_up: Vector3 = Vector3(0.0, 0.0, 1.0)
	_rig.set_climb_frame(func() -> Vector3: return wall_up)
	await frames(120)
	assert_true(_rig.is_climbing())
	assert_vec_almost(_rig.global_basis.y, wall_up, 0.05, "the rig's up follows the wall")
	_rig.clear_climb_frame()
	await frames(120)
	assert_false(_rig.is_climbing())
	assert_vec_almost(_rig.global_basis.y, Vector3.UP, 0.05, "upright again")


func test_device_view_blends_in_and_out() -> void:
	var eye: Transform3D = Transform3D(Basis(Vector3.UP, 0.5), Vector3(3.0, 2.5, 1.0))
	_rig.set_device_view(func() -> Transform3D: return eye)
	await frames(30)
	assert_almost(_rig.device_blend(), 1.0, 0.0001)
	assert_vec_almost(_rig.camera.global_position, eye.origin, 0.01, "at the weapon's eye")
	assert_vec_almost(-_rig.camera.global_basis.z, -eye.basis.z, 0.05, "looking along the weapon")
	_rig.clear_device_view()
	await frames(30)
	assert_almost(_rig.device_blend(), 0.0, 0.0001)
	assert_gt(_rig.camera.global_position.distance_to(eye.origin), 1.0, "back on the arm")
