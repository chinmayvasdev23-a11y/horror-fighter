extends Node
# Capture scenarios for tools/ci/capture.sh. Each scenario is a method named
# _scenario_<name> that sets a scene up, waits, and calls shot("label").
# Add a scenario for anything new that can be seen (a boss, a camera mode, a
# menu), so reviewers and scheduled runs can check it by eye.

const OUT_DIR: String = "res://tests/output/shots"

var _scenario: String = ""
var _count: int = 0


func _ready() -> void:
	var wanted: PackedStringArray = PackedStringArray()
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--scenario="):
			wanted.append(arg.substr(11))
	if wanted.is_empty():
		wanted = all_scenarios()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	for name_: String in wanted:
		if not has_method("_scenario_" + name_):
			print("capture: unknown scenario %s (known: %s)" % [name_, ", ".join(all_scenarios())])
			continue
		_scenario = name_
		_count = 0
		await call("_scenario_" + name_)
		print("capture: %s done, %d shot(s)" % [name_, _count])
	get_tree().quit()


func all_scenarios() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for m: Dictionary in get_method_list():
		var n: String = m["name"]
		if n.begins_with("_scenario_"):
			out.append(n.substr(10))
	return out


func shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	var path: String = "%s/%s_%02d_%s.png" % [OUT_DIR, _scenario, _count, label]
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(path))
	_count += 1


func frames(n: int) -> void:
	for i: int in n:
		await get_tree().process_frame


func open_sandbox() -> Node:
	var sandbox: Node = (load("res://scenes/sandbox/sandbox.tscn") as PackedScene).instantiate()
	add_child(sandbox)
	await frames(20)
	return sandbox


# A fixed camera for a scenario, made current until the scenario closes.
func look_from(parent: Node, from: Vector3, target: Vector3) -> Camera3D:
	var cam: Camera3D = Camera3D.new()
	cam.name = "CaptureCamera"
	parent.add_child(cam)
	cam.look_at_from_position(from, target, Vector3.UP)
	cam.make_current()
	return cam


func close(node: Node) -> void:
	node.queue_free()
	await frames(2)


# --- Scenarios ---------------------------------------------------------------
# Climbing in the fight (S3.13b): the player grabs the back of a walking box
# colossus, climbs, stabs the weak point (yellow), and is thrown by the
# track's shake window.
func physics(n: int) -> void:
	for i: int in n:
		await get_tree().physics_frame


func _scenario_climb() -> void:
	var demo: ClimbDemo = ClimbDemo.new()
	add_child(demo)
	await physics(10)
	await frames(5)
	await shot("approach")
	demo.player_brain.intent.press(InputActions.INTERACT)
	await physics(10)
	print("capture: climb grabbed %s at %s" % [str(demo.player_brain.climb.climbing), str(demo.player_body.global_position)])
	await shot("grabbed")
	demo.player_brain.intent.move = Vector2(0.0, 1.0)
	await physics(135)
	# Sideways over the weak point (the grab lands where the player stood).
	var state: ClimbState = demo.world.climbing.climb_state(&"player")
	for i: int in 60:
		if absf(state.local.x) < 0.05:
			break
		demo.player_brain.intent.move = Vector2(-signf(state.local.x) * 0.5, 0.0)
		await physics(1)
	demo.player_brain.intent.move = Vector2.ZERO
	await physics(10)
	print("capture: climb at %s, grip %.0f%%, colossus at %s" % [str(demo.player_body.global_position), demo.player_brain.climb.grip_fraction * 100.0, str(demo.colossus_body.global_position)])
	await shot("climbing")
	var hits: Array[HitResult] = []
	demo.world.hit_resolved.connect(func(r: HitResult) -> void: hits.append(r))
	demo.player_brain.intent.press(InputActions.ATTACK_LIGHT)
	await physics(22)
	await shot("stab")
	await physics(20)
	print("capture: climb stab hits %s" % str(hits.map(func(r: HitResult) -> String: return "%s/%s" % [r.defender_id, r.region_id])))
	var t: int = 0
	while demo.player_brain.climb.climbing and t < 200:
		await physics(1)
		t += 1
	await physics(8)
	print("capture: climb thrown after %d more frames at track time %.2f, player at %s" % [t, demo.boss_brain.track_player.time, str(demo.player_body.global_position)])
	await shot("thrown")
	await physics(80)
	print("capture: climb landed %s at %s" % [str(demo.player_body.is_on_floor()), str(demo.player_body.global_position)])
	await shot("landed")
	await close(demo)



