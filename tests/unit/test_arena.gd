extends TestCase
# Arena swaps (S3.9, D-18) without a scene: the plan of a phase, swap groups
# on a node tree, render distances by tier, background loading and the
# encounter's side of a swap.

const TICK: float = 1.0 / 60.0
const BELOW: String = "res://tests/fixtures/arena/arena_below.tscn"
const PASSAGE: String = "res://tests/fixtures/arena/passage.tscn"

var sim: CombatSimulation
var player: SimFighter
var fight: Encounter
# ["preload", path], ["swap", from, to, path or ""], ["arrived"]
var events: Array = []


func before_each() -> void:
	events = []


# --- Builders ------------------------------------------------------------------

func in_place(on: Array = [], off: Array = []) -> ArenaSwapSpec:
	var s: ArenaSwapSpec = ArenaSwapSpec.new()
	s.kind = ArenaSwapSpec.Kind.IN_PLACE
	s.groups_on = PackedStringArray(on)
	s.groups_off = PackedStringArray(off)
	return s


func streamed(path: String = BELOW, transit: ArenaSwapSpec.Transit = ArenaSwapSpec.Transit.CUTSCENE) -> ArenaSwapSpec:
	var s: ArenaSwapSpec = ArenaSwapSpec.new()
	s.kind = ArenaSwapSpec.Kind.STREAMED
	s.target_scene = path
	s.transit = transit
	s.traversal_scene = PASSAGE
	return s


# One phase per entry of `swaps` (null = no arena change), with thresholds.
func boss(swaps: Array, thresholds: Array) -> BossDefinition:
	var d: BossDefinition = BossDefinition.new()
	d.boss_id = &"witch"
	d.display_name_key = "BOSS_TRAINING_DUMMY"
	d.height = 2.4
	d.scale_tier = BossDefinition.ScaleTier.S
	d.stats = PlaceholderMoves.dummy_stats()
	d.hurt_capsules = PlaceholderMoves.dummy_hurt_capsules()
	var phases: Array[BossPhaseDefinition] = []
	for i: int in swaps.size():
		var p: BossPhaseDefinition = BossPhaseDefinition.new()
		p.phase_index = i
		p.entry_hp_pct = thresholds[i]
		var entry: BossMoveEntry = BossMoveEntry.new()
		entry.action = PlaceholderMoves.dummy_sweep()
		entry.max_distance = 3.0
		p.move_pool = [entry]
		p.arena_transition = swaps[i]
		phases.append(p)
	d.phases = phases
	return d


func begin(witch: BossDefinition, performs: bool = true, snapshot: EncounterSnapshot = null) -> Encounter:
	sim = CombatSimulation.new()
	var stats: CombatantStats = PlaceholderMoves.player_stats()
	stats.max_hp = 100000.0
	player = SimFighter.new(&"player", 0, Combatant.new(&"player", stats, 0))
	player.hurt_defs = PlaceholderMoves.player_hurt_capsules()
	player.set_position(Vector3(0.0, 0.0, 3.0))
	player.xform_prev = player.xform
	sim.add(player)
	var definition: EncounterDefinition = EncounterDefinition.new()
	definition.encounter_id = &"swap_fight"
	var actor: EncounterActorDef = EncounterActorDef.new()
	actor.actor_key = &"witch"
	actor.boss_id = &"witch"
	actor.spawn_offset = Vector3(0.0, 0.0, -3.0)
	definition.actors = [actor]
	fight = Encounter.new(definition, {&"witch": witch}, sim)
	fight.performs_arena_swaps = performs
	fight.arena_preload_wanted.connect(_on_preload)
	fight.arena_swap_started.connect(_on_swap)
	fight.arena_swap_finished.connect(_on_arrived)
	assert_empty(fight.start(player, snapshot))
	return fight


func _on_preload(swap: ArenaSwapSpec) -> void:
	events.append(["preload", swap.target_scene])


func _on_swap(from_index: int, to_index: int, swap: ArenaSwapSpec) -> void:
	events.append(["swap", from_index, to_index, swap.target_scene if swap != null else ""])


func _on_arrived() -> void:
	events.append(["arrived"])


func run(ticks: int) -> void:
	for i: int in ticks:
		sim.step(TICK)
		fight.step(TICK)


func hurt(share: float) -> void:
	var c: Combatant = fight.fighter(&"witch").combatant
	c.health.damage(c.health.max_hp * share)


