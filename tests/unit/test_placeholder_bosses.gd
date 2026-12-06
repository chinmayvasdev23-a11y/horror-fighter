extends TestCase
# The five placeholder bosses (S3.10): their data validates and has the shape
# the card asks for, every attack is readable, the arena scenes they name exist
# and match their builder, the scene checks catch what they should, and each
# boss fights in the headless simulation.

const TICK: float = 1.0 / 60.0
const RUN_SEED: int = 777

var sim: CombatSimulation
var player: SimFighter
var fight: Encounter
var started: Array[String] = []
var preloads: Array[ArenaSwapSpec] = []


func before_each() -> void:
	started = []
	preloads = []


# --- Helpers ---------------------------------------------------------------------

# A fresh simulation with a passive player who survives, and the encounter
# started with the intro finished.
func begin(definition: EncounterDefinition) -> Encounter:
	sim = CombatSimulation.new()
	var stats: CombatantStats = PlaceholderMoves.player_stats()
	stats.max_hp = 100000.0
	player = SimFighter.new(&"player", 0, Combatant.new(&"player", stats, 0))
	player.hurt_defs = PlaceholderMoves.player_hurt_capsules()
	player.set_position(Vector3(0.0, 0.0, 3.0))
	player.xform_prev = player.xform
	sim.add(player)
	fight = Encounter.new(definition, PlaceholderBosses.roster(), sim, ScalingConfig.new(), 0, RUN_SEED, 0)
	fight.actor_spawned.connect(_on_spawned)
	fight.arena_preload_wanted.connect(_on_preload)
	assert_empty(fight.start(player))
	fight.finish_intro()
	return fight


func _on_spawned(key: StringName, f: SimFighter) -> void:
	f.combatant.executor.started.connect(_on_action.bind(key))


func _on_action(action: ActionDefinition, key: StringName) -> void:
	started.append("%s:%s" % [key, action.action_id])


func _on_preload(swap: ArenaSwapSpec) -> void:
	preloads.append(swap)


func run(ticks: int) -> void:
	for i: int in ticks:
		sim.step(TICK)
		fight.step(TICK)


func distinct(list: Array[String]) -> int:
	var seen: Dictionary = {}
	for item: String in list:
		seen[item] = true
	return seen.size()


func pool_ids(phase: BossPhaseDefinition) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for e: BossMoveEntry in phase.move_pool:
		if not out.has(String(e.action.action_id)):
			out.append(String(e.action.action_id))
	return out


# --- Data ----------------------------------------------------------------------------

func test_every_boss_and_encounter_validates() -> void:
	var bosses: Array[BossDefinition] = PlaceholderBosses.all_bosses()
	assert_eq(bosses.size(), 5)
	for boss: BossDefinition in bosses:
		assert_empty(boss.validate(), String(boss.boss_id))
		assert_false(boss.display_name_key.is_empty(), "%s has a name key" % boss.boss_id)
	var ids: PackedStringArray = PackedStringArray()
	for boss: BossDefinition in bosses:
		assert_false(ids.has(String(boss.boss_id)), "boss ids are unique")
		ids.append(String(boss.boss_id))
	for e: EncounterDefinition in PlaceholderBosses.all_encounters():
		assert_empty(e.validate(), String(e.encounter_id))
		for id: String in e.boss_ids():
			assert_true(ids.has(id), "%s names a boss that exists" % e.encounter_id)


func test_tiers_bodies_and_heights() -> void:
	var want: Array = [
		[PlaceholderBosses.duelist(), BossDefinition.ScaleTier.S, BossDefinition.BodyType.HUMANOID],
		[PlaceholderBosses.giant(), BossDefinition.ScaleTier.L, BossDefinition.BodyType.GIANT],
		[PlaceholderBosses.sister(), BossDefinition.ScaleTier.S, BossDefinition.BodyType.FLOATING_ROBED],
		[PlaceholderBosses.colossus(), BossDefinition.ScaleTier.XL, BossDefinition.BodyType.COLOSSUS],
		[PlaceholderBosses.crawler(), BossDefinition.ScaleTier.M, BossDefinition.BodyType.LONG_LIMBED],
	]
	for row: Array in want:
		var boss: BossDefinition = row[0]
		assert_eq(boss.scale_tier, row[1], "%s tier" % boss.boss_id)
		assert_eq(boss.body_type, row[2], "%s body" % boss.boss_id)
		assert_true(BossDefinition.height_fits_tier(boss.height, boss.scale_tier), "%s height" % boss.boss_id)