func _scenario_sandbox() -> void:
	var sb: Node = await open_sandbox()
	await frames(60)
	await shot("start")
	await frames(90)
	await shot("fighting")
	await close(sb)


func _scenario_bodies() -> void:
	var sb: Node = await open_sandbox()
	var cycle: Array = (sb.get_script() as GDScript).get_script_constant_map()["BODY_CYCLE"]
	for i: int in cycle.size():
		sb.call("spawn_dummy", i)
		sb.call("reset_fighters")
		await frames(45)
		var entry: Array = cycle[i]
		var type_name: String = BossDefinition.BodyType.keys()[int(entry[0])]
		await shot("%s_%dm" % [type_name.to_lower(), int(float(entry[1]))])
	await close(sb)


func _scenario_crawl() -> void:
	# Software rendering runs at about 10 FPS while the game keeps real time,
	# so the crawl is slowed and watched from a camera aimed at the alcove.
	var sb: Node = await open_sandbox()
	var crawler: SurfaceCrawlerDriver = sb.get("crawler") as SurfaceCrawlerDriver
	crawler.speed = 1.5
	var started: bool = sb.call("start_crawl")
	print("capture: crawl started %s" % str(started))
	look_from(sb, Vector3(5.5, 3.0, -3.0), Vector3(0.0, 2.5, -10.0))
	var body: Node3D = CombatWorld.find(sb).actor_by_id(&"dummy").get_parent() as Node3D
	for i: int in 16:
		await frames(12)
		print("capture: crawl t%d at %s up %s" % [i, str(body.global_position), str(body.global_basis.y)])
		await shot("t%d" % i)
	await close(sb)


func _scenario_death() -> void:
	var sb: Node = await open_sandbox()
	var player: CombatActor = CombatWorld.find(sb).actor_by_id(&"player")
	player.combatant().health.damage(player.combatant().health.max_hp)
	await frames(40)
	await shot("player_dead")
	await close(sb)


# Camera for scale (S3.14): lock-on framing on a 9 m giant and the 30 m
# colossi, switching lock points, and a crawler overhead.
func press(action: StringName) -> void:
	Input.action_press(action)
	for i: int in 2:
		await get_tree().physics_frame
	Input.action_release(action)
	await get_tree().physics_frame


func _scenario_scale() -> void:
	var sb: Node = await open_sandbox()
	var rig: CameraRig = sb.get("rig") as CameraRig
	var driver: PlayerInputDriver = sb.get_node("PlayerInputDriver") as PlayerInputDriver
	for entry: Array in [[4, "giant"], [5, "colossus"], [6, "serpent"]]:
		sb.call("spawn_dummy", int(entry[0]))
		sb.call("reset_fighters")
		await frames(20)
		await press(InputActions.LOCK_ON)
		await frames(40)
		print("capture: scale %s locked %s on %s, arm %.1f pitch %.1f fov %.0f" % [entry[1], str(rig.is_locked()), str(driver.lock_socket), rig.framing.arm if rig.framing != null else 0.0, rad_to_deg(rig.pitch), rig.camera.fov])
		await shot("%s_lock" % entry[1])
		await press(InputActions.LOCK_SWITCH_RIGHT)
		await frames(40)
		print("capture: scale %s switched to %s" % [entry[1], str(driver.lock_socket)])
		await shot("%s_switch" % entry[1])
		await press(InputActions.LOCK_ON)
		await frames(5)
	# The long-limbed body crawls onto the alcove ceiling; the player stands
	# under it and locks on.
	sb.call("spawn_dummy", 0)
	sb.call("reset_fighters")
	await frames(10)
	var crawler: SurfaceCrawlerDriver = sb.get("crawler") as SurfaceCrawlerDriver
	crawler.speed = 1.5
	sb.call("start_crawl")
	var player: CombatActor = CombatWorld.find(sb).actor_by_id(&"player")
	var body: Node3D = CombatWorld.find(sb).actor_by_id(&"dummy").get_parent() as Node3D
	for i: int in 400:
		await frames(1)
		if body.global_basis.y.y < -0.9:
			break
	# Under the front of the ceiling, with open floor behind for the camera.
	player.teleport(Transform3D(Basis.looking_at(Vector3(0.0, 0.0, -1.0)), Vector3(0.0, 0.0, -6.5)))
	await frames(3)
	await press(InputActions.LOCK_ON)
	await frames(25)
	print("capture: scale crawler at %s, locked %s on %s, pitch %.1f, player at %s, camera at %s" % [str(body.global_position), str(rig.is_locked()), str(driver.lock_actor.actor_id if driver.lock_actor != null else &""), rad_to_deg(rig.pitch), str(player.get_parent().get("global_position")), str(rig.camera.global_position)])
	await shot("crawler_overhead")
	await frames(25)
	await shot("crawler_overhead_later")
	await close(sb)


