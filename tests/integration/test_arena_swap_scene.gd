extends TestCase
# Arena swaps in the scene (S3.9): swap groups with real collision, a streamed
# swap by cutscene and by traversal with the dummy scenes in tests/fixtures,
# a scene that will not load, and a retry that resumes in the later arena.

const BELOW: String = "res://tests/fixtures/arena/arena_below.tscn"
const PASSAGE: String = "res://tests/fixtures/arena/passage.tscn"

var _root: Node3D = null
var _world: CombatWorld = null
var _camera: Camera3D = null
var _player: CombatActor = null
var _arena: Node3D = null
var _presenter: EncounterPresenter = null
var _arrived: Array[String] = []
var _failed: Array[String] = []


func before_each() -> void:
	_arrived = []
	_failed = []


func after_each() -> void:
	if _root != null:
		_root.get_parent().remove_child(_root)
		_root.queue_free()
		_root = null


# --- Builders ------------------------------------------------------------------

func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _box(group: String, at: Vector3, size: Vector3) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.position = at
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var mesh_instance: MeshInstance3D = MeshInstance3D.new()
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	body.add_child(mesh_instance)
	if not group.is_empty():
		body.add_to_group(group)
	return body


# A hall with a floor, a gate that a later phase opens and rubble it drops.
func _build() -> void:
	_root = Node3D.new()
	_tree().root.add_child(_root)
	_world = CombatWorld.new()
	_root.add_child(_world)
	_camera = Camera3D.new()
	_camera.far = 300.0
	_root.add_child(_camera)
	_camera.make_current()
	_arena = Node3D.new()
	_root.add_child(_arena)
	_arena.add_child(_box("", Vector3(0.0, -0.5, 0.0), Vector3(40.0, 1.0, 40.0)))
	_arena.add_child(_box("gate", Vector3(10.0, 1.5, 0.0), Vector3(1.0, 3.0, 4.0)))
	_arena.add_child(_box("rubble", Vector3(-10.0, 1.5, 0.0), Vector3(1.0, 3.0, 4.0)))
	var body: CharacterBody3D = CharacterBody3D.new()
	body.name = "Player"
	body.position = Vector3(0.0, 0.0, 3.0)
	body.collision_layer = 2
	body.collision_mask = 1 | 4
	var shape: CollisionShape3D = CollisionShape3D.new()
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	shape.shape = capsule
	shape.position = Vector3(0.0, 0.9, 0.0)
	body.add_child(shape)
	_root.add_child(body)
	_player = CombatActor.new()
	_player.actor_id = &"player"
	_player.is_player = true
	_player.stats = PlaceholderMoves.player_stats()
	_player.hurt_capsules = PlaceholderMoves.player_hurt_capsules()
	body.add_child(_player)


func _boss(swap: ArenaSwapSpec) -> BossDefinition:
	var d: BossDefinition = BossDefinition.new()
	d.boss_id = &"witch"
	d.display_name_key = "BOSS_TRAINING_DUMMY"
	d.height = 2.4
	d.scale_tier = BossDefinition.ScaleTier.S
	d.stats = PlaceholderMoves.dummy_stats()
	d.hurt_capsules = PlaceholderMoves.dummy_hurt_capsules()
	var lock_point: LockOnSocket = LockOnSocket.new()
	lock_point.socket = &"torso"
	d.lock_on_sockets = [lock_point]
	var phases: Array[BossPhaseDefinition] = []
	for i: int in 2:
		var p: BossPhaseDefinition = BossPhaseDefinition.new()
		p.phase_index = i
		p.entry_hp_pct = 1.0 if i == 0 else 0.5
		var entry: BossMoveEntry = BossMoveEntry.new()
		entry.action = PlaceholderMoves.dummy_sweep()
		entry.max_distance = 3.0
		p.move_pool = [entry]
		phases.append(p)
	phases[1].arena_transition = swap
	d.phases = phases
	return d


func _in_place() -> ArenaSwapSpec:
	var s: ArenaSwapSpec = ArenaSwapSpec.new()
	s.kind = ArenaSwapSpec.Kind.IN_PLACE
	s.groups_off = PackedStringArray(["gate"])
	s.groups_on = PackedStringArray(["rubble"])
	return s