func test_the_duelist_has_two_phases_ten_moves_branches_and_a_special() -> void:
	var boss: BossDefinition = PlaceholderBosses.duelist()
	assert_eq(boss.phases.size(), 2)
	assert_lt(pool_ids(boss.phases[0]).size(), 10.0, "the first phase is a subset")
	assert_eq(pool_ids(boss.phases[1]).size(), 10, "ten moves in the pool")
	var branching: int = 0
	for e: BossMoveEntry in boss.phases[1].move_pool:
		branching += e.branches.size()
	assert_gt(float(branching), 1.0, "several branch rules")
	assert_eq(boss.specials.size(), 1)
	assert_eq(boss.specials[0].owner_kind, SpecialDefinition.Owner.BOSS)
	assert_empty(boss.specials[0].validate())
	var played: Dictionary = {}
	for step: SequenceStep in boss.specials[0].full_sequence.steps:
		var play: PlayAnimationStep = step as PlayAnimationStep
		if play != null:
			played[play.clip] = true
	assert_false(played.has(&"dummy_special_opener"), "the sequences use the duelist's own clip name")
	assert_true(played.has(boss.specials[0].opener.action_id))


func test_the_giant_has_a_streamed_second_arena_and_lower_limb_lock_points() -> void:
	var boss: BossDefinition = PlaceholderBosses.giant()
	assert_eq(boss.phases.size(), 2)
	assert_eq(pool_ids(boss.phases[1]).size(), 8, "eight moves in the pool")
	var swap: ArenaSwapSpec = boss.phases[1].arena_transition
	assert_not_null(swap)
	assert_eq(swap.kind, ArenaSwapSpec.Kind.STREAMED)
	assert_eq(swap.target_scene, PlaceholderArenas.path_of(PlaceholderArenas.GIANT_BELOW))
	assert_gt(swap.preload_hp_pct, boss.phases[1].entry_hp_pct, "it preloads before the phase starts")
	var low: int = 0
	for l: LockOnSocket in boss.lock_on_sockets:
		if l.lower_limb:
			low += 1
	assert_gt(float(low), 1.0, "both ankles")
	assert_true(PlaceholderBosses.giant_encounter().arena.scene != swap.target_scene, "the second arena is another scene")


# S3.F3c: every giant move is armoured from its start to the end of its last
# active window, above the player's light, heavy and climb stab and below the
# special opener (an ARMORED hit never confirms a special).
func test_the_giant_armours_its_swings_against_everything_but_the_opener() -> void:
	var strongest: float = PlaceholderMoves.player_heavy().payload.poise_damage
	for i: int in 3:
		strongest = maxf(strongest, PlaceholderMoves.player_light(i).payload.poise_damage)
	strongest = maxf(strongest, PlaceholderMoves.player_climb_stab().payload.poise_damage)
	var opener: float = PlaceholderMoves.player_special().opener.payload.poise_damage
	var boss: BossDefinition = PlaceholderBosses.giant()
	var checked: int = 0
	for phase: BossPhaseDefinition in boss.phases:
		for e: BossMoveEntry in phase.move_pool:
			var a: ActionDefinition = e.action
			assert_false(a.armor_windows.is_empty(), "%s is armoured" % a.action_id)
			if a.armor_windows.is_empty():
				continue
			var w: ArmorWindow = a.armor_windows[0]
			assert_almost(w.start, 0.0, 0.0001, "%s from its start" % a.action_id)
			assert_gt(w.end + 0.0001, a.last_active_end(), "%s through its last active frame" % a.action_id)
			assert_lt(w.end, a.total_duration, "%s leaves its recovery open" % a.action_id)
			assert_gt(w.poise_bonus, strongest - 0.0001, "%s shrugs off lights, heavies and stabs" % a.action_id)
			assert_lt(w.poise_bonus, opener, "%s lets the special opener through" % a.action_id)
			checked += 1
	assert_gt(float(checked), 7.0, "every move of both phases")


