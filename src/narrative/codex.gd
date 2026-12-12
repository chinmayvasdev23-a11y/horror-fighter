class_name Codex
extends RefCounted
# The persistent record of the story the player has seen (technical design
# §11.2, D-52): storylets, transitions between pairs of bosses, choices and
# endings, kept in the "profile" save across runs, plus a history of what each
# run showed.
#
# Each thing seen is one key in `WorldState.codex`, so a storylet can ask about
# any of them with a CODEX_SEEN predicate:
#
#   storylet:<id>             a storylet was shown
#   pair:<from>><to>          the transition from boss <from> to boss <to>
#   choice:<choice>=<option>  an option was taken, in any run
#   ending:<id>               an ending was reached
#
# A choice adds one key per option ever taken. It does not write the world's
# own choice tables, so CHOICE_MADE keeps meaning what the story recorded there.
#
# The profile file is shared (RunSession counts playthroughs in it), so saving
# reads it again and replaces only the two entries the codex owns. A profile
# that exists but cannot be read is never written over.
#
# Use: `load_profile()` once, before a run sets any profile fact in `world`;
# record; `save_profile()`. CodexRecorder does this from EventBus in the game.

const SLOT_PROFILE: String = "profile"
# The profile entries the codex owns.
const KEY_STORY: String = "story"
const KEY_HISTORY: String = "story_history"

# Must match Storylet.SEEN_PREFIX (test_codex checks it).
const STORYLET_PREFIX: String = "storylet:"
const PAIR_PREFIX: String = "pair:"
const CHOICE_PREFIX: String = "choice:"
const ENDING_PREFIX: String = "ending:"

# How many runs the history keeps. The keys themselves are never dropped.
const MAX_HISTORY: int = 100

var world: WorldState
var saves: SaveStore
# One entry per run, oldest first:
#   {"playthrough": int, "length": int, "entries": Array of key Strings in the
#    order first seen in that run (a completed run's ending included), "outcome":
#    String, "" while it is running}
var history: Array[Dictionary] = []

var _loaded: bool = false


static func storylet_key(storylet_id: StringName) -> StringName:
	return StringName(STORYLET_PREFIX + String(storylet_id))


static func choice_key(choice_id: StringName, option_id: StringName) -> StringName:
	return StringName("%s%s=%s" % [CHOICE_PREFIX, choice_id, option_id])


static func ending_key(ending_id: StringName) -> StringName:
	return StringName(ENDING_PREFIX + String(ending_id))


func _init(save_store: SaveStore = null, world_state: WorldState = null) -> void:
	saves = save_store if save_store != null else SaveStore.new()
	world = world_state if world_state != null else WorldState.new()


# --- Saving -----------------------------------------------------------------

func is_loaded() -> bool:
	return _loaded


func load_profile() -> bool:
	# Puts the saved profile facts into `world` and reads the history. No save
	# yet counts as an empty one. Returns false, changing nothing, when the
	# file cannot be read; the codex then records in memory only.
	var found: Dictionary = _read_profile()
	_loaded = found["ok"]
	if not _loaded:
		return false
	var data: Dictionary = found["data"]
	var raw_story: Variant = data.get(KEY_STORY, {})
	var story: Dictionary = raw_story if raw_story is Dictionary else {}
	world.load_profile_dict(story)
	history = _load_history(data.get(KEY_HISTORY, []))
	return true


func save_profile() -> bool:
	# Returns false when the profile was never loaded (writing would lose what
	# is in the file), cannot be read, or cannot be written.
	if not _loaded:
		return false
	var found: Dictionary = _read_profile()
	if not found["ok"]:
		return false
	var data: Dictionary = found["data"]
	data[KEY_STORY] = world.profile_to_dict()
	data[KEY_HISTORY] = history
	var err: Error = saves.write(SLOT_PROFILE, SLOT_PROFILE, data)
	if err != OK:
		GameLog.error(&"codex", "could not write the profile: %s" % error_string(err))
		return false
	return true


# --- Recording --------------------------------------------------------------

func begin_run(playthrough: int, length: int) -> void:
	# A new run's history entry. A run that was replaced without ending is
	# closed as abandoned. A resumed run does not call this and goes on in the
	# entry it left open.
	end_run(RunPlan.OUTCOME_ABANDONED)
	history.append({"playthrough": maxi(playthrough, 1), "length": maxi(length, 0), "entries": [], "outcome": ""})
	while history.size() > MAX_HISTORY:
		history.remove_at(0)


func end_run(outcome: StringName) -> void:
	var open: Dictionary = _open_entry()
	if not open.is_empty():
		open["outcome"] = String(outcome) if outcome != &"" else String(RunPlan.OUTCOME_ABANDONED)


# The record_* calls return false when nothing was recorded: an empty id, an
# id holding the key's separator, or a key longer than
# WorldState.MAX_NAME_LENGTH (logged).

func record_storylet(storylet_id: StringName) -> bool:
	if storylet_id == &"":
		return false
	return _record(storylet_key(storylet_id))


