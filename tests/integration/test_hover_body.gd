extends TestCase
# A hovering CombatActor on a CharacterBody3D (S3.2): no gravity, rises with
# vertical_velocity from a floor despite floor snapping, and falls once dead.

var root: Node3D
var actor: CombatActor
var body: CharacterBody3D


func after_each() -> void:
	# Leave the tree at once: a world still in the tree until the frame ends
	# would catch the next test's actors when they register.
	if root != null:
		if root.get_parent() != null:
			root.get_parent().remove_child(root)
		root.queue_free()
		root = null


func _build() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	root = Node3D.new()
	var world: CombatWorld = CombatWorld.new()
	root.add_child(world)
	var floor_body: StaticBody3D = StaticBody3D.new()
	var floor_shape: CollisionShape3D = CollisionShape3D.new()
	var slab: BoxShape3D = BoxShape3D.new()
	slab.size = Vector3(20.0, 1.0, 20.0)
	floor_shape.shape = slab
	floor_body.add_child(floor_shape)
	floor_body.position = Vector3(0.0, -0.5, 0.0)
	root.add_child(floor_body)
	body = CharacterBody3D.new()
	var shape: CollisionShape3D = CollisionShape3D.new()
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	shape.shape = capsule
	shape.position = Vector3(0.0, 0.9, 0.0)
	body.add_child(shape)
	actor = CombatActor.new()
	actor.actor_id = &"floater"
	body.add_child(actor)
	root.add_child(body)
	tree.root.add_child(root)


func _frames(count: int) -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	for i: int in count:
		await tree.physics_frame


func test_hovering_body_rises_holds_and_falls_when_dead() -> void:
	_build()
	await _frames(20)
	assert_almost(body.global_position.y, 0.0, 0.05, "stands on the floor first")
	actor.fighter.hovering = true
	actor.fighter.vertical_velocity = 3.0
	await _frames(60)
	assert_between(body.global_position.y, 2.7, 3.3)
	actor.fighter.vertical_velocity = 0.0
	await _frames(2)
	var height: float = body.global_position.y
	await _frames(30)
	assert_almost(body.global_position.y, height, 0.001, "holds its height")
	actor.combatant().health.damage(100000.0)
	await _frames(60)
	assert_almost(body.global_position.y, 0.0, 0.05, "falls once dead")