# S3.F3c: a bodiless boss is as wide as its body in a scene, so a player at a
# giant's feet stands as far out in the simulator as in the game.
func test_a_bodiless_boss_takes_its_body_radius() -> void:
	begin(PlaceholderBosses.giant_encounter())
	var giant: SimFighter = null
	for f: SimFighter in sim.fighters:
		if f.team != 0:
			giant = f
	assert_not_null(giant)
	assert_almost(giant.radius, PlaceholderBosses.giant().body_radius(), 0.0001)
	assert_almost(BossDefinition.body_radius_for(10.0), 1.2, 0.0001, "0.12 of a giant's height")
	assert_almost(EncounterPresenter.body_radius_for(10.0), BossDefinition.body_radius_for(10.0), 0.0001, "the scene uses the same radius")


func test_the_sisters_share_a_bar_and_one_token() -> void:
	var e: EncounterDefinition = PlaceholderBosses.trio_encounter()
	assert_eq(e.actors.size(), 3)
	assert_eq(e.attack_tokens, 1)
	assert_eq(e.end_condition, EncounterDefinition.EndCondition.ALL_DOWN)
	var keys: PackedStringArray = PackedStringArray()
	for a: EncounterActorDef in e.actors:
		assert_eq(a.shared_bar, &"sisters")
		assert_eq(a.boss_id, PlaceholderBosses.SISTER)
		assert_false(keys.has(String(a.actor_key)))
		keys.append(String(a.actor_key))
	assert_eq(e.triggers.size(), 1)
	assert_true(e.triggers[0].enrage)
	assert_true(e.triggers[0].fired_by(&"sister_a"), "any sister's fall")


func test_the_colossus_has_a_track_parts_lock_points_and_devices() -> void:
	var boss: BossDefinition = PlaceholderBosses.colossus()
	assert_true(boss.is_climbable())
	assert_eq(boss.motion_tracks.size(), 1)
	var attacks: int = 0
	var kinds: Dictionary = {}
	for w: MotionWindowDef in boss.motion_tracks[0].windows:
		kinds[w.kind] = true
		if w.kind == MotionWindowDef.Kind.ATTACK:
			attacks += 1
	assert_eq(attacks, 3, "three attack windows")
	for kind: MotionWindowDef.Kind in [MotionWindowDef.Kind.VULNERABLE, MotionWindowDef.Kind.SHAKE_OFF, MotionWindowDef.Kind.DEVICE_REACHABLE]:
		assert_true(kinds.has(kind), "a %s window" % MotionWindowDef.Kind.keys()[kind])
	assert_eq(boss.lock_on_sockets.size(), 3)
	assert_eq(boss.parts.size(), 2)
	var rig: Node3D = MannequinFactory.colossus(PlaceholderBosses.COLOSSUS_HEIGHT)
	var zones: Array[ClimbZoneDef] = MannequinFactory.climb_zone_defs(rig)
	rig.free()
	assert_eq(boss.climb_zones.size(), zones.size())
	for i: int in zones.size():
		assert_eq(boss.climb_zones[i].zone_id, zones[i].zone_id)
		assert_eq(boss.climb_zones[i].bone, zones[i].bone)
		# S3.F3: fitted to the bone's box, with the climber outside it.
		assert_almost(boss.climb_zones[i].half_extents.x, zones[i].half_extents.x, 0.0001)
		assert_gt(boss.climb_zones[i].half_extents.z, zones[i].half_extents.z, "%s: the face is outside the limb" % zones[i].zone_id)
	var devices: Array[ArenaDeviceDef] = PlaceholderBosses.colossus_devices()
	var ballista: ArenaDeviceDef = null
	var sword: ArenaDeviceDef = null
	for d: ArenaDeviceDef in devices:
		if d.device_id == PlaceholderBosses.BALLISTA:
			ballista = d
		if d.device_id == PlaceholderBosses.SWORD:
			sword = d
	assert_not_null(ballista)
	assert_eq(ballista.kind, ArenaDeviceDef.Kind.MOUNTED_WEAPON)
	assert_not_null(sword)
	assert_true(sword.contestable)
	assert_true(sword.known_to_boss, "the colossus knows the sword")
	assert_eq(sword.effects[0].kind, DeviceEffectDef.Kind.START_PHASE)
	assert_eq(sword.effects[0].phase_index, 1)
	assert_empty(PlaceholderBosses.colossus_encounter().arena.validate())
	var window_device: StringName = &""
	for w: MotionWindowDef in boss.motion_tracks[0].windows:
		if w.kind == MotionWindowDef.Kind.DEVICE_REACHABLE:
			window_device = w.device_id
	assert_eq(window_device, sword.device_id, "the track brings the sword within reach")
	# Both parts can be hit: a capsule belongs to each.
	for part_id: String in boss.part_ids():
		var hit: bool = false
		for c: HurtCapsuleDef in boss.hurt_capsules:
			hit = hit or String(c.part_id) == part_id
		assert_true(hit, "a hurt capsule for %s" % part_id)