func record_pair(from_boss: StringName, to_boss: StringName) -> bool:
	if from_boss == &"" or to_boss == &"" or String(from_boss).contains(">"):
		return false
	return _record(WorldState.pair_key(from_boss, to_boss))


func record_choice(choice_id: StringName, option_id: StringName) -> bool:
	if choice_id == &"" or option_id == &"" or String(choice_id).contains("="):
		return false
	return _record(choice_key(choice_id, option_id))


func record_ending(ending_id: StringName) -> bool:
	if ending_id == &"":
		return false
	var ran: bool = not _open_entry().is_empty()
	if not _record(ending_key(ending_id)):
		return false
	if not ran:
		_add_to_history(_completed_entry(), ending_key(ending_id))
	return true


# --- Reading ----------------------------------------------------------------
# Sorted by name; the history holds the order things were seen in.

func storylets_seen() -> Array[StringName]:
	return _ids_after(STORYLET_PREFIX)


func endings_reached() -> Array[StringName]:
	return _ids_after(ENDING_PREFIX)


func pairs_seen() -> Array[PackedStringArray]:
	# Each as [from boss, to boss].
	var pairs: Array[PackedStringArray] = []
	for text: String in _texts_after(PAIR_PREFIX):
		var at: int = text.find(">")
		if at > 0:
			pairs.append(PackedStringArray([text.left(at), text.substr(at + 1)]))
	return pairs


func choices_made() -> Dictionary:
	# Choice id (StringName) -> Array of the option ids (StringName) ever taken.
	var made: Dictionary = {}
	for text: String in _texts_after(CHOICE_PREFIX):
		var at: int = text.find("=")
		if at <= 0:
			continue
		var choice_id: StringName = StringName(text.left(at))
		if not made.has(choice_id):
			var options: Array[StringName] = []
			made[choice_id] = options
		var taken: Array[StringName] = made[choice_id]
		taken.append(StringName(text.substr(at + 1)))
	return made


# --- Internals --------------------------------------------------------------

func _record(key: StringName) -> bool:
	if not world.mark_codex_seen(key):
		GameLog.warn(&"codex", "not recorded, the key is over %d characters: %s" % [WorldState.MAX_NAME_LENGTH, key])
		return false
	_add_to_history(_open_entry(), key)
	return true


func _add_to_history(run_entry: Dictionary, key: StringName) -> void:
	if run_entry.is_empty():
		return
	var entries: Array = run_entry["entries"]
	if not entries.has(String(key)):
		entries.append(String(key))


# The last run when it was completed. Its ending plays after the run has
# ended (S5.10), so an ending still belongs to it until the next run begins.
func _completed_entry() -> Dictionary:
	if history.is_empty():
		return {}
	var last: Dictionary = history[history.size() - 1]
	return last if str(last["outcome"]) == String(RunPlan.OUTCOME_COMPLETE) else {}


func _open_entry() -> Dictionary:
	# The history entry of the run in progress, or an empty Dictionary.
	if history.is_empty():
		return {}
	var last: Dictionary = history[history.size() - 1]
	return last if str(last["outcome"]).is_empty() else {}


func _texts_after(prefix: String) -> PackedStringArray:
	var texts: PackedStringArray = PackedStringArray()
	for key: Variant in world.codex:
		var text: String = String(key)
		if text.begins_with(prefix) and text.length() > prefix.length():
			texts.append(text.substr(prefix.length()))
	texts.sort()
	return texts


func _ids_after(prefix: String) -> Array[StringName]:
	var ids: Array[StringName] = []
	for text: String in _texts_after(prefix):
		ids.append(StringName(text))
	return ids


func _read_profile() -> Dictionary:
	# {"ok": bool, "data": Dictionary}; a missing file is ok and empty.
	var result: Dictionary = saves.read(SLOT_PROFILE, SLOT_PROFILE)
	if result["ok"]:
		return {"ok": true, "data": result["data"]}
	if result["missing"]:
		return {"ok": true, "data": {}}
	GameLog.error(&"codex", "could not read the profile: %s" % str(result["error"]))
	return {"ok": false, "data": {}}


static func _load_history(raw: Variant) -> Array[Dictionary]:
	# Damaged entries are dropped; JSON's floats become ints again.
	var loaded: Array[Dictionary] = []
	if not raw is Array:
		return loaded
	var source: Array = raw
	for item: Variant in source:
		if not item is Dictionary:
			continue
		var entry: Dictionary = item
		var raw_entries: Variant = entry.get("entries", null)
		if not raw_entries is Array:
			continue
		var keys: Array = []
		var source_keys: Array = raw_entries
		for key: Variant in source_keys:
			var text: String = str(key)
			if WorldState.valid_name(StringName(text)) and not keys.has(text):
				keys.append(text)
		loaded.append({
			"playthrough": maxi(_whole(entry.get("playthrough", 1)), 1),
			"length": maxi(_whole(entry.get("length", 0)), 0),
			"entries": keys,
			"outcome": str(entry.get("outcome", "")),
		})
	while loaded.size() > MAX_HISTORY:
		loaded.remove_at(0)
	return loaded


static func _whole(raw: Variant) -> int:
	if raw is int or raw is float:
		return int(raw)
	return 0