# --- The plan of a phase ---------------------------------------------------------

func test_groups_start_opposite_to_their_first_swap_and_add_up() -> void:
	var witch: BossDefinition = boss([null, in_place(["pit"], ["walls"]), in_place(["walls"])], [1.0, 0.6, 0.3])
	var start: ArenaPlan = ArenaPlan.at_phase(witch, 0, 0)
	assert_eq(start.scene_path, "")
	assert_eq(start.group_states, {"walls": true, "pit": false})
	assert_eq(ArenaPlan.at_phase(witch, 1, 0).group_states, {"walls": false, "pit": true})
	assert_eq(ArenaPlan.at_phase(witch, 2, 0).group_states, {"walls": true, "pit": true})
	assert_eq(ArenaPlan.swaps_between(witch, 0, 2, 0).size(), 2, "a jumped phase still changes the arena")


func test_a_streamed_swap_starts_a_new_scene_with_its_own_groups() -> void:
	var move: ArenaSwapSpec = streamed()
	move.groups_off = PackedStringArray(["bridge"])
	var witch: BossDefinition = boss([null, in_place([], ["walls"]), move, in_place(["rubble"])], [1.0, 0.7, 0.5, 0.2])
	var first: ArenaPlan = ArenaPlan.at_phase(witch, 1, 0)
	assert_eq(first.scene_path, "")
	assert_eq(first.group_states, {"walls": false}, "the next scene's groups are not this one's")
	var below: ArenaPlan = ArenaPlan.at_phase(witch, 2, 0)
	assert_eq(below.scene_path, BELOW)
	assert_eq(below.group_states, {"bridge": false, "rubble": false})
	assert_eq(ArenaPlan.at_phase(witch, 3, 0).group_states, {"bridge": false, "rubble": true})
	assert_eq(ArenaPlan.streamed_between(witch, 0, 3, 0), move)
	assert_null(ArenaPlan.streamed_between(witch, 2, 3, 0))


func test_phase_zero_and_phases_above_the_run_tier_change_nothing() -> void:
	var witch: BossDefinition = boss([in_place(["a"]), in_place(["b"]), in_place(["c"])], [1.0, 0.6, 0.3])
	witch.phases[1].min_run_tier = 2
	assert_eq(ArenaPlan.at_phase(witch, 2, 0).group_states, {"c": true})
	assert_eq(ArenaPlan.at_phase(witch, 2, 2).group_states, {"b": true, "c": true})
	assert_null(ArenaPlan.swap_of(witch, 0, 3))
	assert_eq(ArenaPlan.at_phase(null, 2, 0).group_states, {})


func test_validation() -> void:
	assert_empty(in_place(["a"], ["b"]).validate())
	assert_not_empty(in_place(["a"], ["a"]).validate(), "on and off at once")
	var arena: ArenaDefinition = ArenaDefinition.new()
	arena.arena_id = &"hall"
	assert_empty(arena.validate())
	arena.far_plane = 0.0
	assert_not_empty(arena.validate())
	arena.far_plane = -1.0
	arena.fog_depth = -5.0
	assert_not_empty(arena.validate())


# --- Render distances ------------------------------------------------------------

func test_render_distances_follow_the_tier_unless_the_arena_overrides() -> void:
	var small: Dictionary = ArenaRenderSettings.resolve(null, BossDefinition.ScaleTier.S)
	var colossal: Dictionary = ArenaRenderSettings.resolve(ArenaDefinition.new(), BossDefinition.ScaleTier.XL)
	for key: StringName in [ArenaRenderSettings.SHADOW_DISTANCE, ArenaRenderSettings.FOG_DEPTH, ArenaRenderSettings.FAR_PLANE]:
		assert_gt(float(colossal[key]), float(small[key]), String(key))
	var arena: ArenaDefinition = ArenaDefinition.new()
	arena.fog_depth = 33.0
	var mixed: Dictionary = ArenaRenderSettings.resolve(arena, BossDefinition.ScaleTier.S)
	assert_eq(mixed[ArenaRenderSettings.FOG_DEPTH], 33.0)
	assert_eq(mixed[ArenaRenderSettings.FAR_PLANE], small[ArenaRenderSettings.FAR_PLANE])
	var giant: BossDefinition = boss([null], [1.0])
	giant.boss_id = &"giant"
	giant.scale_tier = BossDefinition.ScaleTier.L
	var duo: EncounterDefinition = EncounterDefinition.new()
	for id: StringName in [&"witch", &"giant"]:
		var actor: EncounterActorDef = EncounterActorDef.new()
		actor.actor_key = id
		actor.boss_id = id
		duo.actors.append(actor)
	var roster: Dictionary = {&"witch": boss([null], [1.0]), &"giant": giant}
	assert_eq(ArenaRenderSettings.largest_tier(duo, roster), BossDefinition.ScaleTier.L)


