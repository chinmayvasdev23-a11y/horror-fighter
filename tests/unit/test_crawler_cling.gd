extends TestCase
# The crawler on its path, headless parts (S3.F3e): a boss that clings to a
# wall or ceiling (SimFighter.clinging) picks only its vs_overhead moves and
# never walks; from the vault's ceiling its swipe reaches a standing player
# beneath it; its drop lets go so that the fall ends as the ring starts; and
# crawl_path is validated.

const TICK: float = 1.0 / 60.0
const RUN_SEED: int = 4242
const CEILING: float = PlaceholderArenas.VAULT_HEIGHT

var sim: CombatSimulation
var player: SimFighter
var fight: Encounter
var started: Array[StringName] = []


func before_each() -> void:
	started = []


# Hanging from the ceiling at `at`, its own up pointing down, heading +X.
static func hanging(at: Vector3) -> Transform3D:
	return Transform3D(SurfaceCrawler.align_basis(Vector3.DOWN, Vector3.RIGHT), at)


func begin(player_at: Vector3) -> SimFighter:
	sim = CombatSimulation.new()
	var stats: CombatantStats = PlaceholderMoves.player_stats()
	stats.max_hp = 100000.0
	player = SimFighter.new(&"player", 0, Combatant.new(&"player", stats, 0))
	player.hurt_defs = PlaceholderMoves.player_hurt_capsules()
	player.set_position(player_at)
	player.xform_prev = player.xform
	sim.add(player)
	fight = Encounter.new(PlaceholderBosses.crawler_encounter(), PlaceholderBosses.roster(), sim, ScalingConfig.new(), 0, RUN_SEED, 0)
	assert_empty(fight.start(player))
	fight.finish_intro()
	var boss: SimFighter = fight.fighter(&"boss")
	boss.xform = hanging(Vector3(0.0, CEILING, -6.0))
	boss.xform_prev = boss.xform
	boss.clinging = true
	boss.combatant.executor.started.connect(_on_started)
	return boss


func _on_started(action: ActionDefinition) -> void:
	started.append(action.action_id)


func run(ticks: int) -> void:
	for i: int in ticks:
		sim.step(TICK)
		fight.step(TICK)


func overhead_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for e: BossMoveEntry in PlaceholderBosses.crawler().phases[0].move_pool:
		if e.tags.has(MoveScorer.TAG_VS_OVERHEAD):
			out.append(e.action.action_id)
	return out


func test_a_clinging_crawler_makes_only_overhead_moves_and_never_walks() -> void:
	var allowed: Array[StringName] = overhead_ids()
	assert_eq(allowed.size(), 2, "the drop and the swipe")
	# The player stands under the ceiling, 2 m ahead of the crawler.
	var boss: SimFighter = begin(Vector3(2.0, 0.0, -6.0))
	var where: Transform3D = boss.xform
	run(10 * 60)
	assert_not_empty(started, "it attacks from the ceiling")
	for id: StringName in started:
		assert_has(allowed, id, "%s is an overhead move" % id)
	assert_vec_almost(boss.position(), where.origin, 0.0001, "the simulation never moved it")
	assert_vec_almost(boss.xform.basis.y, Vector3.DOWN, 0.0001, "nor turned it")


func test_a_clinging_crawler_waits_when_nothing_is_below_it() -> void:
	# Far across the vault: not overhead, so nothing to do up there.
	var boss: SimFighter = begin(Vector3(0.0, 0.0, 8.0))
	var where: Vector3 = boss.position()
	run(6 * 60)
	assert_empty(started, "no ground move from the ceiling")
	assert_vec_almost(boss.position(), where, 0.0001, "no chase")
	# Let go: back on the floor it fights as before.
	boss.clinging = false
	boss.xform = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -6.0))
	boss.xform_prev = boss.xform
	run(8 * 60)
	assert_not_empty(started, "on the floor it attacks again")
	assert_lt(boss.position().distance_to(where), 99.0)
	assert_gt(boss.position().z, -5.5, "and walks to the player")


# --- Reach and timing -----------------------------------------------------------

func duel(player_at: Vector3) -> SimFighter:
	sim = CombatSimulation.new()
	var pc: Combatant = Combatant.new(&"player", PlaceholderMoves.player_stats(), 0)
	pc.is_player = true
	player = SimFighter.new(&"player", 0, pc)
	player.hurt_defs = PlaceholderMoves.player_hurt_capsules()
	player.set_position(player_at)
	player.face(Vector3(-player_at.x, 0.0, -player_at.z))
	player.xform_prev = player.xform
	var def: BossDefinition = PlaceholderBosses.crawler()
	var crawler: SimFighter = SimFighter.new(&"crawler", 1, Combatant.new(&"crawler", def.stats, 1))
	crawler.hurt_defs = def.hurt_capsules
	crawler.clinging = true
	crawler.xform = hanging(Vector3(0.0, CEILING, 0.0))
	crawler.xform_prev = crawler.xform
	sim.add(player)
	sim.add(crawler)
	return crawler


