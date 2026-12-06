extends TestCase
# A mounted weapon in the scene (S3.15d): the player mounts a ballista placed by
# the presenter, the camera goes to the weapon, a bolt flies and hits the boss
# (reported like any hit), and a second interact leaves it again.

var _root: Node3D = null
var _world: CombatWorld = null
var _rig: CameraRig = null
var _player: CombatActor = null
var _brain: PlayerBrain = null
var _presenter: EncounterPresenter = null
var _ballista: ArenaDevice = null
var _hits: Array[HitResult] = []


func before_each() -> void:
	_hits = []


func after_each() -> void:
	if EventBus.hit_resolved.is_connected(_on_hit):
		EventBus.hit_resolved.disconnect(_on_hit)
	if _root != null:
		_root.get_parent().remove_child(_root)
		_root.queue_free()
		_root = null


func _on_hit(r: HitResult) -> void:
	_hits.append(r)


# --- Builders ------------------------------------------------------------------

func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _physics(n: int) -> void:
	for i: int in n:
		await _tree().physics_frame


func _frames(n: int) -> void:
	for i: int in n:
		await _tree().process_frame


func _until(condition: Callable, limit: int = 600) -> bool:
	for i: int in limit:
		if condition.call():
			return true
		await _tree().physics_frame
	return false


func _solid(at: Vector3, size: Vector3) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.position = at
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	return body


# A floor, the player behind a ballista at z = 2 facing -Z, and a still boss
# 12 m down range.
func _load() -> void:
	_root = Node3D.new()
	_tree().root.add_child(_root)
	_world = CombatWorld.new()
	_root.add_child(_world)
	var arena_root: Node3D = Node3D.new()
	_root.add_child(arena_root)
	arena_root.add_child(_solid(Vector3(0.0, -0.5, 0.0), Vector3(60.0, 1.0, 60.0)))
	_ballista = ArenaDevice.new()
	_ballista.device_id = &"ballista"
	_ballista.position = Vector3(0.0, 0.0, 2.0)
	arena_root.add_child(_ballista)
	var body: CharacterBody3D = CharacterBody3D.new()
	body.name = "Player"
	body.position = Vector3(0.0, 0.0, 3.2)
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
	_brain = PlayerBrain.new(PlaceholderMoves.player_moveset(), _player.combatant().defense.config)
	_player.fighter.brain = _brain
	_rig = CameraRig.new()
	_rig.target_path = NodePath("../Player")
	_root.add_child(_rig)

	var def: ArenaDeviceDef = ArenaDeviceDef.new()
	def.device_id = &"ballista"
	def.kind = ArenaDeviceDef.Kind.MOUNTED_WEAPON
	def.states = PackedStringArray(["ready", "spent"])
	def.initial_state = &"ready"
	def.display_name_key = "DEVICE_BALLISTA"
	def.weapon = MountedWeaponDef.new()
	def.weapon.projectile_speed = 30.0
	var arena: ArenaDefinition = ArenaDefinition.new()
	arena.arena_id = &"ballista_yard"
	var defs: Array[ArenaDeviceDef] = [def]
	arena.devices = defs
	var actor: EncounterActorDef = EncounterActorDef.new()
	actor.actor_key = &"keeper"
	actor.boss_id = &"keeper"
	actor.spawn_offset = Vector3(0.0, 0.0, -10.0)
	var boss: BossDefinition = BossDefinition.new()
	boss.boss_id = &"keeper"
	boss.display_name_key = "BOSS_TRAINING_DUMMY"
	boss.height = 2.4
	boss.stats = PlaceholderMoves.dummy_stats()
	boss.hurt_capsules = PlaceholderMoves.dummy_hurt_capsules()
	var phase: BossPhaseDefinition = BossPhaseDefinition.new()
	var move: BossMoveEntry = BossMoveEntry.new()
	move.action = PlaceholderMoves.dummy_sweep()
	move.max_distance = 3.0
	phase.move_pool = [move]
	boss.phases = [phase]
	var fight: EncounterDefinition = EncounterDefinition.new()
	fight.encounter_id = &"scene_ballista"
	fight.arena = arena
	fight.actors = [actor]
	_presenter = EncounterPresenter.new()
	_root.add_child(_presenter)
	var errors: PackedStringArray = await _presenter.load_encounter(fight, {&"keeper": boss}, _world, _player, arena_root)
	assert_empty(errors)
	_presenter.encounter.brain_of(&"keeper").held = true
	EventBus.hit_resolved.connect(_on_hit)
	await _physics(5)
	await _frames(2)


func _press(action: StringName) -> void:
	_brain.intent.press(action)
	await _physics(2)
	_brain.intent.hold(action, false)


# --- Tests ----------------------------------------------------------------------