# Encounter flow (S3.8): the loading screen, a trio on one shared bar taking
# turns with one attack token, one of them down, and the end.
func _scenario_encounter() -> void:
	var stage: Node3D = Node3D.new()
	add_child(stage)
	var arena: Node3D = _plain_arena(stage)
	var world: CombatWorld = CombatWorld.new()
	stage.add_child(world)
	var player: CombatActor = _standing_player(stage, Vector3(0.0, 0.0, 3.0))
	look_from(stage, Vector3(5.5, 3.8, 6.5), Vector3(-0.5, 1.0, -0.5))
	var presenter: EncounterPresenter = EncounterPresenter.new()
	stage.add_child(presenter)
	await frames(2)
	# Not awaited, to photograph the loading screen.
	presenter.load_encounter(_trio(), {&"sister": _sister()}, world, player, arena)
	await frames(2)
	await shot("loading")
	while presenter.is_loading:
		await frames(1)
	var fight: Encounter = presenter.encounter
	print("capture: encounter prewarmed %d meshes, state %s" % [presenter.prewarmed, Encounter.State.keys()[fight.state]])
	# The player outlasts the capture.
	player.combatant().health.set_max(100000.0, true)
	await frames(8)
	await shot("start")
	for i: int in 4:
		await frames(10)
		var busy: PackedStringArray = PackedStringArray()
		for key: StringName in fight.spawned_actors():
			if fight.fighter(key).combatant.executor.is_running():
				busy.append(String(key))
		print("capture: encounter t%d token %s, attacking [%s]" % [i, str(fight.tokens.holders()), ", ".join(busy)])
		await shot("turns_%d" % i)
	var first: Combatant = fight.fighter(&"sister_0").combatant
	first.health.damage(first.health.max_hp)
	await frames(30)
	print("capture: encounter down %s" % str(fight.downed_actors))
	await shot("one_down")
	for key: StringName in fight.spawned_actors():
		var c: Combatant = fight.fighter(key).combatant
		c.health.damage(c.health.max_hp)
	await frames(30)
	print("capture: encounter ended %s" % str(fight.outcome))
	await shot("victory")
	await close(stage)


