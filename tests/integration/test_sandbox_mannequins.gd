extends TestCase
# The sandbox bodies carry animated mannequins: skeleton, clip library,
# bone-driven hurt capsules and sockets, and the driver plays clips.


func test_bodies_have_mannequins_and_clips() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var scene: PackedScene = load("res://scenes/sandbox/sandbox.tscn") as PackedScene
	assert_not_null(scene)
	if scene == null:
		return
	var root: Node = scene.instantiate()
	tree.root.add_child(root)
	for i: int in 3:
		await tree.physics_frame
	await tree.process_frame
	var world: CombatWorld = CombatWorld.find(root)
	assert_not_null(world)
	if world == null:
		root.queue_free()
		return
	var thrust_clip: StringName = StringName(String(PlaceholderMoves.dummy_thrust().action_id))
	for id: StringName in [&"player", &"dummy"]:
		var actor: CombatActor = world.actor_by_id(id)
		var body: Node = actor.get_parent()
		var mannequin: Node = body.get_node_or_null("Mannequin")
		assert_not_null(mannequin, "%s has a mannequin" % id)
		if mannequin == null:
			continue
		assert_true(mannequin.get_node_or_null("Skeleton") is Skeleton3D)
		var anim: AnimationPlayer = mannequin.get_node_or_null("AnimationPlayer") as AnimationPlayer
		assert_not_null(anim)
		if anim != null:
			assert_true(anim.has_animation(&"idle"))
			if id == &"dummy":
				assert_true(anim.has_animation(thrust_clip))
		assert_true(actor.fighter.hurt_provider.is_valid(), "%s hurt provider" % id)
		assert_true(actor.fighter.socket_lookup.is_valid(), "%s socket lookup" % id)
	for i: int in 10:
		await tree.physics_frame
	var player_anim: AnimationPlayer = world.actor_by_id(&"player").get_parent().get_node("Mannequin/AnimationPlayer") as AnimationPlayer
	assert_false(player_anim.current_animation.is_empty(), "player clip playing")
	root.queue_free()
	await tree.process_frame
