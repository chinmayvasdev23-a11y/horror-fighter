extends TestCase
# S3.F3: a boss with an idle track walks it whenever it is free, resumes it
# where it stopped, and its track armour keeps a player's hits from
# staggering it off the walk.

const TICK: float = 1.0 / 60.0
const RUN_SEED: int = 4242

var sim: CombatSimulation
var player: SimFighter
var fight: Encounter


func begin() -> void:
	sim = CombatSimulation.new()
	var stats: CombatantStats = PlaceholderMoves.player_stats()
	stats.max_hp = 100000.0
	player = SimFighter.new(&"player", 0, Combatant.new(&"player", stats, 0))
	player.hurt_defs = PlaceholderMoves.player_hurt_capsules()
	player.set_position(Vector3(0.0, 0.0, 3.0))
	player.xform_prev = player.xform
	sim.add(player)
	fight = Encounter.new(PlaceholderBosses.colossus_encounter(), PlaceholderBosses.roster(), sim, ScalingConfig.new(), 0, RUN_SEED, 0)
	assert_empty(fight.start(player))
	fight.finish_intro()


func run(ticks: int) -> void:
	for i: int in ticks:
		sim.step(TICK)
		fight.step(TICK)


func boss() -> SimFighter:
	return fight.fighter(&"boss")


func brain() -> BossBrain:
	return fight.brain_of(&"boss")


func test_the_colossus_names_its_patrol_as_idle_track() -> void:
	var colossus: BossDefinition = PlaceholderBosses.colossus()
	assert_eq(colossus.idle_track, &"colossus_patrol")
	assert_empty(colossus.validate())
	assert_true(EncounterPresenter.walks_a_path(colossus), "its body follows the path")
	assert_false(EncounterPresenter.walks_a_path(PlaceholderBosses.duelist()))


func test_an_unknown_idle_track_is_an_error() -> void:
	var colossus: BossDefinition = PlaceholderBosses.colossus()
	colossus.idle_track = &"nowhere"
	var errors: PackedStringArray = colossus.validate()
	assert_true(" ".join(errors).contains("idle_track"), "validate() names it")


func test_armor_windows_are_in_track_time_and_validated() -> void:
	var track: MotionTrackDef = MotionTrackDef.new()
	track.track_id = &"t"
	track.length = 4.0
	track.loop = true
	var a: ArmorWindow = ArmorWindow.new()
	a.start = 1.0
	a.end = 2.0
	var list: Array[ArmorWindow] = [a]
	track.armor_windows = list
	assert_empty(track.validate())
	assert_eq(track.armor_at(1.5), a)
	assert_eq(track.armor_at(5.5), a, "wrapped on a loop")
	assert_null(track.armor_at(2.5))
	a.end = 5.0
	assert_not_empty(track.validate(), "a window past the track's end")


func test_the_colossus_walks_its_patrol_from_the_start() -> void:
	begin()
	var start: Vector3 = boss().position()
	run(2)
	assert_eq(brain().state, BossBrain.State.TRACK, "it walks at once")
	run(4 * 60)
	var moved: float = boss().position().distance_to(start)
	assert_gt(moved, 2.0, "it walked along its path")
	var expected: Vector3 = brain().track_player.root_transform().origin
	assert_almost(boss().position().distance_to(expected), 0.0, 0.01, "placed by the track")


func test_the_loop_closes_without_a_jump() -> void:
	var track: MotionTrackDef = PlaceholderBosses.colossus().motion_tracks[0]
	var path: Curve3D = track.root_path
	assert_almost(path.get_point_position(0).distance_to(path.get_point_position(path.point_count - 1)), 0.0, 0.001)


func test_a_light_hit_does_not_stop_the_walk() -> void:
	begin()
	run(2 * 60)
	var c: Combatant = boss().combatant
	assert_not_null(c.track_armor, "armour while walking")
	var light: ActionDefinition = PlaceholderMoves.player_moveset().light_chain[0]
	assert_true(player.combatant.start_action(light))
	var hit: HitContact = HitContact.new()
	hit.attacker_id = player.id
	hit.target_id = boss().id
	hit.region = boss().hurt_defs[0]
	hit.direction = Vector3(0, 0, -1)
	var r: HitResult = DamageResolver.resolve(player.combatant, c, light, hit)
	assert_eq(r.outcome, HitResult.Outcome.ARMORED)
	assert_gt(r.hp_damage, 0.0, "it still hurts")
	assert_eq(c.stun_remaining, 0.0, "no hitstun")
	run(2)
	assert_eq(brain().state, BossBrain.State.TRACK, "still walking")


func test_a_stagger_stops_the_walk_and_it_resumes_where_it_stopped() -> void:
	begin()
	run(3 * 60)
	var stopped_at: float = brain().track_player.time
	boss().combatant.begin_stun(0.5)
	run(2)
	assert_ne(brain().state, BossBrain.State.TRACK, "the stagger took it off the track")
	var held: Vector3 = boss().position()
	run(20)
	assert_almost(boss().position().distance_to(held), 0.0, 0.01, "it stands while staggered")
	run(40)
	assert_eq(brain().state, BossBrain.State.TRACK, "walking again")
	# 62 ticks since the stop, 0.5 s of them staggered: about 0.53 s walked.
	assert_between(brain().track_player.time, stopped_at + 0.3, stopped_at + 0.6, "on from where it stopped, not from the start")
	assert_true(brain().stack.is_empty(), "no brain plan left over")


# S3.F3 review: an ARMORED hit never confirms a special (SpecialRunner), so
# the patrol's armour lets the special opener through.
func test_a_special_opener_gets_through_the_track_armour() -> void:
	begin()
	run(2 * 60)
	var c: Combatant = boss().combatant
	assert_not_null(c.track_armor, "armour while walking")
	var opener: ActionDefinition = PlaceholderMoves.player_special().opener
	var hit: HitContact = HitContact.new()
	hit.attacker_id = player.id
	hit.target_id = boss().id
	hit.region = boss().hurt_defs[0]
	hit.direction = Vector3(0, 0, -1)
	var r: HitResult = DamageResolver.resolve(player.combatant, c, opener, hit)
	assert_true(r.outcome == HitResult.Outcome.HIT or r.outcome == HitResult.Outcome.POSTURE_BROKEN, "a hit a special can confirm on, not ARMORED")


# S3.F3 review: the armour ends with the track, so a posture break is a full
# opening (hits are not ARMORED while it is broken).
func test_a_posture_break_ends_the_track_armour() -> void:
	begin()
	run(2 * 60)
	var c: Combatant = boss().combatant
	assert_not_null(c.track_armor)
	c.posture.add(100000.0)
	run(2)
	assert_eq(brain().state, BossBrain.State.POSTURE_BROKEN)
	assert_null(c.track_armor, "no armour while broken")