func test_the_crawler_drops_on_a_player_below_it() -> void:
	var boss: BossDefinition = PlaceholderBosses.crawler()
	var overhead: int = 0
	for e: BossMoveEntry in boss.phases[0].move_pool:
		if e.tags.has("vs_overhead"):
			overhead += 1
	assert_gt(float(overhead), 1.0, "a drop attack and a reach")
	var vault: Node3D = PlaceholderArenas.build(PlaceholderArenas.CRAWLER_VAULT)
	var path: Path3D = vault.get_node_or_null(PlaceholderArenas.CRAWL_PATH) as Path3D
	assert_not_null(path)
	var heights: Dictionary = {}
	for i: int in path.curve.point_count:
		heights[snappedf(path.curve.get_point_position(i).y, 0.01)] = true
	assert_gt(float(heights.size()), 2.0, "floor, wall and ceiling")
	assert_true(heights.has(PlaceholderArenas.VAULT_HEIGHT))
	vault.free()


# --- Readability -------------------------------------------------------------------------

func test_every_attack_has_a_readable_telegraph() -> void:
	for boss: BossDefinition in PlaceholderBosses.all_bosses():
		var actions: Array[ActionDefinition] = PlaceholderBosses.actions_of(boss)
		assert_gt(float(actions.size()), 4.0, "%s has moves" % boss.boss_id)
		for a: ActionDefinition in actions:
			var label: String = "%s %s" % [boss.boss_id, a.action_id]
			assert_not_null(a.telegraph, "%s has a telegraph" % label)
			if a.telegraph == null:
				continue
			assert_between(a.telegraph.static_hold, 0.0, 0.9, "%s static hold" % label)
			assert_gt(a.telegraph.forward_swing, 0.1199, "%s forward swing" % label)
			assert_lt(a.telegraph.lead_time, a.first_active_time() + 0.0001, "%s lead within the wind-up" % label)
			assert_lt(a.telegraph.static_hold + a.telegraph.forward_swing, a.telegraph.lead_time + 0.0001, "%s hold and swing fit the lead" % label)


func test_every_reachable_action_validates_with_a_unique_id() -> void:
	for boss: BossDefinition in PlaceholderBosses.all_bosses():
		var ids: PackedStringArray = PackedStringArray()
		for a: ActionDefinition in PlaceholderBosses.actions_of(boss):
			assert_empty(a.validate(), "%s %s" % [boss.boss_id, a.action_id])
			assert_false(ids.has(String(a.action_id)), "%s: id %s is used twice" % [boss.boss_id, a.action_id])
			ids.append(String(a.action_id))
			assert_true(a.has_active_windows(), "%s can hit" % a.action_id)


