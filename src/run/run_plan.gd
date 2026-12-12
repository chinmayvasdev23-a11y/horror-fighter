class_name RunPlan
extends RefCounted
# The state of one run (technical design §11.1): which playthrough it is, how
# long it is, the run seed, the bosses defeated so far in order, and how many
# attempts each boss has taken. Pure data and rules; RunService owns one and
# saves it between encounters.
#
# Rules (D-24): each boss appears at most once per run. The number of bosses
# defeated is N for RunScaling. A lost fight is another attempt at the same
# boss, not the end of the run; the run ends when the last boss falls, or when
# the game abandons it. Seeds stay below MAX_SEED because JSON keeps numbers as
# floats, which hold integers exactly only up to 2^53.

const OUTCOME_NONE: StringName = &""
const OUTCOME_COMPLETE: StringName = &"complete"
const OUTCOME_ABANDONED: StringName = &"abandoned"

const MAX_SEED: int = 2147483647

var playthrough: int = 1
var length: int = 0
var run_seed: int = 0
var defeated: Array[StringName] = []
# Failed attempts per boss id (StringName -> int); a boss never fought is absent.
var failed_attempts: Dictionary = {}
# The boss being fought now, or &"" between encounters.
var current_boss: StringName = &""
var outcome: StringName = OUTCOME_NONE


static func create(config: RunConfig, run_length: int, seed_value: int, playthrough_index: int = 1) -> RunPlan:
	# Returns null when the length is not one of the choices or the seed or
	# playthrough is out of range.
	if config == null or not config.is_valid_length(run_length):
		return null
	if seed_value < 0 or seed_value > MAX_SEED or playthrough_index < 1:
		return null
	var plan: RunPlan = RunPlan.new()
	plan.length = run_length
	plan.run_seed = seed_value
	plan.playthrough = playthrough_index
	return plan


func boss_index() -> int:
	# Bosses already defeated: N for RunScaling and the position in the run.
	return defeated.size()


func remaining() -> int:
	return maxi(length - defeated.size(), 0)


func progress() -> float:
	# 0 at the start, 1 when the last boss is down.
	if length <= 0:
		return 0.0
	return clampf(float(defeated.size()) / float(length), 0.0, 1.0)


func is_over() -> bool:
	return outcome != OUTCOME_NONE


func is_defeated(boss_id: StringName) -> bool:
	return defeated.has(boss_id)


func attempts_at(boss_id: StringName) -> int:
	# How many times the player has already lost to this boss.
	return int(failed_attempts.get(boss_id, 0))


func begin_encounter(boss_id: StringName) -> int:
	# Starts a fight and returns its attempt number (0 for the first try; the
	# value Encounter.derive_seed takes). Returns -1 when the run is over, the
	# id is empty, the boss was already defeated this run, or another fight is
	# still open. Starting the same boss again after leaving mid-fight is
	# allowed: that is a retry of the open fight and counts as a failed attempt.
	if is_over() or boss_id == &"" or is_defeated(boss_id):
		return -1
	if current_boss != &"" and current_boss != boss_id:
		return -1
	if current_boss == boss_id:
		failed_attempts[boss_id] = attempts_at(boss_id) + 1
	current_boss = boss_id
	return attempts_at(boss_id)


func finish_encounter(boss_id: StringName, result: StringName) -> bool:
	# Records the end of the open fight. Victory adds the boss to the defeated
	# list (and completes the run after the last one); defeat counts a failed
	# attempt. Returns false, changing nothing, when no fight with that id is
	# open or the result is neither Encounter.OUTCOME_VICTORY nor OUTCOME_DEFEAT.
	if is_over() or boss_id == &"" or current_boss != boss_id:
		return false
	if result == Encounter.OUTCOME_VICTORY:
		defeated.append(boss_id)
		current_boss = &""
		if defeated.size() >= length:
			outcome = OUTCOME_COMPLETE
		return true
	if result == Encounter.OUTCOME_DEFEAT:
		failed_attempts[boss_id] = attempts_at(boss_id) + 1
		current_boss = &""
		return true
	return false


func end(result: StringName) -> bool:
	# Ends the run with OUTCOME_COMPLETE or OUTCOME_ABANDONED. A run cannot be
	# completed before its last boss falls, and cannot end twice.
	if is_over():
		return false
	if result == OUTCOME_COMPLETE and defeated.size() < length:
		return false
	if result != OUTCOME_COMPLETE and result != OUTCOME_ABANDONED:
		return false
	outcome = result
	current_boss = &""
	return true


func to_dict() -> Dictionary:
	var names: Array = []
	for id: StringName in defeated:
		names.append(String(id))
	var attempts: Dictionary = {}
	for id: StringName in failed_attempts.keys():
		attempts[String(id)] = int(failed_attempts[id])
	return {
		"playthrough": playthrough,
		"length": length,
		"seed": run_seed,
		"defeated": names,
		"failed_attempts": attempts,
		"current_boss": String(current_boss),
		"outcome": String(outcome),
	}


static func from_dict(data: Dictionary, config: RunConfig) -> RunPlan:
	# Rebuilds a plan from saved data, or returns null when anything is missing
	# or inconsistent (a hand-edited or damaged file must not start a run that
	# breaks the rules above). JSON gives floats, so numbers go through int().
	if not (data.has("length") and data.has("seed") and data.has("defeated")):
		return null
	if not (_is_whole(data["length"]) and _is_whole(data["seed"])):
		return null
	var playthrough_value: Variant = data.get("playthrough", 1)
	if not _is_whole(playthrough_value):
		return null
	var plan: RunPlan = RunPlan.create(config, int(data["length"]), int(data["seed"]), int(playthrough_value))
	if plan == null:
		return null
	if not data["defeated"] is Array:
		return null
	var names: Array = data["defeated"]
	if names.size() > plan.length:
		return null
	for entry: Variant in names:
		if not entry is String:
			return null
		var id: StringName = StringName(str(entry))
		if id == &"" or plan.defeated.has(id):
			return null
		plan.defeated.append(id)
	var attempts: Variant = data.get("failed_attempts", {})
	if not attempts is Dictionary:
		return null
	var attempts_dict: Dictionary = attempts
	for key: Variant in attempts_dict.keys():
		var count: Variant = attempts_dict[key]
		if not key is String or not _is_whole(count) or int(count) < 0:
			return null
		plan.failed_attempts[StringName(str(key))] = int(count)
	var current: Variant = data.get("current_boss", "")
	if not current is String:
		return null
	plan.current_boss = StringName(str(current))
	if plan.defeated.has(plan.current_boss):
		return null
	var outcome_value: Variant = data.get("outcome", "")
	if not outcome_value is String:
		return null
	var outcome_name: StringName = StringName(str(outcome_value))
	if outcome_name != OUTCOME_NONE and outcome_name != OUTCOME_COMPLETE and outcome_name != OUTCOME_ABANDONED:
		return null
	if outcome_name == OUTCOME_COMPLETE and plan.defeated.size() < plan.length:
		return null
	if outcome_name == OUTCOME_NONE and plan.defeated.size() >= plan.length:
		return null
	plan.outcome = outcome_name
	return plan


static func _is_whole(value: Variant) -> bool:
	if value is int:
		return true
	if value is float:
		var number: float = value
		return is_finite(number) and number == floorf(number) and absf(number) < 9007199254740992.0
	return false
