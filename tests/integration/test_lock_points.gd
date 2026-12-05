extends TestCase
# Lock points in the sandbox (S3.14): a lock whose point is disabled by a
# phase change moves to another point of the same boss, the camera frames
# the lock, and the lock ends past the break distance.


func test_lock_follows_phases_and_breaks_on_distance() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var root: Node = (load("res://scenes/sandbox/sandbox.tscn") as PackedScene).instantiate()
	tree.root.add_child(root)
	for i: int in 3:
		await tree.physics_frame
	await tree.process_frame
	var driver: PlayerInputDriver = root.get_node("PlayerInputDriver") as PlayerInputDriver
	var rig: CameraRig = root.get("rig") as CameraRig
	var world: CombatWorld = CombatWorld.find(root)
	var dummy: CombatActor = world.actor_by_id(&"dummy")
	# Pause the dummy so it does not walk around during the test.
	(dummy.fighter.brain as ScriptedBrain).paused = true
	Input.action_press(InputActions.LOCK_ON)
	await tree.physics_frame
	await tree.physics_frame
	Input.action_release(InputActions.LOCK_ON)
	await tree.physics_frame
	assert_eq(driver.lock_actor, dummy, "locked on the dummy")
	assert_eq(driver.lock_socket, &"torso")
	assert_true(rig.is_locked())
	await tree.process_frame
	assert_not_null(rig.framing, "the camera framed the lock")
	# Phase 1 disables the torso point: the lock moves to the head.
	var torso: LockOnSocket = dummy.lock_on_sockets[0]
	torso.enabled_phases = PackedInt32Array([0])
	dummy.phase_index = 1
	await tree.physics_frame
	await tree.physics_frame
	assert_eq(driver.lock_actor, dummy, "still on the same boss")
	assert_eq(driver.lock_socket, &"head", "moved to the remaining point")
	# Far away: the lock ends.
	dummy.teleport(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -80.0)))
	await tree.physics_frame
	await tree.physics_frame
	assert_null(driver.lock_actor, "released past the break distance")
	assert_false(rig.is_locked())
	root.queue_free()
	await tree.process_frame
