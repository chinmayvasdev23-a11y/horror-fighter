extends TestCase
# The balance simulator (S3.11): the player bot, one headless fight and its
# report, the aggregate rows and the command-line helpers.

const TICK: float = 1.0 / 60.0

var _roster: Dictionary = {}


func before_each() -> void:
	_roster = PlaceholderBosses.roster()


# --- Helpers -----------------------------------------------------------------------

func fight_of(definition: EncounterDefinition, index: int = 0, seed_of_run: int = 1, seconds: float = 30.0) -> BalanceFight:
	var one: BalanceFight = BalanceFight.new(definition, _roster, index, seed_of_run)
	one.max_seconds = seconds
	return one


func stable(report: Dictionary) -> String:
	return JSON.stringify(report, "", true)


func fake_run(encounter: String, index: int, outcome: String, ttk: float, taken: float, partial: bool = false) -> Dictionary:
	var reasons: Array[String] = []
	if partial:
		reasons.append("the colossus is climbable")
	return {
		"encounter": encounter,
		"boss_index": index,
		"outcome": outcome,
		"time_to_kill": ttk,
		"seconds": ttk if ttk >= 0.0 else 240.0,
		"damage_taken_ratio": taken,
		"boss_hp_left_ratio": 0.0 if outcome == "victory" else 0.4,
		"specials": {"player_landed": 2, "boss_landed": 1},
		"meter": {"seconds_per_special": 20.0, "gained_per_minute": 90.0},
		"partial": partial,
		"partial_reasons": reasons,
	}


# --- The report ----------------------------------------------------------------------

func test_a_timed_out_fight_reports_every_field_and_survives_json() -> void:
	var report: Dictionary = fight_of(PlaceholderBosses.duelist_encounter(), 0, 1, 5.0).run()
	for key: String in ["schema", "encounter", "bosses", "boss_index", "rank", "seed", "outcome", "seconds", "time_to_kill", "player_hp_max", "damage_taken", "damage_taken_ratio", "healed", "heals_used", "damage_dealt", "boss_hp_max", "boss_hp_left_ratio", "specials", "meter", "hits", "hits_by_move", "phases", "parts_broken", "partial", "partial_reasons", "devices_ignored"]:
		assert_true(report.has(key), "the report has %s" % key)
	assert_eq(report["outcome"], "timeout")
	assert_eq(report["time_to_kill"], -1.0, "no kill, no time to kill")
	assert_between(float(report["seconds"]), 4.9, 5.1, "it ran the seconds it was given")
	var parsed: Variant = JSON.parse_string(JSON.stringify(report))
	assert_true(parsed is Dictionary, "the report is JSON")
	for side: String in ["player", "boss"]:
		var hits: Dictionary = report["hits"]
		assert_true(hits.has(side), "hits for %s" % side)


func test_the_bot_beats_the_duelist_and_the_report_adds_up() -> void:
	var report: Dictionary = fight_of(PlaceholderBosses.duelist_encounter(), 0, 1, 120.0).run()
	assert_eq(report["outcome"], "victory")
	assert_gt(float(report["time_to_kill"]), 5.0, "a fight, not a one-shot")
	assert_lt(float(report["time_to_kill"]), 120.0)
	assert_almost(float(report["damage_dealt"]), float(report["boss_hp_max"]), 0.01, "the boss lost all its HP")
	assert_almost(float(report["boss_hp_left_ratio"]), 0.0, 0.0001)
	var hits: Dictionary = report["hits"]
	var mine: Dictionary = hits["player"]
	assert_gt(float(int(mine["landed"])), 5.0, "the bot landed hits")
	assert_false(bool(report["partial"]), "the duelist is played as designed")
	var phases: Array = report["phases"]
	assert_not_empty(phases, "the second phase began")


func test_the_same_seed_plays_the_same_fight() -> void:
	var first: Dictionary = fight_of(PlaceholderBosses.crawler_encounter(), 6, 4, 25.0).run()
	var second: Dictionary = fight_of(PlaceholderBosses.crawler_encounter(), 6, 4, 25.0).run()
	assert_eq(stable(first), stable(second))