# Specials in the scene (S3.7b): a lock (the dummy pulled to the pair spot,
# the fight timer paused), a clash the player wins with a press, and a burst
# on a giant that bypasses the lock.
func _scenario_specials() -> void:
	var stage: Node3D = Node3D.new()
	add_child(stage)
	_plain_arena(stage)
	var world: CombatWorld = CombatWorld.new()
	stage.add_child(world)
	var player: CombatActor = _standing_actor(stage, Vector3(0.0, 0.0, 1.5), &"player", 0, PlaceholderMoves.player_stats())
	var dummy: CombatActor = _standing_actor(stage, Vector3(0.0, 0.0, -1.2), &"dummy", 1, PlaceholderMoves.dummy_stats())
	dummy.body.rotation.y = PI
	look_from(stage, Vector3(5.0, 2.6, 0.5), Vector3(0.0, 1.0, 0.0))
	await physics(4)
	var fight: Encounter = Encounter.new()
	var director: SpecialDirector = SpecialDirector.new()
	director.read_input = false
	stage.add_child(director)
	director.bind(world, fight)
	var mine: SpecialDefinition = _capture_special(&"player_special")
	director.register_special(&"player", mine)
	await frames(4)
	await shot("before")
	player.combatant().meter.add_flat(100.0)
	player.combatant().start_action(mine.opener)
	for i: int in 90:
		await physics(1)
		if director.runner.is_locked():
			break
	await physics(2)
	print("capture: specials locked %s, timer paused %s, dummy at %s, pair spot %s" % [str(director.runner.is_locked()), str(fight.timer_paused), str(dummy.body.global_position), str(player.fighter.xform * mine.pair_offset)])
	await shot("locked")
	while director.runner.is_locked():
		await physics(1)
	await physics(30)
	print("capture: specials exit, dummy hp %.0f / %.0f" % [dummy.combatant().health.hp, dummy.combatant().health.max_hp])
	await shot("after_lock")
	# Clash: both openers at once; the player presses and wins.
	var theirs: SpecialDefinition = _capture_special(&"dummy_special")
	theirs.owner_kind = SpecialDefinition.Owner.BOSS
	director.register_special(&"dummy", theirs)
	player.teleport(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 1.5)))
	dummy.teleport(Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.0, -1.2)))
	await physics(30)
	var winners: Array = []
	director.runner.clash_ended.connect(func(w: StringName, l: StringName) -> void: winners.append([w, l]))
	for actor: CombatActor in [player, dummy]:
		actor.combatant().meter.add_flat(100.0)
	player.combatant().start_action(mine.opener)
	dummy.combatant().start_action(theirs.opener)
	for i: int in 60:
		await physics(1)
		if director.runner.in_clash():
			break
	await physics(10)
	print("capture: specials clash %s" % str(director.runner.in_clash()))
	await shot("clash")
	director.press_clash()
	for i: int in 120:
		await physics(1)
		if not winners.is_empty():
			break
	await physics(6)
	print("capture: specials clash won by %s, locked %s" % [str(winners), str(director.runner.is_locked())])
	await shot("clash_won")
	while director.runner.is_locked():
		await physics(1)
	await physics(30)
	# Burst: a giant takes the in-arena burst, no lock.
	var giant_stats: CombatantStats = PlaceholderMoves.dummy_stats()
	giant_stats.mass_class = CombatantStats.MassClass.GIANT
	dummy.combatant().stats = giant_stats
	player.teleport(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 1.5)))
	dummy.teleport(Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.0, -1.2)))
	await physics(30)
	var bursts: Array = []
	director.runner.burst_landed.connect(func(_a: StringName, _v: StringName, hp: float) -> void: bursts.append(hp))
	player.combatant().meter.add_flat(100.0)
	player.combatant().start_action(mine.opener)
	for i: int in 90:
		await physics(1)
		if not bursts.is_empty():
			break
	await physics(4)
	print("capture: specials burst %s, locked %s" % [str(bursts), str(director.runner.is_locked())])
	await shot("burst")
	await close(stage)


func _capture_special(id: StringName) -> SpecialDefinition:
	var s: SpecialDefinition = PlaceholderMoves.player_special()
	s.special_id = id
	var q: CinematicSequence = CinematicSequence.new()
	q.sequence_id = &"capture_full"
	var w: WaitStep = WaitStep.new()
	w.seconds = 0.6
	q.steps.append(w)
	var d: DamageStep = DamageStep.new()
	d.source = SpecialStage.ATTACKER
	d.target = SpecialStage.VICTIM
	d.max_hp_share = 1.0
	q.steps.append(d)
	s.full_sequence = q
	s.snap_sequence = q
	return s


func _standing_actor(parent: Node3D, at: Vector3, id: StringName, team: int, stats: CombatantStats) -> CombatActor:
	var body: CharacterBody3D = CharacterBody3D.new()
	body.name = String(id)
	body.position = at
	body.collision_layer = 2
	body.collision_mask = 1 | 4
	var shape: CollisionShape3D = CollisionShape3D.new()
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	shape.shape = capsule
	shape.position = Vector3(0.0, 0.9, 0.0)
	body.add_child(shape)
	parent.add_child(body)
	var rig_parts: Dictionary = MannequinSetup.attach(body, MannequinFactory.humanoid(), ProceduralClips.default_actions(), false)
	var actor: CombatActor = CombatActor.new()
	actor.actor_id = id
	actor.team = team
	actor.is_player = id == &"player"
	actor.stats = stats
	actor.hurt_capsules = PlaceholderMoves.player_hurt_capsules() if actor.is_player else PlaceholderMoves.dummy_hurt_capsules()
	actor.skeleton_path = NodePath("../Mannequin/Skeleton")
	body.add_child(actor)
	MannequinSetup.setup_drivers(actor, rig_parts)
	return actor


