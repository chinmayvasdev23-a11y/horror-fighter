extends TestCase
# Boss speeds and hover from data (S3.F3b): BossDefinition carries walk,
# strafe and hover speeds and the hover band, the brain takes them from it,
# the placeholder sisters rise into their band in a headless encounter and
# stay in it, and at either edge of the band their sweeps still reach a
# standing player and the player's light and heavy still reach them.

const TICK: float = 1.0 / 60.0
const RUN_SEED: int = 777

var sim: CombatSimulation
var player: SimFighter
var fight: Encounter


# --- Data ----------------------------------------------------------------------

func test_the_brain_takes_its_speeds_and_band_from_the_definition() -> void:
	for boss: BossDefinition in PlaceholderBosses.all_bosses():
		var brain: BossBrain = BossBrain.new(boss, DeterministicRng.new(1))
		assert_almost(brain.walk_speed, boss.walk_speed, 0.0001, "%s walk" % boss.boss_id)
		assert_almost(brain.strafe_speed, boss.strafe_speed, 0.0001, "%s strafe" % boss.boss_id)
		assert_almost(brain.hover_speed, boss.hover_speed, 0.0001, "%s hover speed" % boss.boss_id)
		assert_almost(brain.hover_min, boss.hover_min, 0.0001, "%s hover min" % boss.boss_id)
		assert_almost(brain.hover_max, boss.hover_max, 0.0001, "%s hover max" % boss.boss_id)
	var odd: BossDefinition = BossDefinition.new()
	odd.walk_speed = 3.3
	odd.strafe_speed = 0.7
	var b: BossBrain = BossBrain.new(odd, DeterministicRng.new(1))
	assert_almost(b.walk_speed, 3.3)
	assert_almost(b.strafe_speed, 0.7)


func test_a_boss_walks_at_its_own_speed_in_a_fight() -> void:
	# Far from the player, each boss closes in at its definition's walk speed
	# (or circles at its strafe speed): the fastest planar velocity the brain
	# sets is the faster of the two.
	for e: EncounterDefinition in [PlaceholderBosses.duelist_encounter(), PlaceholderBosses.giant_encounter(), PlaceholderBosses.crawler_encounter()]:
		begin(e, Vector3(0.0, 0.0, 22.0))
		var key: StringName = fight.spawned_actors()[0]
		var boss: BossDefinition = PlaceholderBosses.roster()[fight.brain_of(key).definition.boss_id]
		var f: SimFighter = fight.fighter(key)
		var fastest: float = 0.0
		for i: int in 4 * 60:
			run(1)
			if not f.combatant.executor.is_running():
				fastest = maxf(fastest, Vector2(f.velocity.x, f.velocity.z).length())
		assert_almost(fastest, maxf(boss.walk_speed, boss.strafe_speed), 0.02, "%s moves at its own speed" % boss.boss_id)


func test_only_the_sisters_float_and_the_speeds_differ_by_boss() -> void:
	var walks: Array[float] = []
	for boss: BossDefinition in PlaceholderBosses.all_bosses():
		var floats: bool = boss.hover_max > 0.0
		assert_eq(floats, boss.body_type == BossDefinition.BodyType.FLOATING_ROBED, "%s floats only if robed" % boss.boss_id)
		if not walks.has(boss.walk_speed):
			walks.append(boss.walk_speed)
	assert_gt(float(walks.size()), 3.0, "each boss walks at its own pace")
	var sister: BossDefinition = PlaceholderBosses.sister()
	assert_gt(sister.hover_min, 0.0)
	assert_gt(sister.hover_max, sister.hover_min)


func test_validate_checks_speeds_and_the_band() -> void:
	var boss: BossDefinition = PlaceholderBosses.sister()
	assert_empty(boss.validate())
	boss.walk_speed = 0.0
	assert_has(" ".join(boss.validate()), "walk_speed")
	boss = PlaceholderBosses.sister()
	boss.hover_speed = -1.0
	assert_has(" ".join(boss.validate()), "hover_speed")
	boss = PlaceholderBosses.sister()
	boss.hover_min = 1.0
	boss.hover_max = 0.5
	assert_has(" ".join(boss.validate()), "hover_max")
	boss = PlaceholderBosses.sister()
	boss.hover_max = 4.0
	assert_has(" ".join(boss.validate()), "out of the player's reach")
	boss = PlaceholderBosses.sister()
	boss.hover_min = -0.2
	assert_has(" ".join(boss.validate()), "hover_min")


# --- Hover in a fight ----------------------------------------------------------

func begin(definition: EncounterDefinition, at: Vector3 = Vector3(0.0, 0.0, 3.0)) -> void:
	sim = CombatSimulation.new()
	var stats: CombatantStats = PlaceholderMoves.player_stats()
	stats.max_hp = 100000.0
	player = SimFighter.new(&"player", 0, Combatant.new(&"player", stats, 0))
	player.hurt_defs = PlaceholderMoves.player_hurt_capsules()
	player.set_position(at)
	player.xform_prev = player.xform
	sim.add(player)
	fight = Encounter.new(definition, PlaceholderBosses.roster(), sim, ScalingConfig.new(), 0, RUN_SEED, 0)
	assert_empty(fight.start(player))
	fight.finish_intro()