func lands(attacker: SimFighter, action: ActionDefinition) -> bool:
	attacker.combatant.executor.start(action)
	for i: int in int(ceil((action.total_duration + 0.2) / TICK)):
		for r: HitResult in sim.step(TICK):
			if r.attacker_id == attacker.id and r.defender_id == &"player" and r.hp_damage > 0.0:
				return true
	return false


func action_of(id: StringName) -> ActionDefinition:
	for a: ActionDefinition in PlaceholderBosses.actions_of(PlaceholderBosses.crawler()):
		if a.action_id == id:
			return a
	return null


func test_from_the_ceiling_the_swipe_reaches_a_standing_player_beneath() -> void:
	var swipe: ActionDefinition = action_of(&"crawler_ceiling_swipe")
	assert_not_null(swipe)
	# Right under it, ahead along its heading, and off to one side.
	var spots: Array[Vector3] = [Vector3(0.3, 0.0, 0.0), Vector3(2.5, 0.0, 0.0), Vector3(4.5, 0.0, 0.0), Vector3(3.0, 0.0, 1.7), Vector3(3.0, 0.0, -1.7)]
	for spot: Vector3 in spots:
		var crawler: SimFighter = duel(spot)
		assert_true(BossBrain.is_overhead(crawler, spot), "the player at %s counts as overhead" % str(spot))
		assert_true(lands(crawler, swipe), "the swipe reaches a player at %s" % str(spot))
	# Behind it, out of its arc: the swipe misses.
	var behind: SimFighter = duel(Vector3(-3.0, 0.0, 0.0))
	assert_false(lands(behind, swipe), "a player behind it is safe")


static func floor_ray(from: Vector3, to: Vector3) -> Dictionary:
	if from.y >= 0.0 and to.y <= 0.0 and from.y != to.y:
		var t: float = from.y / (from.y - to.y)
		return {"position": from.lerp(to, t), "normal": Vector3.UP}
	return {}


func test_the_drop_lets_go_so_the_fall_from_the_ceiling_meets_the_ring() -> void:
	var drop: ActionDefinition = action_of(&"crawler_drop_slam")
	assert_eq(drop.effect_id, BossDefinition.EFFECT_LET_GO)
	var ring: float = drop.active_windows[0].start
	assert_between(drop.effect_time, 0.0, ring, "it lets go during the wind-up")
	var crawler: SurfaceCrawler = SurfaceCrawler.new()
	crawler.raycast = floor_ray
	crawler.place(Vector3(0.0, CEILING, 0.0), Vector3.DOWN, Vector3.RIGHT)
	assert_true(crawler.begin_drop())
	var t: float = drop.effect_time
	var steps: int = 0
	while crawler.state == SurfaceCrawler.State.DROPPING and steps < 600:
		crawler.step_drop(TICK)
		t += TICK
		steps += 1
	assert_eq(crawler.state, SurfaceCrawler.State.CRAWLING, "it landed")
	assert_almost(crawler.position.y, 0.0, 0.001, "on the floor")
	assert_almost(crawler.up.y, 1.0, 0.01, "upright")
	# Lands no later than the ring starts (one step of slack), and not long
	# before it, so the ring comes from where it landed.
	assert_between(t, ring - 0.1, ring + TICK + 0.0001, "landed at %.3f s, ring at %.3f s" % [t, ring])


func test_crawl_path_is_for_long_limbed_bodies_that_walk() -> void:
	assert_empty(PlaceholderBosses.crawler().validate())
	assert_eq(PlaceholderBosses.crawler().crawl_path, StringName(PlaceholderArenas.CRAWL_PATH))
	var giant: BossDefinition = PlaceholderBosses.giant()
	giant.crawl_path = &"CrawlPath"
	assert_not_empty(giant.validate(), "a giant does not crawl")
	var floating: BossDefinition = PlaceholderBosses.crawler()
	floating.hover_max = 1.0
	floating.hover_min = 0.5
	assert_not_empty(floating.validate(), "a crawler does not also float")


func test_on_a_wall_it_climbs_on_and_attacks_only_from_the_ceiling() -> void:
	# On the west wall 3 m up, facing up the wall, the player 3 m in front:
	# overhead in its own frame, but no drop or swipe from there.
	var boss: SimFighter = begin(Vector3(-7.0, 0.0, -6.0))
	boss.xform = Transform3D(SurfaceCrawler.align_basis(Vector3.RIGHT, Vector3.UP), Vector3(-10.0, 3.0, -6.0))
	boss.xform_prev = boss.xform
	assert_true(BossBrain.is_overhead(boss, player.position()), "the player is overhead in its own frame")
	run(4 * 60)
	assert_empty(started, "nothing from the wall")
	assert_vec_almost(boss.position(), Vector3(-10.0, 3.0, -6.0), 0.0001)