func test_branch_follow_ups_are_chained_from_markers_and_telegraphed() -> void:
	for boss: BossDefinition in PlaceholderBosses.all_bosses():
		for p: BossPhaseDefinition in boss.phases:
			for e: BossMoveEntry in p.move_pool:
				for rule: BranchRule in e.branches:
					assert_lt(float(rule.marker_index), float(e.action.branch_markers.size()), "%s has the marker %s uses" % [e.action.action_id, rule.marker_index])
					assert_not_null(rule.next_action.telegraph, "%s is a readable follow-up" % rule.next_action.action_id)


# --- Arena scenes -------------------------------------------------------------------------

func test_the_arena_scenes_exist_with_their_markers() -> void:
	var markers: PackedStringArray = PackedStringArray([ArenaStage.PLAYER_SPAWN, ArenaStage.BOSS_ANCHOR])
	for id: StringName in PlaceholderArenas.ids():
		assert_empty(ContentChecks.scene_problems(PlaceholderArenas.path_of(id), markers), String(id))


func test_the_committed_scenes_match_the_builder() -> void:
	# A stale scene means export_placeholders.gd was not run after a change.
	for id: StringName in PlaceholderArenas.ids():
		var built: Node3D = PlaceholderArenas.build(id)
		var loaded: Node = (load(PlaceholderArenas.path_of(id)) as PackedScene).instantiate()
		assert_eq(_outline(loaded), _outline(built), "%s is up to date" % id)
		built.free()
		loaded.free()


# Every node below `node` as "path:class:position" lines.
func _outline(node: Node) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	_collect(node, node, out)
	out.sort()
	return out


func _collect(root: Node, node: Node, out: PackedStringArray) -> void:
	for child: Node in node.get_children():
		var line: String = "%s:%s" % [root.get_path_to(child), child.get_class()]
		var spatial: Node3D = child as Node3D
		if spatial != null:
			line += ":%s" % str(spatial.position)
		out.append(line)
		_collect(root, child, out)


func test_the_encounters_name_arenas_and_devices_the_scenes_hold() -> void:
	for e: EncounterDefinition in PlaceholderBosses.all_encounters():
		assert_empty(ContentChecks.encounter_scene_problems(e), String(e.encounter_id))
	var field: Node3D = (load(PlaceholderArenas.path_of(PlaceholderArenas.COLOSSUS_PLAIN)) as PackedScene).instantiate()
	var placed: PackedStringArray = PackedStringArray()
	for child: Node in field.get_children():
		var device: ArenaDevice = child as ArenaDevice
		if device != null:
			placed.append(String(device.device_id))
	field.free()
	for d: ArenaDeviceDef in PlaceholderBosses.colossus_devices():
		assert_true(placed.has(String(d.device_id)), "the field has the %s node" % d.device_id)


func test_the_bosses_scene_checks_are_clean_and_catch_a_missing_scene() -> void:
	for boss: BossDefinition in PlaceholderBosses.all_bosses():
		assert_empty(ContentChecks.boss_scene_problems(boss), String(boss.boss_id))
	var giant: BossDefinition = PlaceholderBosses.giant()
	giant.phases[1].arena_transition.target_scene = "res://scenes/arenas/not_there.tscn"
	var problems: PackedStringArray = ContentChecks.boss_scene_problems(giant)
	assert_eq(problems.size(), 1)
	assert_true(problems[0].contains("does not exist"), problems[0])
	assert_true(problems[0].contains("phase 1"))


func test_the_scene_check_wants_a_node3d_root_and_the_markers() -> void:
	var path: String = "user://s310_not_3d.tscn"
	var packed: PackedScene = PackedScene.new()
	var plain: Node = Node.new()
	assert_eq(packed.pack(plain), OK)
	plain.free()
	assert_eq(ResourceSaver.save(packed, path), OK)
	var problems: PackedStringArray = ContentChecks.scene_problems(path, PackedStringArray([ArenaStage.PLAYER_SPAWN]))
	DirAccess.remove_absolute(path)
	assert_eq(problems.size(), 2, str(problems))
	assert_true(problems[0].contains("Node3D"))
	assert_true(problems[1].contains(ArenaStage.PLAYER_SPAWN))
	assert_not_empty(ContentChecks.scene_problems("res://nothing.tscn", PackedStringArray()))