func test_mount_aim_fire_and_leave() -> void:
	await _load()
	var devices: ArenaDevices = _presenter.encounter.devices
	var stage: DeviceStage = _presenter.device_stage
	assert_true(devices.weapons.has_mount(&"ballista"), "the stage gave the muzzle")
	assert_vec_almost(devices.weapons.aim_transform(&"ballista").origin, Vector3(0.0, 1.0, 2.0), 0.001)
	assert_eq(_brain.device.in_reach, &"ballista")
	assert_eq(_presenter.hud.snapshot()["prompt_progress"], -1.0, "a press mounts it: no hold bar")

	await _press(InputActions.INTERACT)
	await _physics(20)
	await _frames(3)
	assert_eq(_brain.device.using, &"ballista", "mounted without holding interact")
	assert_eq(stage.mounted_weapon(), &"ballista")
	assert_almost(_rig.device_blend(), 1.0, 0.001)
	var muzzle: Vector3 = devices.weapons.aim_transform(&"ballista").origin
	assert_lt(_rig.camera.global_position.distance_to(muzzle + _ballista.eye_offset), 0.05, "the camera is on the weapon")
	assert_false(_player.body.visible, "the player is not in the way of the view")
	assert_false(_presenter.hud.snapshot()["prompt_visible"], "no prompt over the aim")
	var sight: WeaponSight = stage.sight()
	assert_not_null(sight)
	if sight == null:
		return
	assert_true(sight.visible)
	var shown: Dictionary = sight.snapshot()
	assert_eq(shown["title"], "Man the ballista")
	assert_eq(shown["status"], "3 / 3")
	assert_eq(shown["hint"], "%s: fire    E: let go" % CombatHud.key_text_for(InputActions.ATTACK_LIGHT))
	assert_true(shown["assisted"], "the keeper is dead ahead")
	var keeper_at: Vector2 = _rig.camera.unproject_position(_presenter.actors[&"keeper"].socket_world(&""))
	var aim_at: Vector2 = shown["aim_at"]
	assert_lt(aim_at.distance_to(keeper_at), 3.0, "the crosshair sits on the lock point")

	# The stick turns the weapon, its bow and the orbit behind it.
	_brain.intent.move = Vector2(1.0, 0.0)
	await _physics(30)
	_brain.intent.move = Vector2.ZERO
	await _physics(2)
	await _frames(2)
	var turned: float = devices.weapons.aim(&"ballista").x
	assert_gt(turned, 20.0)
	assert_almost(_ballista.moving_part().basis.get_euler().y, -deg_to_rad(turned), 0.001)
	assert_almost(_rig.yaw, -deg_to_rad(turned), 0.001)
	assert_false(sight.snapshot()["assisted"])
	_brain.intent.move = Vector2(-1.0, 0.0)
	await _until(func() -> bool: return devices.weapons.aim(&"ballista").x <= 0.5, 60)
	_brain.intent.move = Vector2.ZERO
	await _physics(2)

	var keeper: Combatant = _presenter.encounter.fighter(&"keeper").combatant
	var before: float = keeper.health.hp
	await _press(InputActions.ATTACK_LIGHT)
	await _frames(2)
	assert_eq(devices.ammo(&"ballista"), 2)
	assert_eq(stage.bolt_count(), 1, "the bolt is drawn in flight")
	assert_eq(sight.snapshot()["status"], "2 / 3")
	var landed: bool = await _until(func() -> bool: return not _hits.is_empty(), 90)
	assert_true(landed, "the bolt reaches the keeper")
	await _frames(2)
	if landed:
		assert_true(_hits[0].from_device)
		assert_eq(_hits[0].defender_id, &"keeper")
		assert_almost(before - keeper.health.hp, _hits[0].hp_damage, 0.001)
		assert_gt(_hits[0].hp_damage, 0.0)
	assert_eq(stage.bolt_count(), 0)

	await _press(InputActions.INTERACT)
	await _physics(30)
	await _frames(3)
	assert_eq(_brain.device.using, &"")
	assert_almost(_rig.device_blend(), 0.0, 0.001, "back to the orbit")
	assert_true(_player.body.visible)
	assert_false(sight.visible)
	assert_true(_presenter.hud.snapshot()["prompt_visible"], "offered again")


func test_a_wall_in_the_arena_stops_the_bolt_and_removing_the_fight_restores_the_view() -> void:
	await _load()
	_root.add_child(_solid(Vector3(0.0, 1.5, -4.0), Vector3(8.0, 3.0, 0.5)))
	await _press(InputActions.INTERACT)
	await _physics(3)
	await _press(InputActions.ATTACK_LIGHT)
	await _physics(60)
	assert_empty(_hits)
	assert_empty(_presenter.encounter.devices.weapons.shots)
	assert_false(_player.body.visible)
	_root.remove_child(_presenter)
	_presenter.queue_free()
	# Physics frames: they take real time, which the camera's blend runs on.
	await _physics(30)
	await _frames(2)
	assert_true(_player.body.visible, "the player is drawn again")
	assert_almost(_rig.device_blend(), 0.0, 0.001)
