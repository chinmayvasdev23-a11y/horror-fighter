extends TestCase
# The fight log of the bot playtests (S3.16): its JSON report on a short fight,
# the key moments it raises for the capture frames, and the rule breaks it
# finds in what actually played (no telegraph, a short swing, an actor stuck).

const TICK: float = 1.0 / 60.0

var _roster: Dictionary = {}
var _events: Array[String] = []


func before_each() -> void:
	_roster = PlaceholderBosses.roster()
	_events = []


# --- Helpers -----------------------------------------------------------------------

# A fight of the bodiless balance simulator with a log on it, played for
# `seconds` of game time (or until it ends).
func play(definition: EncounterDefinition, seconds: float, setup: Callable = Callable()) -> FightLog:
	var one: BalanceFight = BalanceFight.new(definition, _roster, 0, 1)
	one.start()
	var logged: FightLog = FightLog.new(one.sim, one.fight, one.runner, BalanceFight.PLAYER_ID)
	logged.event_raised.connect(_on_event)
	if setup.is_valid():
		setup.call(one)
	for i: int in int(seconds / TICK):
		one.step()
		logged.step(TICK)
		if one.fight.is_over():
			break
	one.finish()
	return logged


func _on_event(kind: StringName, _label: String) -> void:
	_events.append(String(kind))