func run(ticks: int) -> void:
	for i: int in ticks:
		sim.step(TICK)
		fight.step(TICK)


func test_the_sisters_rise_into_their_band_and_keep_it() -> void:
	begin(PlaceholderBosses.trio_encounter())
	var keys: Array[StringName] = [&"sister_a", &"sister_b", &"sister_c"]
	var lo: float = PlaceholderBosses.SISTER_HOVER_MIN - BossBrain.HOVER_SLACK - 0.02
	var hi: float = PlaceholderBosses.SISTER_HOVER_MAX + BossBrain.HOVER_SLACK + 0.02
	run(60)
	for key: StringName in keys:
		var f: SimFighter = fight.fighter(key)
		assert_true(f.hovering, "%s floats" % key)
		assert_between(f.position().y, lo, hi, "%s rose into the band within a second" % key)
	# Twenty seconds of fighting (moves, lunges, staggers from nothing): each
	# sister stays in the band and attacks.
	var lowest: float = 99.0
	var highest: float = -99.0
	for i: int in 20 * 60:
		run(1)
		for key: StringName in keys:
			var y: float = fight.fighter(key).position().y
			lowest = minf(lowest, y)
			highest = maxf(highest, y)
	assert_gt(lowest, lo, "never sank below the band")
	assert_lt(highest, hi, "never drifted above the band")
	assert_lt(player.combatant.health.hp, player.combatant.health.max_hp, "the floating sisters still hurt a standing player")


func test_a_sister_pushed_out_of_her_band_returns_to_it() -> void:
	begin(PlaceholderBosses.trio_encounter())
	run(90)
	var f: SimFighter = fight.fighter(&"sister_b")
	var brain: BossBrain = fight.brain_of(&"sister_b")
	f.set_position(Vector3(f.position().x, 1.6, f.position().z))
	f.xform_prev = f.xform
	assert_false(brain.in_hover_band(f))
	run(5 * 60)
	assert_true(brain.in_hover_band(f), "back in the band at %.2f m" % f.position().y)


# --- Reach at the edges of the band ---------------------------------------------

# A standing player at the origin facing -Z and a sister `gap` metres in
# front, floating `height` above the floor and facing the player.
func duel(height: float, gap: float) -> SimFighter:
	sim = CombatSimulation.new()
	var pc: Combatant = Combatant.new(&"player", PlaceholderMoves.player_stats(), 0)
	pc.is_player = true
	player = SimFighter.new(&"player", 0, pc)
	player.hurt_defs = PlaceholderMoves.player_hurt_capsules()
	player.face(Vector3(0.0, 0.0, -1.0))
	player.xform_prev = player.xform
	var boss: BossDefinition = PlaceholderBosses.sister()
	var sister: SimFighter = SimFighter.new(&"sister", 1, Combatant.new(&"sister", boss.stats, 1))
	sister.hurt_defs = boss.hurt_capsules
	sister.hovering = true
	sister.set_position(Vector3(0.0, height, -gap))
	sister.face(Vector3(0.0, 0.0, 1.0))
	sister.xform_prev = sister.xform
	sim.add(player)
	sim.add(sister)
	return sister


func lands(attacker: SimFighter, action: ActionDefinition, defender_id: StringName) -> bool:
	attacker.combatant.executor.start(action)
	for i: int in int(ceil((action.total_duration + 0.2) / TICK)):
		for r: HitResult in sim.step(TICK):
			if r.attacker_id == attacker.id and r.defender_id == defender_id and r.hp_damage > 0.0:
				return true
	return false


func test_at_both_edges_of_the_band_the_sisters_attacks_reach_a_standing_player() -> void:
	var pool: Array[BossMoveEntry] = PlaceholderBosses.sister().phases[0].move_pool
	assert_eq(pool.size(), 5)
	for height: float in [PlaceholderBosses.SISTER_HOVER_MIN, PlaceholderBosses.SISTER_HOVER_MAX]:
		for entry: BossMoveEntry in pool:
			var gap: float = maxf(entry.min_distance, 1.5)
			var sister: SimFighter = duel(height, gap)
			assert_true(lands(sister, entry.action, &"player"), "%s at %.1f m up, %.1f m away" % [entry.action.action_id, height, gap])


func test_at_both_edges_of_the_band_the_players_light_and_heavy_reach_a_sister() -> void:
	var light: ActionDefinition = PlaceholderMoves.player_light(0)
	var heavy: ActionDefinition = PlaceholderMoves.player_heavy()
	for height: float in [PlaceholderBosses.SISTER_HOVER_MIN, PlaceholderBosses.SISTER_HOVER_MAX]:
		duel(height, 1.6)
		assert_true(lands(player, light, &"sister"), "light at %.1f m up" % height)
		duel(height, 1.6)
		assert_true(lands(player, heavy, &"sister"), "heavy at %.1f m up" % height)