func test_a_different_seed_can_play_another_fight() -> void:
	var one: Dictionary = fight_of(PlaceholderBosses.duelist_encounter(), 0, 1, 40.0).run()
	var other: Dictionary = fight_of(PlaceholderBosses.duelist_encounter(), 0, 2, 40.0).run()
	assert_ne(stable(one), stable(other), "the boss and the bot roll differently")


func test_the_player_grows_with_the_boss_index() -> void:
	var early: Dictionary = fight_of(PlaceholderBosses.duelist_encounter(), 0, 1, 2.0).run()
	var late: Dictionary = fight_of(PlaceholderBosses.duelist_encounter(), 20, 1, 2.0).run()
	var cfg: ScalingConfig = ScalingConfig.new()
	assert_almost(float(early["player_hp_max"]), 100.0, 0.01)
	assert_almost(float(late["player_hp_max"]), 100.0 * (1.0 + cfg.player_hp_per_boss * 20.0), 0.01, "max HP follows D-10")
	assert_almost(float(late["boss_hp_max"]) / float(early["boss_hp_max"]), 1.0 + cfg.boss_hp_per_boss * 20.0, 0.001, "the boss follows D-10")


func test_a_climbable_boss_is_flagged_partial() -> void:
	var colossus: Dictionary = fight_of(PlaceholderBosses.colossus_encounter(), 0, 1, 3.0).run()
	assert_true(bool(colossus["partial"]))
	var reasons: Array = colossus["partial_reasons"]
	assert_eq(reasons.size(), 1)
	assert_true(str(reasons[0]).contains("climb"), "the reason says why")
	assert_gt(float(int(colossus["devices_ignored"])), 0.0, "its ballista and sword are counted")
	var duelist: Dictionary = fight_of(PlaceholderBosses.duelist_encounter(), 0, 1, 3.0).run()
	assert_false(bool(duelist["partial"]))
	assert_eq(int(duelist["devices_ignored"]), 0)


func test_a_trio_fight_counts_all_three_sisters() -> void:
	var report: Dictionary = fight_of(PlaceholderBosses.trio_encounter(), 0, 1, 3.0).run()
	var one: BossDefinition = _roster[PlaceholderBosses.SISTER]
	assert_almost(float(report["boss_hp_max"]), one.stats.max_hp * 3.0, 0.01, "the three bars add up")


func test_the_meter_cadence_and_a_landed_special_are_reported() -> void:
	var one: BalanceFight = fight_of(PlaceholderBosses.duelist_encounter(), 0, 1, 60.0)
	one.start()
	one.player.combatant.meter.add_flat(100.0)
	for i: int in 60 * 25:
		one.step()
		if one.fight.is_over():
			break
	var report: Dictionary = one.finish()
	var specials: Dictionary = report["specials"]
	var meter: Dictionary = report["meter"]
	assert_gt(float(int(specials["player_landed"]) + int(specials["clashes"]) + int(specials["player_bursts"])), 0.0, "the bot used its full meter")
	assert_gt(float(meter["gained_total"]), 0.0, "the meter filled from hits")
	assert_gt(float(meter["gained_per_minute"]), 0.0)
	assert_eq(float(meter["special_cost"]), 100.0)


# --- The bot -----------------------------------------------------------------------

func test_the_bot_never_climbs_jumps_or_works_devices() -> void:
	var one: BalanceFight = fight_of(PlaceholderBosses.colossus_encounter(), 0, 1, 20.0)
	one.start()
	var presses: int = 0
	for i: int in 60 * 20:
		one.step()
		var intent: PlayerIntent = one.bot.brain.intent
		# step() has already run the brain, which clears presses; read what
		# the brain handed on instead.
		if one.bot.brain.device.press or one.bot.brain.climb.grab or one.bot.brain.climb.jump or one.bot.brain.device.using != &"":
			presses += 1
		assert_false(intent.is_held(InputActions.INTERACT), "never holds interact")
	one.finish()
	assert_eq(presses, 0, "no device, grab or jump in 20 s")