func _streamed(transit: ArenaSwapSpec.Transit, target: String = BELOW) -> ArenaSwapSpec:
	var s: ArenaSwapSpec = ArenaSwapSpec.new()
	s.kind = ArenaSwapSpec.Kind.STREAMED
	s.target_scene = target
	s.transit = transit
	s.traversal_scene = PASSAGE
	var sequence: CinematicSequence = CinematicSequence.new()
	sequence.sequence_id = &"fall"
	sequence.nominal_duration = 0.2
	s.transit_sequence = sequence
	return s


func _definition() -> EncounterDefinition:
	var d: EncounterDefinition = EncounterDefinition.new()
	d.encounter_id = &"scene_swap"
	var actor: EncounterActorDef = EncounterActorDef.new()
	actor.actor_key = &"witch"
	actor.boss_id = &"witch"
	actor.spawn_offset = Vector3(0.0, 0.0, -3.0)
	d.actors = [actor]
	return d


func _load(witch: BossDefinition, snapshot: EncounterSnapshot = null) -> void:
	_presenter = EncounterPresenter.new()
	_root.add_child(_presenter)
	_presenter.arena_arrived.connect(func(path: String) -> void: _arrived.append(path))
	_presenter.arena_load_failed.connect(func(path: String) -> void: _failed.append(path))
	var errors: PackedStringArray = await _presenter.load_encounter(_definition(), {&"witch": witch}, _world, _player, _arena, snapshot)
	assert_empty(errors)
	_player.combatant().health.set_max(100000.0, true)


func _physics(n: int) -> void:
	for i: int in n:
		await _tree().physics_frame


# Software headless frames can be uneven: wait for the condition, not a count.
func _until(condition: Callable, limit: int = 600) -> bool:
	for i: int in limit:
		if condition.call():
			return true
		await _tree().physics_frame
	return false


func _wound() -> void:
	var c: Combatant = _presenter.encounter.fighter(&"witch").combatant
	c.health.damage(c.health.max_hp * 0.6)


# Whether something on the world layer stands between z -6 and 6 at x.
func _blocked(x: float) -> bool:
	var space: PhysicsDirectSpaceState3D = _root.get_world_3d().direct_space_state
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(Vector3(x, 1.0, -6.0), Vector3(x, 1.0, 6.0), 1)
	return not space.intersect_ray(query).is_empty()


func _body_of(actor: CombatActor) -> CharacterBody3D:
	return actor.get_parent() as CharacterBody3D


# --- Tests ----------------------------------------------------------------------

func test_an_in_place_swap_moves_walls() -> void:
	_build()
	await _load(_boss(_in_place()))
	await _physics(3)
	var gate: Node3D = _arena.get_child(1) as Node3D
	var rubble: Node3D = _arena.get_child(2) as Node3D
	assert_true(gate.visible)
	assert_false(rubble.visible, "a later phase's parts start off")
	assert_true(_blocked(10.0))
	assert_false(_blocked(-10.0), "hidden rubble is not solid")
	_wound()
	assert_true(await _until(func() -> bool: return rubble.visible), "swapped on the phase")
	await _physics(2)
	assert_false(gate.visible)
	assert_false(_blocked(10.0))
	assert_true(_blocked(-10.0))
	assert_null(_presenter.transit)
	_root.remove_child(_presenter)
	_presenter.queue_free()
	assert_true(gate.visible, "the arena is as it was for a retry")
	assert_true(rubble.visible)