func test_render_distances_go_onto_a_copy_of_the_environment_and_back() -> void:
	var root: Node3D = Node3D.new()
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	root.add_child(sun)
	var authored: Environment = Environment.new()
	authored.fog_enabled = true
	var sky: WorldEnvironment = WorldEnvironment.new()
	sky.environment = authored
	root.add_child(sky)
	var shadows: float = sun.directional_shadow_max_distance
	ArenaRenderSettings.apply(root, ArenaRenderSettings.resolve(null, BossDefinition.ScaleTier.XL))
	assert_almost(sun.directional_shadow_max_distance, 250.0)
	assert_ne(sky.environment, authored, "the shared resource is left alone")
	assert_almost(sky.environment.fog_depth_end, 600.0)
	assert_eq(sky.environment.fog_mode, Environment.FOG_MODE_DEPTH)
	assert_almost(authored.fog_depth_end, 100.0)
	ArenaRenderSettings.restore(root)
	assert_almost(sun.directional_shadow_max_distance, shadows)
	assert_eq(sky.environment, authored)
	authored.fog_enabled = false
	ArenaRenderSettings.apply(root, ArenaRenderSettings.resolve(null, BossDefinition.ScaleTier.S))
	assert_eq(sky.environment, authored, "an arena without fog gets none")
	root.free()


# --- Swap groups -----------------------------------------------------------------

func test_switching_groups_and_restoring_them() -> void:
	var root: Node3D = Node3D.new()
	var tower: Node3D = Node3D.new()
	tower.add_to_group("tower")
	root.add_child(tower)
	var night: WorldEnvironment = WorldEnvironment.new()
	var night_env: Environment = Environment.new()
	night.environment = night_env
	tower.add_child(night)
	var day: WorldEnvironment = WorldEnvironment.new()
	var day_env: Environment = Environment.new()
	day.environment = day_env
	day.add_to_group("day")
	root.add_child(day)
	var barrier: CollisionShape3D = CollisionShape3D.new()
	barrier.add_to_group("day")
	root.add_child(barrier)
	var ruin: Node3D = Node3D.new()
	ruin.add_to_group("ruin")
	ruin.visible = false
	ruin.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(ruin)

	ArenaSwitch.apply(root, {"tower": false, "day": true, "ruin": false})
	assert_false(tower.visible)
	assert_eq(tower.process_mode, Node.PROCESS_MODE_DISABLED)
	assert_null(night.environment, "an environment under a switched-off node is given up")
	assert_eq(day.environment, day_env)
	assert_false(barrier.disabled)
	assert_false(ruin.visible)

	ArenaSwitch.apply(root, {"tower": true, "day": false, "ruin": true})
	assert_true(tower.visible)
	assert_eq(night.environment, night_env)
	assert_null(day.environment)
	assert_true(barrier.disabled)
	assert_true(ruin.visible, "authored off, switched on")
	assert_eq(ruin.process_mode, Node.PROCESS_MODE_INHERIT)

	ArenaSwitch.restore(root)
	assert_eq(night.environment, night_env)
	assert_eq(day.environment, day_env)
	assert_false(barrier.disabled)
	assert_false(ruin.visible, "as authored again")
	assert_eq(ruin.process_mode, Node.PROCESS_MODE_DISABLED)
	root.free()


# --- Background loading ----------------------------------------------------------