func test_defending_beats_standing_still() -> void:
	var careful: BalanceFight = fight_of(PlaceholderBosses.duelist_encounter(), 0, 3, 25.0)
	careful.bot_settings = {"mistake_chance": 0.0}
	var careless: BalanceFight = fight_of(PlaceholderBosses.duelist_encounter(), 0, 3, 25.0)
	careless.bot_settings = {"mistake_chance": 1.0}
	var good: Dictionary = careful.run()
	var bad: Dictionary = careless.run()
	assert_lt(float(good["damage_taken"]), float(bad["damage_taken"]), "a bot that answers attacks gets hurt less")
	var hits: Dictionary = good["hits"]
	var boss_hits: Dictionary = hits["boss"]
	assert_gt(float(int(boss_hits["evaded"]) + int(boss_hits["deflected"]) + int(boss_hits["guarded"])), 0.0, "it dodged or deflected something")


# S3.F3c: hugging a giant's feet no longer wins untouched. Before, each light
# stunned the giant before its first active frame and the bot stood inside its
# legs (a 0.4 m body), so no giant move ever reached it.
func test_the_giant_hurts_a_bot_at_its_feet() -> void:
	var one: BalanceFight = fight_of(PlaceholderBosses.giant_encounter(), 0, 1, 40.0)
	var report: Dictionary = one.run()
	var taken: float = report["damage_taken"]
	assert_gt(taken, 0.0, "the bot took damage")
	var boss_hits: Dictionary = report["hits"]["boss"]
	var contact: int = int(boss_hits["landed"]) + int(boss_hits["deflected"]) + int(boss_hits["evaded"]) + int(boss_hits["guarded"])
	assert_gt(float(contact), 2.0, "the giant's moves reach the bot")


func test_the_bot_heals_when_low() -> void:
	var one: BalanceFight = fight_of(PlaceholderBosses.duelist_encounter(), 0, 1, 20.0)
	one.start()
	one.player.combatant.health.damage(70.0)
	for i: int in 60 * 8:
		one.step()
	var report: Dictionary = one.finish()
	assert_gt(float(int(report["heals_used"])), 0.0, "it drank a heal")
	assert_gt(float(report["healed"]), 0.0)


func test_reach_of_reads_the_sweeps() -> void:
	var slam: ActionDefinition = PlaceholderMoves.dummy_slam()
	var thrust: ActionDefinition = PlaceholderMoves.dummy_thrust()
	assert_gt(PlayerBot.reach_of(slam), 1.5)
	assert_gt(PlayerBot.reach_of(thrust), 1.5)
	var none: ActionDefinition = ActionDefinition.new()
	assert_almost(PlayerBot.reach_of(none), 1.0, 0.0001, "no sweeps: only the margin")


func test_gap_is_taken_to_the_hurt_capsules() -> void:
	var target: SimFighter = SimFighter.new(&"dummy", 1)
	target.hurt_defs = PlaceholderMoves.dummy_hurt_capsules()
	target.set_position(Vector3(0.0, 0.0, -4.0))
	var me: SimFighter = SimFighter.new(&"player", 0)
	var gap: float = PlayerBot.gap_to(me, target)
	assert_gt(gap, 2.0)
	assert_lt(gap, 4.0, "less than the distance between the roots")
	me.set_position(Vector3(0.0, 0.0, -3.9))
	assert_lt(PlayerBot.gap_to(me, target), 0.5, "against the dummy")


# --- Rows and options --------------------------------------------------------------

