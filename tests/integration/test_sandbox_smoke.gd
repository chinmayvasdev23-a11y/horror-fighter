extends TestCase
# Loads the sandbox and lets it run for three seconds of physics: the dummy
# walks up and attacks, the combat world resolves hits, nothing errors.


func test_sandbox_runs_and_resolves_hits() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var scene: PackedScene = load("res://scenes/sandbox/sandbox.tscn") as PackedScene
	assert_not_null(scene)
	if scene == null:
		return
	var root: Node = scene.instantiate()
	tree.root.add_child(root)
	# Actors register with a deferred call; give the queue a few frames.
	for i: int in 3:
		await tree.physics_frame
	await tree.process_frame
	var world: CombatWorld = CombatWorld.find(root)
	assert_not_null(world)
	if world == null:
		root.queue_free()
		return
	var hits: Array = []
	world.hit_resolved.connect(func(r: HitResult) -> void: hits.append(r.outcome_name()))
	var dummy: CombatActor = world.actor_by_id(&"dummy")
	var player: CombatActor = world.actor_by_id(&"player")
	assert_eq(world.actors.size(), 2)
	var start_distance: float = dummy.fighter.distance_to(player.fighter)
	for i: int in 180:
		await tree.physics_frame
	assert_lt(dummy.fighter.distance_to(player.fighter), start_distance, "the dummy approached")
	assert_not_empty(hits, "the dummy's first attack resolved")
	assert_lt(player.combatant().health.hp, 100.0)
	root.queue_free()
	await tree.process_frame
