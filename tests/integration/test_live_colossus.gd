extends TestCase
# S3.F3: the placeholder colossus in a live fight. Loaded through the
# EncounterPresenter into its arena, it walks its patrol; the player grabs a
# zone, rides it while it keeps walking, and its SHAKE_OFF window throws a
# player whose grip is low.

var tree: SceneTree
var stage: Node3D
var world: CombatWorld
var player: CombatActor
var brain: PlayerBrain
var rig: CameraRig
var presenter: EncounterPresenter
var detaches: Array = []


func before_each() -> void:
	tree = Engine.get_main_loop() as SceneTree
	detaches = []


func after_each() -> void:
	if stage != null and is_instance_valid(stage):
		stage.get_parent().remove_child(stage)
		stage.queue_free()
	stage = null


func open() -> void:
	stage = Node3D.new()
	tree.root.add_child(stage)
	world = CombatWorld.new()
	stage.add_child(world)
	var body: CharacterBody3D = CharacterBody3D.new()
	body.name = "Player"
	body.position = Vector3(0.0, 0.0, 4.0)
	body.collision_layer = 1 << 1
	body.collision_mask = 1 | (1 << 2)
	var shape: CollisionShape3D = CollisionShape3D.new()
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	shape.shape = capsule
	shape.position = Vector3(0.0, 0.9, 0.0)
	body.add_child(shape)
	stage.add_child(body)
	player = CombatActor.new()
	player.actor_id = &"player"
	player.is_player = true
	player.stats = PlaceholderMoves.player_stats()
	player.hurt_capsules = PlaceholderMoves.player_hurt_capsules()
	body.add_child(player)
	brain = PlayerBrain.new(PlaceholderMoves.player_moveset(), player.combatant().defense.config)
	player.fighter.brain = brain
	rig = CameraRig.new()
	rig.target_path = NodePath("../Player")
	stage.add_child(rig)
	presenter = EncounterPresenter.new()
	stage.add_child(presenter)
	await tree.process_frame
	var problems: PackedStringArray = await presenter.load_encounter(PlaceholderBosses.colossus_encounter(), PlaceholderBosses.roster(), world, player)
	assert_empty(problems, "the colossus fight loads")
	world.climbing.detached.connect(_on_detached)


func _on_detached(_climber: StringName, _owner: StringName, reason: ClimbCoordinator.DetachReason) -> void:
	detaches.append(reason)


func physics(n: int) -> void:
	for i: int in n:
		await tree.physics_frame


func colossus() -> CombatActor:
	return presenter.actors[&"boss"]


func boss_brain() -> BossBrain:
	return presenter.encounter.brain_of(&"boss")


# Puts the player on the floor beside a shin's face and grabs it.
func grab_shin() -> void:
	var zone: ClimbZoneDef = null
	for z: ClimbZoneDef in colossus().climb_zones:
		if z.zone_id == &"left_shin":
			zone = z
	var zw: Transform3D = colossus().climb_zone_world(zone.zone_id)
	var face: Vector3 = zw * Vector3(0.0, -zone.half_extents.y, zone.half_extents.z)
	var out: Vector3 = zw.basis.z.normalized() * 0.3
	player.teleport(Transform3D(Basis.IDENTITY, Vector3(face.x + out.x, 0.0, face.z + out.z)))
	brain.intent.press(InputActions.INTERACT)
	await physics(2)


func test_the_colossus_walks_and_carries_a_climber_through_its_shake_window() -> void:
	await open()
	var start: Vector3 = colossus().body.global_position
	await physics(90)
	assert_eq(boss_brain().state, BossBrain.State.TRACK, "it walks its patrol")
	assert_true(colossus().external_motion, "its body follows the track")
	assert_gt(colossus().body.global_position.distance_to(start), 1.0, "it walked")
	await grab_shin()
	assert_true(brain.climb.climbing, "grabbed a zone")
	assert_true(boss_brain().player_climbing, "the boss knows")
	assert_true(rig.is_climbing(), "the camera follows the zone")
	var on: Vector3 = colossus().body.global_position
	await physics(60)
	assert_true(brain.climb.climbing, "still on")
	assert_gt(colossus().body.global_position.distance_to(on), 0.5, "it kept walking with the player on it")
	assert_eq(boss_brain().state, BossBrain.State.TRACK)
	# Low grip before the shake window (8-9 s of the track) throws the player.
	var state: ClimbState = world.climbing.climb_state(&"player")
	var t: int = 0
	while boss_brain().track_player.time < 7.8 and t < 900 and brain.climb.climbing:
		state.grip = maxf(state.grip, 50.0)
		await physics(1)
		t += 1
	assert_true(brain.climb.climbing, "rode it up to the shake window")
	state.grip = 20.0
	t = 0
	while brain.climb.climbing and t < 120:
		await physics(1)
		t += 1
	assert_false(brain.climb.climbing, "thrown off")
	assert_eq(detaches, [ClimbCoordinator.DetachReason.SHAKEN_OFF])
	assert_between(boss_brain().track_player.time, 8.0, 9.0, "in the shake window")
	assert_false(rig.is_climbing())
