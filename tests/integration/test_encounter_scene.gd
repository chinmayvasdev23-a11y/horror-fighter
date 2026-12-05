extends TestCase
# The scene side of an encounter (S3.8): loading behind a cover with every body
# drawn once, scene actors for a trio, the shared HUD bar, EventBus news and a
# restore that moves the bodies.

var _events: Array = []


func _boss() -> BossDefinition:
	var d: BossDefinition = BossDefinition.new()
	d.boss_id = &"sister"
	d.display_name_key = "BOSS_TRAINING_DUMMY"
	d.height = 2.4
	d.scale_tier = BossDefinition.ScaleTier.S
	d.stats = PlaceholderMoves.dummy_stats()
	d.hurt_capsules = PlaceholderMoves.dummy_hurt_capsules()
	var lock_point: LockOnSocket = LockOnSocket.new()
	lock_point.socket = &"torso"
	d.lock_on_sockets = [lock_point]
	var entry: BossMoveEntry = BossMoveEntry.new()
	entry.action = PlaceholderMoves.dummy_sweep()
	entry.max_distance = 3.0
	var phase: BossPhaseDefinition = BossPhaseDefinition.new()
	phase.move_pool = [entry]
	d.phases = [phase]
	return d


func _trio() -> EncounterDefinition:
	var d: EncounterDefinition = EncounterDefinition.new()
	d.encounter_id = &"scene_trio"
	d.end_condition = EncounterDefinition.EndCondition.ALL_DOWN
	var actors: Array[EncounterActorDef] = []
	for i: int in 3:
		var a: EncounterActorDef = EncounterActorDef.new()
		a.actor_key = StringName("sister_%d" % i)
		a.boss_id = &"sister"
		a.spawn_offset = Vector3(-3.0 + 3.0 * i, 0.0, -3.0)
		a.shared_bar = &"sisters"
		actors.append(a)
	d.actors = actors
	return d


# Something to stand on, on the world layer.
func _floor(parent: Node3D) -> void:
	var ground: StaticBody3D = StaticBody3D.new()
	ground.position = Vector3(0.0, -0.5, 0.0)
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(40.0, 1.0, 40.0)
	shape.shape = box
	ground.add_child(shape)
	parent.add_child(ground)


func _player(root: Node3D) -> CombatActor:
	var body: Node3D = Node3D.new()
	body.name = "Player"
	body.position = Vector3(0.0, 0.0, 3.0)
	root.add_child(body)
	var actor: CombatActor = CombatActor.new()
	actor.actor_id = &"player"
	actor.is_player = true
	actor.stats = PlaceholderMoves.player_stats()
	actor.hurt_capsules = PlaceholderMoves.player_hurt_capsules()
	body.add_child(actor)
	return actor


func _on_started(boss_id: StringName) -> void:
	_events.append(["started", boss_id])


func _on_ended(boss_id: StringName, outcome: StringName) -> void:
	_events.append(["ended", boss_id, outcome])


func test_loads_stages_and_restores_a_trio() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var root: Node3D = Node3D.new()
	tree.root.add_child(root)
	var world: CombatWorld = CombatWorld.new()
	root.add_child(world)
	var camera: Camera3D = Camera3D.new()
	root.add_child(camera)
	camera.make_current()
	var arena: Node3D = Node3D.new()
	root.add_child(arena)
	var wall: MeshInstance3D = MeshInstance3D.new()
	wall.mesh = BoxMesh.new()
	wall.visible = false
	arena.add_child(wall)
	_floor(root)
	var player: CombatActor = _player(root)
	var presenter: EncounterPresenter = EncounterPresenter.new()
	root.add_child(presenter)
	EventBus.encounter_started.connect(_on_started)
	EventBus.encounter_ended.connect(_on_ended)
	var errors: PackedStringArray = await presenter.load_encounter(_trio(), {&"sister": _boss()}, world, player, arena)
	assert_empty(errors)
	assert_false(presenter.is_loading)
	assert_false(world.paused)
	assert_null(presenter.get_node_or_null("LoadingScreen"))
	assert_gt(float(presenter.prewarmed), 10.0, "a warm body and the arena mesh were drawn")
	assert_false(wall.visible, "hidden meshes are hidden again")
	assert_eq(tree.root.get_viewport().get_camera_3d(), camera, "the camera is back")
	assert_eq(presenter.encounter.state, Encounter.State.FIGHT)
	assert_eq(_events, [["started", &"sister"]])
	assert_eq(world.actors.size(), 4)
	assert_eq(presenter.hud.row_count(), 1, "one shared bar")
	var second: CombatActor = world.actor_by_id(&"sister_1")
	assert_not_null(second)
	if second == null:
		root.queue_free()
		return
	assert_not_null(second.sockets(), "bound to the mannequin skeleton")
	assert_vec_almost(second.fighter.position(), Vector3(0.0, 0.0, -3.0), 0.2)
	var snapshot: EncounterSnapshot = presenter.encounter.take_snapshot()
	var at: Vector3 = second.fighter.position()
	for i: int in 90:
		await tree.physics_frame
	var snap: Dictionary = presenter.hud.snapshot()
	var total: float = snap["boss_hp_max"]
	assert_almost(total, 1800.0, 0.001, "the shared bar sums the three")
	assert_gt(second.fighter.position().distance_to(at), 0.05, "the brains move the bodies")
	assert_gt(presenter.encounter.fight_seconds, 1.0)
	assert_almost(second.fighter.position().y, 0.0, 0.1, "standing on the floor")

	# Down all three: victory, reported on EventBus.
	for key: StringName in presenter.encounter.spawned_actors():
		var c: Combatant = presenter.encounter.fighter(key).combatant
		c.health.damage(c.health.max_hp)
	for i: int in 3:
		await tree.physics_frame
	assert_eq(presenter.encounter.state, Encounter.State.VICTORY)
	assert_eq(_events.back(), ["ended", &"sister", &"victory"])
	EventBus.encounter_started.disconnect(_on_started)
	EventBus.encounter_ended.disconnect(_on_ended)

	# Retry from the snapshot in a fresh scene side: bodies go where it says.
	root.remove_child(presenter)
	presenter.queue_free()
	await tree.process_frame
	await tree.process_frame
	assert_eq(world.actors.size(), 1, "the old bodies left the world")
	var again: EncounterPresenter = EncounterPresenter.new()
	again.attempt = 1
	root.add_child(again)
	var entry: Dictionary = snapshot.actor_entry(&"sister_1")
	entry["position"] = [5.0, 0.0, -6.0]
	errors = await again.load_encounter(_trio(), {&"sister": _boss()}, world, player, arena, snapshot)
	assert_empty(errors)
	var moved: CombatActor = world.actor_by_id(&"sister_1")
	var body: Node3D = moved.get_parent() as Node3D
	assert_vec_almost(body.global_position, Vector3(5.0, 0.0, -6.0), 0.3)
	assert_vec_almost((player.get_parent() as Node3D).global_position, Vector3(0.0, 0.0, 3.0), 0.01)
	tree.root.remove_child(root)
	root.queue_free()
	await tree.process_frame