func test_a_streamed_swap_by_cutscene_and_a_retry_there() -> void:
	_build()
	var witch: BossDefinition = _boss(_streamed(ArenaSwapSpec.Transit.CUTSCENE))
	await _load(witch)
	await _physics(3)
	assert_eq(_presenter.arena_stage.current(), _arena)
	assert_almost(_camera.far, 200.0, 0.001, "tier S far plane")
	_wound()
	assert_true(await _until(func() -> bool: return not _arrived.is_empty()), "arrived")
	assert_eq(_arrived, [BELOW])
	assert_eq(_failed, [])
	var below: Node3D = _presenter.arena_stage.current() as Node3D
	assert_eq(below.name, &"ArenaBelow")
	assert_false(_arena.visible)
	assert_eq(_arena.process_mode, Node.PROCESS_MODE_DISABLED)
	assert_false(_world.paused)
	assert_null(_presenter.get_node_or_null("LoadingScreen"))
	assert_false(_presenter.encounter.in_transit)
	var player_body: CharacterBody3D = _body_of(_player)
	assert_vec_almost(player_body.global_position, Vector3(0.0, 0.0, 6.0), 0.2, "PlayerSpawn")
	var boss_body: CharacterBody3D = _body_of(_world.actor_by_id(&"witch"))
	assert_vec_almost(boss_body.global_position, Vector3(2.0, 0.0, -7.0), 0.6, "BossAnchor plus the offset")
	var sun: DirectionalLight3D = below.get_node("Sun") as DirectionalLight3D
	assert_almost(sun.directional_shadow_max_distance, 40.0)
	var sky: WorldEnvironment = below.get_node("WorldEnvironment") as WorldEnvironment
	assert_almost(sky.environment.fog_depth_end, 80.0)
	await _physics(60)
	assert_almost(player_body.global_position.y, 0.0, 0.1, "standing on the new floor")
	assert_almost(boss_body.global_position.y, 0.0, 0.1)
	assert_not_null(_presenter.encounter.checkpoint)

	var snapshot: EncounterSnapshot = _presenter.encounter.checkpoint
	_root.remove_child(_presenter)
	_presenter.queue_free()
	assert_true(_arena.visible)
	assert_almost(_camera.far, 300.0, 0.001, "put back")
	await _tree().process_frame
	await _tree().process_frame
	await _load(witch, snapshot)
	assert_eq(_presenter.arena_stage.current().name, &"ArenaBelow", "the retry starts below")
	assert_false(_arena.visible)
	assert_vec_almost(_presenter.encounter.anchor.origin, Vector3(2.0, 0.0, -4.0), 0.01)


func test_a_traversal_is_walked_to_its_exit() -> void:
	_build()
	await _load(_boss(_streamed(ArenaSwapSpec.Transit.TRAVERSAL)))
	await _physics(3)
	var boss: CombatActor = _world.actor_by_id(&"witch")
	var boss_body: CharacterBody3D = _body_of(boss)
	var layer: int = boss_body.collision_layer
	_wound()
	assert_true(await _until(func() -> bool: return _presenter.arena_stage.traversal != null), "on the walk")
	var player_body: CharacterBody3D = _body_of(_player)
	assert_vec_almost(player_body.global_position, Vector3(-8.0, 0.0, 8.0), 0.3)
	assert_false(boss_body.visible)
	assert_eq(boss_body.collision_layer, 0)
	var parked_at: Vector3 = boss_body.global_position
	await _physics(90)
	assert_vec_almost(boss_body.global_position, parked_at, 0.01, "parked, not falling")
	assert_eq(_arrived, [], "nothing happens away from the exit")
	assert_false(_player.combatant().in_cinematic)
	_player.teleport(Transform3D(Basis.IDENTITY, Vector3(-8.0, 0.0, -7.0)))
	assert_true(await _until(func() -> bool: return not _arrived.is_empty()), "arrived")
	assert_null(_presenter.arena_stage.traversal)
	assert_eq(_presenter.arena_stage.current().name, &"ArenaBelow")
	assert_true(boss_body.visible)
	assert_eq(boss_body.collision_layer, layer)
	assert_false(boss.external_motion)
	assert_vec_almost(player_body.global_position, Vector3(0.0, 0.0, 6.0), 0.3)


func test_a_scene_that_will_not_load_leaves_the_fight_where_it_was() -> void:
	_build()
	await _load(_boss(_streamed(ArenaSwapSpec.Transit.TRAVERSAL, "res://tests/fixtures/arena/nowhere.tscn")))
	await _physics(3)
	_wound()
	assert_true(await _until(func() -> bool: return _presenter.arena_stage.traversal != null))
	_player.teleport(Transform3D(Basis.IDENTITY, Vector3(-8.0, 0.0, -7.0)))
	assert_true(await _until(func() -> bool: return not _arrived.is_empty()), "the fight goes on")
	assert_eq(_failed, ["res://tests/fixtures/arena/nowhere.tscn"])
	assert_eq(_presenter.arena_stage.current(), _arena)
	assert_true(_arena.visible)
	assert_false(_presenter.encounter.in_transit)
	assert_false(_world.paused)
	assert_vec_almost(_body_of(_player).global_position, Vector3(0.0, 0.0, 3.0), 0.3, "back where they were")
	assert_true(_body_of(_world.actor_by_id(&"witch")).visible)
