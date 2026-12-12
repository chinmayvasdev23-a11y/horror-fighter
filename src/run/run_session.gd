class_name RunSession
extends RefCounted
# The current run (technical design §11.1), without any scene or autoload
# dependency except GameLog. The rules live in RunPlan (pure); this class
# starts, saves, resumes and ends it and announces it with its own signals,
# which the autoload RunService forwards to EventBus (run_started,
# boss_defeated, run_ended).
#
# The run is saved to the "run" slot after every change, so it can be resumed
# after the game is closed. The save holds the state between fights plus the
# boss whose fight was open; a resumed fight starts again from its beginning
# (mid-fight snapshots are EncounterSnapshot's job, S3.8). Resuming does not
# emit run_started again, so listeners count a run once.
#
# The profile slot also holds the codex (D-52), so it is only written when its
# contents are known: one that exists but cannot be read (damaged with no good
# backup, or from a newer version) is left as it is, counts as no finished
# playthroughs and is logged once. A missing one starts empty.
#
# The flow that picks the next boss (S5.4, S5.10) calls begin_encounter() and
# finish_encounter(); nothing here chooses bosses or checks a roster.

signal started(playthrough: int, length: int)
signal boss_defeated(boss_id: StringName, order_index: int)
signal ended(outcome: StringName)

const PROFILE_PLAYTHROUGHS: String = "playthroughs"
const SLOT_RUN: String = "run"
const SLOT_PROFILE: String = "profile"

var config: RunConfig = RunConfig.new()
# Where the run and profile slots live (SaveService in the game, a temporary
# directory in tests).
var saves: SaveStore = null
# The current run, kept after it ends so an end screen can read it; null
# before the first run.
var plan: RunPlan = null

var _profile_error_logged: bool = false


func _init(save_store: SaveStore = null, run_config: RunConfig = null) -> void:
	saves = save_store if save_store != null else SaveStore.new()
	if run_config != null:
		config = run_config


func is_running() -> bool:
	return plan != null and not plan.is_over()


func boss_index() -> int:
	# Bosses defeated so far: N for RunScaling. 0 when there is no run.
	return plan.boss_index() if plan != null else 0


func start_run(run_length: int = -1, seed_value: int = -1) -> bool:
	# Starts a new run and replaces any run in progress or saved. A length of
	# -1 means RunConfig.default_length, a seed of -1 a fresh random one.
	# Returns false (changing nothing) for a length that is not a choice or a
	# seed outside 0..RunPlan.MAX_SEED.
	var chosen_length: int = config.default_length if run_length < 0 else run_length
	var chosen_seed: int = _fresh_seed() if seed_value < 0 else seed_value
	var fresh_plan: RunPlan = RunPlan.create(config, chosen_length, chosen_seed, _playthroughs_done() + 1)
	if fresh_plan == null:
		GameLog.warn(&"run", "could not start a run: length %d, seed %d" % [chosen_length, chosen_seed])
		return false
	plan = fresh_plan
	_save()
	GameLog.info(&"run", "run started: playthrough %d, %d bosses, seed %d" % [plan.playthrough, plan.length, plan.run_seed])
	started.emit(plan.playthrough, plan.length)
	return true


func has_saved_run() -> bool:
	return _load_saved() != null


func resume() -> bool:
	# Continues the saved run. Returns false when there is none, it is damaged
	# or already over (the file is left alone).
	var saved: RunPlan = _load_saved()
	if saved == null:
		return false
	plan = saved
	GameLog.info(&"run", "run resumed: %d of %d bosses defeated" % [plan.boss_index(), plan.length])
	return true


func begin_encounter(boss_id: StringName) -> int:
	# Opens the fight with a boss and returns its attempt number, the value for
	# Encounter.derive_seed (see encounter_seed). Returns -1 when there is no
	# run, the boss was already beaten this run or another fight is open.
	if not is_running():
		return -1
	var attempt: int = plan.begin_encounter(boss_id)
	if attempt < 0:
		GameLog.warn(&"run", "cannot begin a fight with %s" % boss_id)
		return -1
	_save()
	return attempt