# --- In a fight ------------------------------------------------------------------------------

func test_each_boss_fights_in_the_headless_simulation() -> void:
	for e: EncounterDefinition in PlaceholderBosses.all_encounters():
		started = []
		begin(e)
		run(30 * 60)
		var keys: Array[StringName] = fight.spawned_actors()
		assert_eq(keys.size(), e.actors.size(), "%s spawned everyone" % e.encounter_id)
		for key: StringName in keys:
			var own: Array[String] = []
			for line: String in started:
				if line.begins_with("%s:" % key):
					own.append(line)
			assert_gt(float(distinct(own)), 1.0, "%s: %s uses several moves" % [e.encounter_id, key])
		assert_lt(player.combatant.health.hp, player.combatant.health.max_hp, "%s: a passive player gets hurt" % e.encounter_id)
		assert_eq(fight.state, Encounter.State.FIGHT, "%s: nothing ended the fight" % e.encounter_id)


func test_the_duelist_moves_to_its_second_phase() -> void:
	begin(PlaceholderBosses.duelist_encounter())
	var c: Combatant = fight.fighter(&"boss").combatant
	run(5)
	assert_eq(fight.brain_of(&"boss").phase_index, 0)
	c.health.damage(c.health.max_hp * 0.55)
	run(300)
	assert_eq(fight.brain_of(&"boss").phase_index, 1)


func test_the_giant_asks_for_its_second_arena_and_enters_phase_two() -> void:
	begin(PlaceholderBosses.giant_encounter())
	var c: Combatant = fight.fighter(&"boss").combatant
	run(5)
	c.health.damage(c.health.max_hp * 0.35)
	run(60)
	assert_eq(preloads.size(), 1, "the preload is asked for below 70%")
	assert_eq(preloads[0].target_scene, PlaceholderArenas.path_of(PlaceholderArenas.GIANT_BELOW))
	c.health.damage(c.health.max_hp * 0.2)
	run(300)
	assert_eq(fight.brain_of(&"boss").phase_index, 1)


func test_a_fallen_sister_speeds_up_the_others() -> void:
	begin(PlaceholderBosses.trio_encounter())
	run(5)
	assert_false(fight.brain_of(&"sister_b").is_enraged)
	var c: Combatant = fight.fighter(&"sister_a").combatant
	c.health.damage(c.health.max_hp)
	run(5)
	assert_true(fight.brain_of(&"sister_b").is_enraged)
	assert_true(fight.brain_of(&"sister_c").is_enraged)
	assert_eq(fight.state, Encounter.State.FIGHT, "two sisters are left")


func test_drawing_the_sword_starts_the_colossus_second_phase() -> void:
	begin(PlaceholderBosses.colossus_encounter())
	run(5)
	assert_eq(fight.brain_of(&"boss").phase_index, 0)
	assert_true(fight.set_device_state(PlaceholderBosses.SWORD, &"drawn"))
	run(300)
	assert_eq(fight.brain_of(&"boss").phase_index, 1, "at full HP")


func test_the_colossus_track_can_be_played_by_its_brain() -> void:
	begin(PlaceholderBosses.colossus_encounter())
	run(5)
	var brain: BossBrain = fight.brain_of(&"boss")
	assert_true(brain.play_track(&"colossus_patrol"))
	var windows: Array[MotionWindowDef] = []
	brain.track_window.connect(func(w: MotionWindowDef, entered: bool) -> void:
		if entered:
			windows.append(w))
	run(20 * 60)
	var attacks: int = 0
	for w: MotionWindowDef in windows:
		if w.kind == MotionWindowDef.Kind.ATTACK:
			attacks += 1
	assert_eq(attacks, 3, "the three attack windows came up in one loop")