func test_rows_average_the_seeds_of_a_boss_and_index() -> void:
	var runs: Array = [
		fake_run("a", 0, "victory", 30.0, 0.2),
		fake_run("a", 0, "victory", 50.0, 0.4),
		fake_run("a", 0, "defeat", -1.0, 1.0),
		fake_run("a", 8, "victory", 60.0, 0.5),
		fake_run("b", 0, "timeout", -1.0, 0.1, true),
	]
	var rows: Array[Dictionary] = BalanceReport.aggregate(runs)
	assert_eq(rows.size(), 3, "a, 0; a, 8; b, 0 in order of appearance")
	assert_eq(rows[0]["encounter"], "a")
	assert_eq(int(rows[0]["boss_index"]), 0)
	assert_eq(int(rows[0]["fights"]), 3)
	assert_eq(int(rows[0]["wins"]), 2)
	assert_eq(int(rows[0]["losses"]), 1)
	assert_almost(float(rows[0]["win_rate"]), 0.667, 0.001)
	assert_almost(float(rows[0]["time_to_kill_mean"]), 40.0, 0.001, "wins only")
	assert_almost(float(rows[0]["time_to_kill_min"]), 30.0, 0.001)
	assert_almost(float(rows[0]["time_to_kill_max"]), 50.0, 0.001)
	assert_almost(float(rows[0]["damage_taken_ratio_mean"]), 0.533, 0.001)
	assert_false(bool(rows[0]["partial"]))
	assert_eq(int(rows[1]["boss_index"]), 8)
	assert_eq(int(rows[2]["timeouts"]), 1)
	assert_eq(float(rows[2]["time_to_kill_mean"]), -1.0, "nobody won")
	assert_true(bool(rows[2]["partial"]))


func test_the_table_has_a_line_per_row_and_marks_partial_ones() -> void:
	var rows: Array[Dictionary] = BalanceReport.aggregate([fake_run("a", 0, "victory", 30.0, 0.2), fake_run("b", 0, "victory", 40.0, 0.3, true)])
	var lines: PackedStringArray = BalanceReport.table(rows).split("\n")
	assert_eq(lines.size(), 4, "header, two rows, the note on partial rows")
	assert_true(lines[0].contains("encounter"))
	assert_false(lines[1].contains("*"))
	assert_true(lines[2].contains("*"))
	assert_true(lines[3].contains("partial"))


func test_options_and_names_parse() -> void:
	var options: Dictionary = BalanceSuite.parse_options(PackedStringArray(["--bosses=duelist,giant", "--seeds=2", "--verbose", "ignored"]))
	assert_eq(options["bosses"], "duelist,giant")
	assert_eq(options["seeds"], "2")
	assert_eq(options["verbose"], "true")
	assert_false(options.has("ignored"))
	var listed: Array[int] = BalanceSuite.parse_ints("0, 8,16", BalanceSuite.default_indices())
	assert_eq(listed.size(), 3)
	assert_eq(listed[1], 8)
	assert_eq(listed[2], 16)
	assert_eq(BalanceSuite.parse_ints("", BalanceSuite.default_indices()).size(), 5, "the defaults")
	var errors: PackedStringArray = PackedStringArray()
	assert_eq(BalanceSuite.pick_encounters("", errors).size(), 5, "all five by default")
	var picked: Array[EncounterDefinition] = BalanceSuite.pick_encounters("crawler,placeholder_trio_fight", errors)
	assert_empty(errors)
	assert_eq(picked.size(), 2)
	assert_eq(picked[0].encounter_id, &"placeholder_crawler_fight")
	assert_eq(picked[1].encounter_id, &"placeholder_trio_fight")
	BalanceSuite.pick_encounters("duelist,nobody", errors)
	assert_eq(errors.size(), 1, "an unknown name is an error")


func test_the_suite_runs_every_boss_index_and_seed() -> void:
	var encounters: Array[EncounterDefinition] = [PlaceholderBosses.duelist_encounter(), PlaceholderBosses.crawler_encounter()]
	var indices: Array[int] = [0, 12]
	var runs: Array[Dictionary] = BalanceSuite.simulate(encounters, indices, 2, 10, 2.0)
	assert_eq(runs.size(), 8)
	assert_eq(int(runs[0]["seed"]), 10)
	assert_eq(int(runs[1]["seed"]), 11)
	assert_eq(int(runs[2]["boss_index"]), 12)
	assert_eq(runs[4]["encounter"], "placeholder_crawler_fight")
	assert_eq(BalanceReport.aggregate(runs).size(), 4)