func encounter_seed(boss_id: StringName) -> int:
	# The seed of the open (or next) fight with this boss; the same attempt of
	# the same run always gives the same seed.
	if plan == null:
		return 0
	return Encounter.derive_seed(plan.run_seed, boss_id, plan.attempts_at(boss_id))


func finish_encounter(boss_id: StringName, result: StringName) -> bool:
	# Records how the open fight ended (Encounter.OUTCOME_VICTORY or
	# OUTCOME_DEFEAT). A victory over the last boss completes the run.
	if not is_running() or not plan.finish_encounter(boss_id, result):
		GameLog.warn(&"run", "no open fight with %s to finish as %s" % [boss_id, result])
		return false
	if result == Encounter.OUTCOME_VICTORY:
		boss_defeated.emit(boss_id, plan.boss_index() - 1)
	if plan.is_over():
		_conclude()
	else:
		_save()
	return true


func end_run(result: StringName = RunPlan.OUTCOME_ABANDONED) -> bool:
	# Ends the run early (RunPlan.OUTCOME_ABANDONED) and deletes its save.
	if not is_running() or not plan.end(result):
		return false
	_conclude()
	return true


func _conclude() -> void:
	# The run is over: drop the resume file, count a finished playthrough and
	# tell everyone.
	saves.delete(SLOT_RUN)
	if plan.outcome == RunPlan.OUTCOME_COMPLETE:
		_count_playthrough()
	GameLog.info(&"run", "run ended: %s after %d bosses" % [plan.outcome, plan.boss_index()])
	ended.emit(plan.outcome)


func _save() -> void:
	_write(SLOT_RUN, plan.to_dict())


func _load_saved() -> RunPlan:
	if not saves.exists(SLOT_RUN):
		return null
	var data: Dictionary = _read(SLOT_RUN)
	if data.is_empty():
		return null
	var saved: RunPlan = RunPlan.from_dict(data, config)
	if saved == null:
		GameLog.error(&"run", "the saved run is damaged and was ignored")
		return null
	if saved.is_over():
		return null
	return saved


func _count_playthrough() -> void:
	# Adds one finished run to the profile, keeping its other entries.
	var found: Dictionary = _read_profile()
	if not found["ok"]:
		return
	var profile: Dictionary = found["data"]
	profile[PROFILE_PLAYTHROUGHS] = _playthroughs_in(profile) + 1
	_write(SLOT_PROFILE, profile)


func _playthroughs_done() -> int:
	# 0 when there is no profile or it cannot be read.
	var profile: Dictionary = _read_profile()["data"]
	return _playthroughs_in(profile)


func _playthroughs_in(profile: Dictionary) -> int:
	return maxi(int(profile.get(PROFILE_PLAYTHROUGHS, 0)), 0)


func _read_profile() -> Dictionary:
	# {"ok": bool, "data": Dictionary}; a missing profile is ok and empty.
	var result: Dictionary = saves.read(SLOT_PROFILE, SLOT_PROFILE)
	if result["ok"]:
		return {"ok": true, "data": result["data"]}
	if result["missing"]:
		return {"ok": true, "data": {}}
	if not _profile_error_logged:
		_profile_error_logged = true
		GameLog.error(&"run", "could not read %s, it will not be written: %s" % [saves.path_for(SLOT_PROFILE), str(result["error"])])
	return {"ok": false, "data": {}}


func _fresh_seed() -> int:
	# A run seed from the clock. This is not gameplay randomness (it only
	# picks the seed the gameplay streams start from), so it does not go
	# through DeterministicRng.
	var generator: RandomNumberGenerator = RandomNumberGenerator.new()
	generator.randomize()
	return generator.randi_range(0, RunPlan.MAX_SEED)


func _read(slot: String) -> Dictionary:
	var result: Dictionary = saves.read(slot, slot)
	if result["ok"]:
		var data: Dictionary = result["data"]
		return data
	if not result["missing"]:
		GameLog.error(&"run", "could not read %s: %s" % [slot, str(result["error"])])
	return {}


func _write(slot: String, data: Dictionary) -> void:
	var err: Error = saves.write(slot, slot, data)
	if err != OK:
		GameLog.error(&"run", "could not write %s: %s" % [slot, error_string(err)])
