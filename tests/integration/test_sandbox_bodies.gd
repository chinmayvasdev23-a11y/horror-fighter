extends TestCase
# Sandbox version 2 (S2.11): the dummy can take every body type, and the
# long-limbed dummy crawls up the alcove wall onto the ceiling, then drops.


func _open_sandbox() -> Node:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var scene: PackedScene = load("res://scenes/sandbox/sandbox.tscn") as PackedScene
	if scene == null:
		return null
	var root: Node = scene.instantiate()
	tree.root.add_child(root)
	for i: int in 3:
		await tree.physics_frame
	return root


func test_every_body_type_spawns() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var root: Node = await _open_sandbox()
	assert_not_null(root)
	if root == null:
		return
	var constants: Dictionary = (root.get_script() as GDScript).get_script_constant_map()
	var cycle: Array = constants["BODY_CYCLE"]
	for i: int in cycle.size():
		root.call("spawn_dummy", i)
		for f: int in 3:
			await tree.physics_frame
		var world: CombatWorld = CombatWorld.find(root)
		var actor: CombatActor = world.actor_by_id(&"dummy")
		assert_not_null(actor, "body %d has an actor" % i)
		if actor == null:
			continue
		var count: int = 0
		for a: CombatActor in world.actors:
			if a.actor_id == &"dummy":
				count += 1
		assert_eq(count, 1, "body %d: one dummy registered" % i)
		var mannequin: Node3D = actor.get_parent().get_node_or_null("Mannequin") as Node3D
		assert_not_null(mannequin)
		if mannequin == null:
			continue
		var entry: Array = cycle[i]
		var expected: int = entry[0]
		assert_eq(int(MannequinFactory.body_type_of(mannequin)), expected, "body %d type" % i)
		var anim: AnimationPlayer = mannequin.get_node("AnimationPlayer") as AnimationPlayer
		assert_false(anim.current_animation.is_empty(), "body %d animates" % i)
	root.queue_free()
	await tree.process_frame


func test_long_limbed_dummy_crawls_to_the_ceiling_and_drops() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var root: Node = await _open_sandbox()
	assert_not_null(root)
	if root == null:
		return
	root.call("spawn_dummy", 0)
	await tree.physics_frame
	var crawler: SurfaceCrawlerDriver = root.get("crawler") as SurfaceCrawlerDriver
	crawler.speed = 8.0
	assert_true(root.call("start_crawl"), "the long-limbed body crawls")
	var actor: CombatActor = CombatWorld.find(root).actor_by_id(&"dummy")
	assert_true(actor.external_motion, "the crawler owns the body")
	var highest: float = 0.0
	var upside_down: bool = false
	var dropped: bool = false
	for f: int in 480:
		await tree.physics_frame
		var body: Node3D = actor.get_parent() as Node3D
		highest = maxf(highest, body.global_position.y)
		if body.global_basis.y.dot(Vector3.UP) < -0.9:
			upside_down = true
		if crawler.is_dropping():
			dropped = true
		if not crawler.running and dropped:
			break
	assert_gt(highest, 4.5, "reached the ceiling")
	assert_true(upside_down, "hung upside down from the ceiling")
	assert_true(dropped, "let go at the end of the path")
	assert_false(crawler.running, "landed")
	assert_false(actor.external_motion, "normal movement is back")
	var body_after: Node3D = actor.get_parent() as Node3D
	assert_lt(body_after.global_position.y, 0.5, "back on the floor")
	root.queue_free()
	await tree.process_frame
