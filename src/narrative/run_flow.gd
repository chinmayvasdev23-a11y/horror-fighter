class_name RunFlow
extends RefCounted
# The story side of a run (S5.10, D-54): what comes next between the player's
# fights. It holds no scene and plays nothing; its owner asks step(), does that
# step and reports it done.
#
#   AFTERMATH  play aftermath(): the resolution of the fight just won and any
#              interstitial due, then finish_aftermath()
#   CHOOSE     offer candidates(), then choose(id)
#   APPROACH   play approach(): the bridge and the introduction, then
#              finish_approach()
#   FIGHT      begin_fight(), fight, finish_fight(outcome); a defeat comes back
#              to FIGHT with the same boss (D-46)
#   ENDING     play ending(), then finish_ending()
#   DONE       nothing left
#
# Every beat played is reported with beat_played(), which records it. The run
# itself is RunSession's (and its "run" save); the story's side of it (the run
# facts and where between two fights the run stands) goes in the "run_story"
# slot, so a saved run resumes where it was. All randomness comes from the run
# seed and the number of bosses beaten, so resuming offers the same choices.

enum Step { AFTERMATH, CHOOSE, APPROACH, FIGHT, ENDING, DONE }

const SLOT: String = "run_story"
const EVENT_ENDING_REACHED: StringName = &"ending_reached"

var session: RunSession = null
var codex: Codex = null
var director: TransitionDirector = null
# Every boss that can be offered.
var roster: Array[StringName] = []

# The boss chosen and not yet beaten, or &"".
var next_boss: StringName = &""

var _aftermath_done: bool = false
var _approach_done: bool = false
var _ending_done: bool = false


func _init(run_session: RunSession, story_codex: Codex, transition_director: TransitionDirector, roster_ids: Array[StringName]) -> void:
	session = run_session
	codex = story_codex
	director = transition_director
	roster = roster_ids


func world() -> WorldState:
	return codex.world


# Starts a new run, replacing any saved one. Returns false for a length or
# seed the session refuses, or one the roster is too small for.
func start(length: int, seed_value: int = -1) -> bool:
	if length >= roster.size() or not session.start_run(length, seed_value):
		return false
	_reset()
	world().start_run(session.plan.length, session.plan.playthrough)
	_save()
	return true


func has_saved_run() -> bool:
	return session.has_saved_run()


func resume() -> bool:
	if not session.resume():
		return false
	_restore()
	return true


func step() -> Step:
	var plan: RunPlan = session.plan
	if plan == null:
		return Step.DONE
	if plan.is_over():
		return Step.ENDING if plan.outcome == RunPlan.OUTCOME_COMPLETE and not _ending_done else Step.DONE
	if next_boss == &"":
		return Step.CHOOSE if _aftermath_done else Step.AFTERMATH
	return Step.FIGHT if _approach_done else Step.APPROACH


# --- Between fights ---------------------------------------------------------

func aftermath() -> Array[RunBeat]:
	var beats: Array[RunBeat] = []
	var rng: DeterministicRng = _rng("aftermath")
	var beaten: StringName = world().last_defeated()
	if beaten != &"":
		_add_resolution(beats, beaten, rng)
	var interlude: Storylet = StoryletSelector.select(director.storylets, Storylet.Kind.INTERSTITIAL, world(), rng, beaten)
	if interlude != null:
		beats.append(RunBeat.of_storylet(interlude, _values(beaten, &"")))
	return beats


func finish_aftermath() -> void:
	_aftermath_done = true
	_save()


# The next-boss choices, best first: never a boss already beaten.
func candidates() -> Array[BossCandidate]:
	var remaining: Array = []
	for id: StringName in roster:
		if not session.plan.is_defeated(id):
			remaining.append(id)
	return director.candidates(world(), world().last_defeated(), remaining, _rng("candidates"), session.plan.boss_index())


# Takes one of candidates() as the next boss.
func choose(boss_id: StringName) -> bool:
	if step() != Step.CHOOSE:
		return false
	var offered: bool = false
	for candidate: BossCandidate in candidates():
		offered = offered or candidate.boss_id == boss_id
	if not offered:
		return false
	next_boss = boss_id
	_approach_done = false
	_save()
	EventBus.transition_started.emit(world().last_defeated(), boss_id)
	return true


func approach() -> Array[RunBeat]:
	var beats: Array[RunBeat] = []
	var from: StringName = world().last_defeated()
	var plan: TransitionPlan = director.compose(world(), from, next_boss, _rng("approach"))
	if plan.bridge != null and plan.bridge.sequence != null:
		beats.append(RunBeat.of_storylet(plan.bridge, plan.fill))
	elif plan.template != null:
		beats.append(RunBeat.of_template(plan.template, plan.fill))
	if plan.intro != null and plan.intro.sequence != null:
		beats.append(RunBeat.of_storylet(plan.intro, plan.fill))
	return beats


func finish_approach() -> void:
	_approach_done = true
	_save()


# Records a beat as shown: a storylet in the codex, the run and its effects; a
# template in the codex.
func beat_played(beat: RunBeat) -> void:
	if beat.storylet != null:
		beat.storylet.mark_shown(world())
		EventBus.storylet_played.emit(beat.storylet.id)
	if beat.template != null:
		world().mark_codex_seen(beat.template.seen_key())
	_save()