func test_streamer_loads_one_at_a_time_and_refuses_a_missing_scene() -> void:
	var streamer: ArenaStreamer = ArenaStreamer.new()
	assert_false(streamer.request("res://tests/fixtures/arena/nowhere.tscn"))
	assert_true(streamer.has_failed("res://tests/fixtures/arena/nowhere.tscn"))
	assert_false(streamer.request(""))
	assert_true(streamer.request(BELOW))
	assert_true(streamer.request(PASSAGE))
	assert_true(streamer.request(BELOW), "asking twice is fine")
	assert_eq(streamer.loading(), BELOW)
	assert_false(streamer.is_ready(PASSAGE))
	# Wall time, not a poll count: a load right after a reimport can be slow.
	var deadline: int = Time.get_ticks_msec() + 5000
	while not (streamer.is_ready(BELOW) and streamer.is_ready(PASSAGE)) and Time.get_ticks_msec() < deadline:
		OS.delay_msec(2)
		streamer.poll()
	assert_not_null(streamer.packed(BELOW))
	assert_not_null(streamer.packed(PASSAGE))
	assert_eq(streamer.loading(), "")
	streamer.drain()
	assert_eq(ResourceLoader.load_threaded_get_status(BELOW), ResourceLoader.THREAD_LOAD_INVALID_RESOURCE, "every request was collected")


# --- The encounter's side --------------------------------------------------------

func test_a_change_in_place_is_announced_without_holding_the_fight() -> void:
	begin(boss([null, in_place(["pit"])], [1.0, 0.5]))
	run(5)
	assert_eq(events, [])
	hurt(0.6)
	run(5)
	assert_eq(events, [["swap", 0, 1, ""]])
	assert_false(fight.in_transit)
	assert_eq(fight.arena_plan().group_states, {"pit": true})
	assert_not_null(fight.checkpoint)


func test_preload_comes_once_at_the_hp_threshold() -> void:
	var witch: BossDefinition = boss([null, streamed()], [1.0, 0.4])
	begin(witch)
	hurt(0.3)
	run(5)
	assert_eq(events, [], "70% is above the default 65%")
	hurt(0.1)
	run(30)
	assert_eq(events, [["preload", BELOW]])


func test_a_streamed_swap_holds_the_fight_until_arrival() -> void:
	begin(boss([null, streamed()], [1.0, 0.5]))
	run(60)
	hurt(0.6)
	run(5)
	assert_true(fight.in_transit)
	assert_eq(events, [["preload", BELOW], ["swap", 0, 1, BELOW]])
	var witch: SimFighter = fight.fighter(&"witch")
	var brain: BossBrain = fight.brain_of(&"witch")
	assert_true(brain.held)
	assert_true(player.combatant.in_cinematic)
	assert_true(player.combatant.cinematic_invulnerable)
	assert_true(witch.combatant.cinematic_invulnerable)
	assert_null(fight.checkpoint, "the checkpoint waits for the new arena")
	var seconds: float = fight.fight_seconds
	var at: Vector3 = witch.position()
	run(120)
	assert_almost(fight.fight_seconds, seconds)
	assert_vec_almost(witch.position(), at, 0.01)
	assert_false(witch.combatant.executor.is_running())

	var spawn: Transform3D = Transform3D(Basis.IDENTITY, Vector3(1.0, -10.0, 6.0))
	var centre: Transform3D = Transform3D(Basis.IDENTITY, Vector3(2.0, -10.0, -4.0))
	fight.finish_arena_swap(spawn, centre)
	assert_false(fight.in_transit)
	assert_false(brain.held)
	assert_false(player.combatant.in_cinematic)
	assert_false(player.combatant.cinematic_invulnerable)
	assert_false(witch.combatant.cinematic_invulnerable)
	assert_vec_almost(player.position(), spawn.origin)
	assert_vec_almost(witch.position(), Vector3(2.0, -10.0, -7.0))
	assert_almost(brain.floor_height, -10.0)
	assert_eq(events.back(), ["arrived"])
	run(1)
	assert_not_null(fight.checkpoint)
	var saved: Array = fight.checkpoint.actor_entry(&"witch")["position"]
	assert_almost(float(saved[1]), -10.0, 0.1)
	run(120)
	assert_gt(fight.fight_seconds, seconds + 1.0)
	fight.finish_arena_swap(spawn, centre)
	assert_eq(events.filter(func(e: Array) -> bool: return e[0] == "arrived").size(), 1, "only once")


func test_a_streamed_swap_waits_for_the_transition_sequence() -> void:
	var witch: BossDefinition = boss([null, streamed()], [1.0, 0.5])
	var roar: CinematicSequence = CinematicSequence.new()
	roar.sequence_id = &"roar"
	witch.phases[1].transition_sequence = roar
	begin(witch)
	hurt(0.6)
	run(60)
	assert_eq(fight.brain_of(&"witch").phase_index, 1)
	assert_false(fight.in_transit)
	assert_null(fight.checkpoint)
	fight.finish_transition(&"witch")
	run(2)
	assert_true(fight.in_transit)


