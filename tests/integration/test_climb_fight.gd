extends TestCase
# S3.13b: climbing in a scene. The ClimbDemo colossus walks a looping motion
# track through external_motion; the player grabs its back, rides it, and is
# thrown by the track's SHAKE_OFF window, or falls when grip runs out.

var demo: ClimbDemo
var tree: SceneTree
var detaches: Array = []


func before_each() -> void:
	detaches = []
	tree = Engine.get_main_loop() as SceneTree


func after_each() -> void:
	if demo != null and is_instance_valid(demo):
		demo.get_parent().remove_child(demo)
		demo.queue_free()
	demo = null


func open() -> void:
	demo = ClimbDemo.new()
	tree.root.add_child(demo)
	for i: int in 3:
		await tree.physics_frame
	demo.world.climbing.detached.connect(_on_detached)


func _on_detached(_climber: StringName, _owner: StringName, reason: ClimbCoordinator.DetachReason) -> void:
	detaches.append(reason)


func frames(n: int, move: Vector2 = Vector2.ZERO, press: StringName = &"") -> void:
	demo.player_brain.intent.move = move
	if press != &"":
		demo.player_brain.intent.press(press)
	for i: int in n:
		await tree.physics_frame


func test_climbs_a_walking_colossus_and_is_thrown_by_a_shake_window() -> void:
	await open()
	var start: Vector3 = demo.colossus_body.global_position
	await frames(1, Vector2.ZERO, InputActions.INTERACT)
	await frames(1)
	assert_true(demo.player_brain.climb.climbing, "grabbed the back")
	assert_true(demo.boss_brain.player_climbing, "the boss knows")
	assert_true(demo.rig.is_climbing(), "the camera follows the zone")
	await frames(90, Vector2(0.0, 1.0))
	var moved: float = demo.colossus_body.global_position.distance_to(start)
	assert_gt(moved, 0.5, "the colossus walked")
	var state: ClimbState = demo.world.climbing.climb_state(&"player")
	var expected: Vector3 = demo.colossus_actor.climb_zone_world(&"back") * Vector3(state.local.x, state.local.y, demo.back.half_extents.z)
	assert_vec_almost(demo.player_body.global_position, expected, 0.001, "the body rides the zone")
	assert_gt(demo.player_body.global_position.y, 1.5, "climbed up")
	# The shake window opens 5 s into the track and beats the grip left.
	var t: int = 0
	while demo.player_brain.climb.climbing and t < 240:
		await frames(1)
		t += 1
	assert_false(demo.player_brain.climb.climbing, "thrown off")
	assert_eq(detaches, [ClimbCoordinator.DetachReason.SHAKEN_OFF])
	# Still beside the back, but falling: a grab must not catch it again.
	await frames(1, Vector2.ZERO, InputActions.INTERACT)
	await frames(1)
	assert_false(demo.player_brain.climb.climbing, "no grab while falling")
	assert_true(demo.world.climbing.is_falling(&"player"))
	assert_between(demo.boss_brain.track_player.time, ClimbDemo.SHAKE_START, ClimbDemo.SHAKE_START + 0.1, "by the shake window")
	assert_false(demo.rig.is_climbing())
	t = 0
	while demo.world.climbing.is_falling(&"player") and t < 180:
		await frames(1)
		t += 1
	assert_false(demo.world.climbing.is_falling(&"player"), "the world reports the landing")
	assert_true(demo.player_body.is_on_floor(), "landed")
	assert_lt(demo.player_body.global_position.y, 0.2)
	assert_vec_almost(demo.player_body.global_basis.y, Vector3.UP, 0.001, "upright")
	await frames(2)
	assert_false(demo.player_body.get_collision_exceptions().has(demo.colossus_body), "collides with the colossus again")
	assert_false(demo.boss_brain.player_climbing)


func test_falls_when_grip_runs_out() -> void:
	await open()
	demo.back.grip_cost = 60.0
	await frames(1, Vector2.ZERO, InputActions.INTERACT)
	await frames(1)
	assert_true(demo.player_brain.climb.climbing)
	assert_true(demo.player_body.get_collision_exceptions().has(demo.colossus_body), "no pushing while on the body")
	var t: int = 0
	while demo.player_brain.climb.climbing and t < 120:
		await frames(1, Vector2(0.0, 1.0))
		t += 1
	assert_false(demo.player_brain.climb.climbing)
	assert_eq(detaches, [ClimbCoordinator.DetachReason.FELL_STAMINA])
	assert_lt(float(t), 75.0, "about 1.1 s of grip at 90 per second")
	# is_on_floor() still holds its value from before the grab until the body
	# has moved, so wait for the world to report the landing.
	t = 0
	while demo.world.climbing.is_falling(&"player") and t < 180:
		await frames(1)
		t += 1
	assert_gt(t, 10, "fell for a while")
	assert_false(demo.world.climbing.is_falling(&"player"), "the world reports the landing")
	assert_true(demo.player_body.is_on_floor(), "landed")
	assert_lt(demo.player_body.global_position.y, 0.2)
	var grip: float = demo.world.climbing.climb_state(&"player").grip
	await frames(30)
	assert_gt(demo.world.climbing.climb_state(&"player").grip, grip + 15.0, "grip comes back on the floor")