func kinds_of(report: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var rows: Array = report["rule_breaks"]
	for row: Dictionary in rows:
		out.append(str(row["kind"]))
	return out


# --- The report --------------------------------------------------------------------

func test_a_short_fight_reports_every_field_and_survives_json() -> void:
	var logged: FightLog = play(PlaceholderBosses.duelist_encounter(), 8.0)
	var report: Dictionary = logged.report({"frames": 3})
	for key: String in ["schema", "boss_id", "encounter", "outcome", "seconds", "fight_seconds", "time_to_kill", "player_hp_max", "damage_taken", "damage_taken_ratio", "healed", "damage_dealt", "boss_hp_max", "boss_hp_left_ratio", "specials", "phases", "hits", "hits_by_move", "player_hits_by_move", "parts_broken", "rule_breaks", "events", "frames"]:
		assert_true(report.has(key), "the report has %s" % key)
	assert_eq(int(report["schema"]), FightLog.SCHEMA_VERSION)
	assert_eq(report["boss_id"], String(PlaceholderBosses.DUELIST))
	assert_eq(report["outcome"], "timeout", "eight seconds do not finish the duelist")
	assert_eq(float(report["time_to_kill"]), -1.0)
	assert_between(float(report["seconds"]), 7.9, 8.1, "it logged the game time played")
	assert_eq(int(report["frames"]), 3, "the caller's extra fields are merged in")
	assert_almost(float(report["player_hp_max"]), 100.0, 0.01)
	assert_gt(float(report["damage_dealt"]), 0.0, "the bot hurt the duelist")
	var parsed: Variant = JSON.parse_string(JSON.stringify(report))
	assert_true(parsed is Dictionary, "the report is JSON")
	var parsed_report: Dictionary = parsed
	assert_eq(int(parsed_report["schema"]), FightLog.SCHEMA_VERSION)
	var hits: Dictionary = report["hits"]
	assert_true(hits.has("player") and hits.has("boss"), "hits for both sides")
	var mine: Dictionary = hits["player"]
	assert_gt(float(int(mine["landed"])), 0.0, "the bot landed hits")
	var moves: Dictionary = report["player_hits_by_move"]
	assert_not_empty(moves, "the bot's hits are counted by move")


func test_a_won_fight_has_a_time_to_kill_and_a_death_event() -> void:
	var logged: FightLog = play(PlaceholderBosses.duelist_encounter(), 120.0)
	var report: Dictionary = logged.report()
	assert_eq(report["outcome"], "victory")
	assert_gt(float(report["time_to_kill"]), 5.0)
	assert_true(logged.is_over())
	assert_has(_events, "death", "the boss's death is a key moment")
	assert_has(_events, "phase", "so is the duelist's second phase")
	var phases: Array = report["phases"]
	assert_not_empty(phases)


func test_telegraphs_and_specials_are_raised_as_key_moments() -> void:
	var logged: FightLog = play(PlaceholderBosses.duelist_encounter(), 30.0)
	assert_has(_events, "telegraph", "a boss attack starting is a key moment")
	var report: Dictionary = logged.report()
	var events: Array = report["events"]
	assert_eq(events.size(), _events.size(), "every raised moment is in the report")
	var first: Dictionary = events[0]
	for key: String in ["at", "kind", "label"]:
		assert_true(first.has(key), "an event has %s" % key)


func test_the_same_seed_logs_the_same_fight() -> void:
	var first: Dictionary = play(PlaceholderBosses.crawler_encounter(), 15.0).report()
	_roster = PlaceholderBosses.roster()
	var second: Dictionary = play(PlaceholderBosses.crawler_encounter(), 15.0).report()
	assert_eq(JSON.stringify(first, "", true), JSON.stringify(second, "", true))


# --- Rule breaks -------------------------------------------------------------------

func test_the_placeholder_bosses_play_without_rule_breaks() -> void:
	for definition: EncounterDefinition in PlaceholderBosses.all_encounters():
		_roster = PlaceholderBosses.roster()
		var report: Dictionary = play(definition, 20.0).report()
		assert_empty(report["rule_breaks"], "%s: %s" % [definition.encounter_id, str(report["rule_breaks"])])


func test_an_attack_without_a_telegraph_is_a_rule_break() -> void:
	var duelist: BossDefinition = _roster[PlaceholderBosses.DUELIST]
	for action: ActionDefinition in PlaceholderBosses.actions_of(duelist):
		action.telegraph = null
	var report: Dictionary = play(PlaceholderBosses.duelist_encounter(), 20.0).report()
	assert_has(kinds_of(report), String(FightLog.BREAK_NO_TELEGRAPH))


func test_a_first_active_frame_before_the_swing_is_a_rule_break() -> void:
	var duelist: BossDefinition = _roster[PlaceholderBosses.DUELIST]
	for action: ActionDefinition in PlaceholderBosses.actions_of(duelist):
		for w: ActiveWindow in action.active_windows:
			w.start = minf(w.start, 0.05)
			w.end = maxf(w.end, 0.2)
	var logged: FightLog = play(PlaceholderBosses.duelist_encounter(), 30.0)
	var report: Dictionary = logged.report()
	assert_has(kinds_of(report), String(FightLog.BREAK_SHORT_TELEGRAPH))
	assert_gt(float(logged.rule_break_count()), 0.0)


func test_a_fighter_that_sits_still_too_long_is_stuck() -> void:
	var report: Dictionary = play(PlaceholderBosses.duelist_encounter(), 6.0, hold_everyone).report()
	var stuck: Array[Dictionary] = []
	var rows: Array = report["rule_breaks"]
	for row: Dictionary in rows:
		if row["kind"] == String(FightLog.BREAK_STUCK):
			stuck.append(row)
	assert_eq(stuck.size(), 2, "the player and the boss, once each")
	for row: Dictionary in stuck:
		assert_between(float(row["first_at"]), FightLog.STUCK_SECONDS, FightLog.STUCK_SECONDS + 1.5, "reported after the limit")
		assert_eq(int(row["count"]), 1, "once per wait, not every tick")


# The player gets no brain and the boss is held: nobody does anything.
func hold_everyone(one: BalanceFight) -> void:
	one.player.brain = null
	var brain: BossBrain = one.fight.brain_of(&"boss")
	brain.held = true


# --- The capture scenarios ----------------------------------------------------------

func test_the_capture_scenarios_include_every_placeholder_boss() -> void:
	var script: GDScript = load("res://tools/ci/capture.gd")
	var names: Array[String] = []
	for m: Dictionary in script.get_script_method_list():
		names.append(str(m["name"]))
	for boss: BossDefinition in PlaceholderBosses.all_bosses():
		var short: String = String(boss.boss_id).trim_prefix("placeholder_")
		assert_has(names, "_scenario_fight_%s" % short, "a bot fight scenario for %s" % boss.boss_id)