func test_a_traversal_leaves_the_player_free_and_waits_without_limit() -> void:
	begin(boss([null, streamed(BELOW, ArenaSwapSpec.Transit.TRAVERSAL)], [1.0, 0.5]))
	hurt(0.6)
	run(5)
	assert_true(fight.in_transit)
	assert_false(player.combatant.in_cinematic)
	assert_true(player.combatant.cinematic_invulnerable)
	run(roundi((Encounter.CUTSCENE_TRANSIT_TIMEOUT + 5.0) / TICK))
	assert_true(fight.in_transit)


func test_a_cutscene_nobody_finishes_ends_by_itself() -> void:
	begin(boss([null, streamed()], [1.0, 0.5]))
	hurt(0.6)
	run(5)
	run(roundi((Encounter.CUTSCENE_TRANSIT_TIMEOUT + 1.0) / TICK))
	assert_false(fight.in_transit)
	assert_false(player.combatant.in_cinematic)


func test_without_a_performer_the_fight_never_holds() -> void:
	begin(boss([null, streamed()], [1.0, 0.5]), false)
	hurt(0.6)
	run(5)
	assert_false(fight.in_transit)
	assert_false(player.combatant.in_cinematic)
	assert_eq(events.back(), ["swap", 0, 1, BELOW])
	assert_not_null(fight.checkpoint)


func test_a_boss_killed_before_the_swap_starts_does_not_move_the_fight() -> void:
	var witch: BossDefinition = boss([null, streamed()], [1.0, 0.5])
	var roar: CinematicSequence = CinematicSequence.new()
	witch.phases[1].transition_sequence = roar
	begin(witch)
	hurt(0.6)
	run(5)
	hurt(1.0)
	run(5)
	assert_eq(fight.state, Encounter.State.VICTORY)
	assert_false(fight.in_transit)
	assert_eq(events, [["preload", BELOW]])


func test_a_retry_resumes_in_the_arena_of_its_phase() -> void:
	var witch: BossDefinition = boss([null, streamed()], [1.0, 0.5])
	begin(witch, false)
	hurt(0.6)
	run(5)
	var snapshot: EncounterSnapshot = EncounterSnapshot.from_dict(JSON.parse_string(JSON.stringify(fight.checkpoint.to_dict())))
	events = []
	begin(witch, true, snapshot)
	assert_eq(fight.arena_plan(snapshot).scene_path, BELOW)
	assert_eq(fight.arena_plan().scene_path, BELOW)
	run(30)
	assert_false(fight.in_transit, "already there")
	assert_eq(events, [])


# A use that a swap ends must let go of the player at once: during a traversal
# the devices are not stepped, so a stale DeviceIntent would hold the player
# still in the passage until a finish_arena_swap() that never comes.
func test_a_traversal_lets_go_of_a_player_at_a_device() -> void:
	begin(boss([null, streamed(BELOW, ArenaSwapSpec.Transit.TRAVERSAL)], [1.0, 0.5]))
	var brain: PlayerBrain = PlayerBrain.new(PlaceholderMoves.player_moveset(), PlaceholderMoves.player_stats().defense_or_default())
	player.brain = brain
	var ballista: ArenaDeviceDef = ArenaDeviceDef.new()
	ballista.device_id = &"ballista"
	ballista.kind = ArenaDeviceDef.Kind.MOUNTED_WEAPON
	ballista.states = PackedStringArray(["ready"])
	ballista.initial_state = &"ready"
	ballista.weapon = MountedWeaponDef.new()
	fight.devices.add_device(ballista)
	fight.devices.set_position(&"ballista", player.position())
	fight.add_device_user(&"player", brain.device)
	brain.intent.press(InputActions.INTERACT)
	run(3)
	assert_eq(brain.device.using, &"ballista")
	hurt(0.6)
	run(2)
	assert_true(fight.in_transit)
	assert_eq(brain.device.using, &"", "the swap ended the use")
	brain.intent.hold(InputActions.INTERACT, false)
	brain.intent.move = Vector2(0.0, -1.0)
	run(10)
	assert_eq(brain.using_device_id, &"")
	assert_gt(player.velocity.length(), 0.1, "the player walks the passage")
