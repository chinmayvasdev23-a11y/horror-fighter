extends Node
# Autoload "RunService": the current run (technical design §11.1). A thin
# wrapper: RunSession holds the logic and saves to the "run" slot through
# SaveService's store; this node forwards its signals to EventBus
# (run_started, boss_defeated, run_ended) and exposes the same calls.
#
#   RunService.start_run(17)                       # length from RunConfig
#   var attempt: int = RunService.begin_encounter(&"giant")
#   var fight_seed: int = RunService.encounter_seed(&"giant")
#   RunService.finish_encounter(&"giant", Encounter.OUTCOME_VICTORY)
#
# The flow that picks the next boss (S5.4, S5.10) makes these calls; nothing
# here chooses bosses or checks a roster.

var session: RunSession


func _init() -> void:
	use_session(RunSession.new(SaveService.store))


func use_session(new_session: RunSession) -> void:
	# Swaps the session (tests give it a store in a temporary directory).
	if session != null:
		session.started.disconnect(_on_started)
		session.boss_defeated.disconnect(_on_boss_defeated)
		session.ended.disconnect(_on_ended)
	session = new_session
	session.started.connect(_on_started)
	session.boss_defeated.connect(_on_boss_defeated)
	session.ended.connect(_on_ended)


func plan() -> RunPlan:
	# The current run, kept after it ends so an end screen can read it; null
	# before the first run.
	return session.plan


func is_running() -> bool:
	return session.is_running()


func boss_index() -> int:
	return session.boss_index()


func start_run(run_length: int = -1, seed_value: int = -1) -> bool:
	return session.start_run(run_length, seed_value)


func has_saved_run() -> bool:
	return session.has_saved_run()


func resume() -> bool:
	return session.resume()


func begin_encounter(boss_id: StringName) -> int:
	return session.begin_encounter(boss_id)


func encounter_seed(boss_id: StringName) -> int:
	return session.encounter_seed(boss_id)


func finish_encounter(boss_id: StringName, result: StringName) -> bool:
	return session.finish_encounter(boss_id, result)


func end_run(result: StringName = RunPlan.OUTCOME_ABANDONED) -> bool:
	return session.end_run(result)


func _on_started(playthrough: int, length: int) -> void:
	EventBus.run_started.emit(playthrough, length)


func _on_boss_defeated(boss_id: StringName, order_index: int) -> void:
	EventBus.boss_defeated.emit(boss_id, order_index)


func _on_ended(outcome: StringName) -> void:
	EventBus.run_ended.emit(outcome)