# --- Fights -----------------------------------------------------------------

# Opens the fight with next_boss and returns its attempt number, or -1.
func begin_fight() -> int:
	if step() != Step.FIGHT:
		return -1
	var attempt: int = session.begin_encounter(next_boss)
	if attempt >= 0:
		world().begin_boss(next_boss)
		_save()
	return attempt


# How the open fight ended (Encounter.OUTCOME_VICTORY or OUTCOME_DEFEAT).
func finish_fight(outcome: StringName) -> bool:
	var boss: StringName = next_boss
	if boss == &"" or not session.finish_encounter(boss, outcome):
		return false
	var victory: bool = outcome == Encounter.OUTCOME_VICTORY
	world().finish_boss(boss, outcome, victory)
	if victory:
		next_boss = &""
		_approach_done = false
		_aftermath_done = false
	if session.plan.is_over():
		session.saves.delete(SLOT)
	else:
		_save()
	return true


# --- The end ----------------------------------------------------------------

func ending() -> Array[RunBeat]:
	var beats: Array[RunBeat] = []
	var rng: DeterministicRng = _rng("ending")
	var beaten: StringName = world().last_defeated()
	_add_resolution(beats, beaten, rng)
	var last: Storylet = StoryletSelector.select(director.storylets, Storylet.Kind.ENDING, world(), rng, beaten)
	if last != null:
		beats.append(RunBeat.of_storylet(last, _values(beaten, &"")))
	return beats


# Call once, with the beats ending() gave.
func finish_ending(beats: Array[RunBeat]) -> void:
	_ending_done = true
	for beat: RunBeat in beats:
		if beat.storylet != null and beat.storylet.kind == Storylet.Kind.ENDING:
			EventBus.post(EVENT_ENDING_REACHED, {"ending_id": beat.storylet.id})


# Gives the run up and deletes its saves.
func abandon() -> void:
	if session.end_run():
		session.saves.delete(SLOT)


# --- Internals --------------------------------------------------------------

func _add_resolution(beats: Array[RunBeat], beaten: StringName, rng: DeterministicRng) -> void:
	var resolution: Storylet = StoryletSelector.select(director.storylets, Storylet.Kind.RESOLUTION, world(), rng, beaten)
	if resolution != null:
		beats.append(RunBeat.of_storylet(resolution, _values(beaten, &"")))


func _values(from: StringName, to: StringName) -> Dictionary:
	return {
		"from_name": str(director.boss_names.get(from, String(from))),
		"to_name": str(director.boss_names.get(to, String(to))),
		"shared": "",
		"relation": "",
	}


func _rng(purpose: String) -> DeterministicRng:
	var parts: Array = ["story", purpose, str(session.plan.boss_index())]
	return DeterministicRng.new(DeterministicRng.derive(session.plan.run_seed, parts))


func _reset() -> void:
	next_boss = &""
	_aftermath_done = false
	_approach_done = false
	_ending_done = false


func _save() -> void:
	var plan: RunPlan = session.plan
	var err: Error = session.saves.write(SLOT, SLOT, {
		"seed": plan.run_seed,
		"playthrough": plan.playthrough,
		"length": plan.length,
		"next_boss": String(next_boss),
		"aftermath_done": _aftermath_done,
		"approach_done": _approach_done,
		"world": world().run_to_dict(),
	})
	if err != OK:
		GameLog.error(&"run", "could not write %s: %s" % [SLOT, error_string(err)])


# Takes the story back up for a resumed run. The run save is the authority on
# who is beaten and which fight is open; a story save that is missing, damaged
# or of another run only costs the story facts of this run.
func _restore() -> void:
	var plan: RunPlan = session.plan
	_reset()
	var found: Dictionary = session.saves.read(SLOT, SLOT)
	var data: Dictionary = {}
	if found["ok"]:
		data = found["data"]
	var same_run: bool = not data.is_empty() and int(data.get("seed", -1)) == plan.run_seed \
		and int(data.get("length", -1)) == plan.length and int(data.get("playthrough", -1)) == plan.playthrough
	var saved_world: Variant = data.get("world", null)
	if same_run and saved_world is Dictionary:
		var world_data: Dictionary = saved_world
		world().load_run_dict(world_data)
	else:
		same_run = false
		world().start_run(plan.length, plan.playthrough)
	# A story save from before the last victory (the game closed in between):
	# bring the facts up to the run, and tell that victory's aftermath.
	var behind: bool = world().defeated != plan.defeated
	if behind:
		world().defeated.clear()
		for id: StringName in plan.defeated:
			world().finish_boss(id, Encounter.OUTCOME_VICTORY, true)
	if same_run and not behind:
		var chosen: StringName = StringName(str(data.get("next_boss", "")))
		if roster.has(chosen) and not plan.is_defeated(chosen):
			next_boss = chosen
		_aftermath_done = bool(data.get("aftermath_done", false))
		_approach_done = next_boss != &"" and bool(data.get("approach_done", false))
	if plan.current_boss != &"":
		# Quit mid-fight: that fight again (RunSession counts the retry).
		next_boss = plan.current_boss
		_aftermath_done = true
		_approach_done = true