func _plain_arena(parent: Node3D) -> Node3D:
	var arena: Node3D = Node3D.new()
	parent.add_child(arena)
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.05, 0.07)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.48, 0.55)
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	arena.add_child(we)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, 30.0, 0.0)
	sun.shadow_enabled = true
	arena.add_child(sun)
	var ground: StaticBody3D = StaticBody3D.new()
	ground.position = Vector3(0.0, -0.5, 0.0)
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(30.0, 1.0, 30.0)
	shape.shape = box
	ground.add_child(shape)
	var mesh_instance: MeshInstance3D = MeshInstance3D.new()
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = box.size
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = Color(0.18, 0.17, 0.16)
	mesh.material = material
	mesh_instance.mesh = mesh
	ground.add_child(mesh_instance)
	arena.add_child(ground)
	return arena


func _standing_player(parent: Node3D, at: Vector3) -> CombatActor:
	var body: CharacterBody3D = CharacterBody3D.new()
	body.name = "Player"
	body.position = at
	body.collision_layer = 2
	body.collision_mask = 1 | 4
	var shape: CollisionShape3D = CollisionShape3D.new()
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	shape.shape = capsule
	shape.position = Vector3(0.0, 0.9, 0.0)
	body.add_child(shape)
	parent.add_child(body)
	var rig_parts: Dictionary = MannequinSetup.attach(body, MannequinFactory.humanoid(), ProceduralClips.default_actions(), false)
	var actor: CombatActor = CombatActor.new()
	actor.actor_id = &"player"
	actor.is_player = true
	actor.stats = PlaceholderMoves.player_stats()
	actor.hurt_capsules = PlaceholderMoves.player_hurt_capsules()
	actor.skeleton_path = NodePath("../Mannequin/Skeleton")
	body.add_child(actor)
	MannequinSetup.setup_drivers(actor, rig_parts)
	return actor


func _sister() -> BossDefinition:
	var boss: BossDefinition = BossDefinition.new()
	boss.boss_id = &"sister"
	boss.display_name_key = "BOSS_TRAINING_DUMMY"
	boss.height = 2.4
	boss.scale_tier = BossDefinition.ScaleTier.S
	boss.stats = PlaceholderMoves.dummy_stats()
	boss.hurt_capsules = PlaceholderMoves.dummy_hurt_capsules()
	var lock_point: LockOnSocket = LockOnSocket.new()
	lock_point.socket = &"torso"
	boss.lock_on_sockets = [lock_point]
	var phase: BossPhaseDefinition = BossPhaseDefinition.new()
	var pool: Array[BossMoveEntry] = []
	for action: ActionDefinition in [PlaceholderMoves.dummy_sweep(), PlaceholderMoves.dummy_slam()]:
		var entry: BossMoveEntry = BossMoveEntry.new()
		entry.action = action
		entry.max_distance = 2.8
		entry.max_angle_deg = 90.0
		pool.append(entry)
	phase.move_pool = pool
	boss.phases = [phase]
	return boss


func _trio() -> EncounterDefinition:
	var trio: EncounterDefinition = EncounterDefinition.new()
	trio.encounter_id = &"capture_trio"
	trio.end_condition = EncounterDefinition.EndCondition.ALL_DOWN
	var actors: Array[EncounterActorDef] = []
	var offsets: Array[Vector3] = [Vector3(-3.0, 0.0, -1.0), Vector3(0.0, 0.0, -2.5), Vector3(3.0, 0.0, -1.0)]
	for i: int in 3:
		var actor: EncounterActorDef = EncounterActorDef.new()
		actor.actor_key = StringName("sister_%d" % i)
		actor.boss_id = &"sister"
		actor.spawn_offset = offsets[i]
		actor.shared_bar = &"sisters"
		actors.append(actor)
	trio.actors = actors
	return trio
