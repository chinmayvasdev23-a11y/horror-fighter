class_name TelegraphTracker
extends RefCounted
# Finds open telegraphs in the fighters' running actions (S4.F1). A telegraph
# is open from `lead_time` before the action's first active frame until that
# frame, or until the action ends or is replaced first. It reads each
# executor's own action time, so per-actor hit-stop and slow motion stretch
# the telegraph exactly as they stretch the swing (the Dread Director's own
# timer only knew the cue's nominal lead time).
#
# `poll()` returns the changes since the last call, oldest first:
# {"kind": KIND_OPEN or KIND_CLOSE, "actor_id": StringName, "cue": TelegraphCue,
# "action_id": StringName}. Close events carry the cue that was open.

const KIND_OPEN: StringName = &"open"
const KIND_CLOSE: StringName = &"close"

# actor_id -> ActionExecutor
var _executors: Dictionary = {}
# actor_id -> {"serial": int, "cue": TelegraphCue, "action_id": StringName,
# "opened_at": float, "first_active": float}
var _open: Dictionary = {}
# actor_id -> run_serial of the last action whose telegraph was opened.
var _opened_serial: Dictionary = {}


func track(actor_id: StringName, executor: ActionExecutor) -> void:
	if executor != null:
		_executors[actor_id] = executor


# Stops watching an actor; an open telegraph closes at the next poll().
func untrack(actor_id: StringName) -> void:
	_executors.erase(actor_id)


func tracked_count() -> int:
	return _executors.size()


func is_open(actor_id: StringName) -> bool:
	return _open.has(actor_id)


func open_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for key: StringName in _open.keys():
		out.append(key)
	return out


# Seconds of action time since the telegraph of `actor_id` opened (-1 when
# none is open).
func seconds_open(actor_id: StringName) -> float:
	if not _open.has(actor_id) or not _executors.has(actor_id):
		return -1.0
	var entry: Dictionary = _open[actor_id]
	var ex: ActionExecutor = _executors[actor_id]
	var opened_at: float = entry["opened_at"]
	return maxf(ex.time - opened_at, 0.0)


func poll() -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	# Closes first: an action replaced by another can close and open in one poll.
	for key: StringName in _open.keys():
		var entry: Dictionary = _open[key]
		var ex: ActionExecutor = _executors.get(key, null) as ActionExecutor
		var serial: int = entry["serial"]
		var first: float = entry["first_active"]
		var still: bool = ex != null and ex.is_running() and ex.run_serial == serial and ex.time < first
		if not still:
			_open.erase(key)
			events.append({"kind": KIND_CLOSE, "actor_id": key, "cue": entry["cue"], "action_id": entry["action_id"]})
	for key: StringName in _executors.keys():
		if _open.has(key):
			continue
		var ex: ActionExecutor = _executors[key]
		if not ex.is_running() or ex.action == null or ex.action.telegraph == null:
			continue
		if int(_opened_serial.get(key, -1)) == ex.run_serial:
			continue
		var cue: TelegraphCue = ex.action.telegraph
		var first: float = ex.action.first_active_time()
		if first < 0.0:
			continue
		var open_at: float = maxf(first - cue.lead_time, 0.0)
		if ex.time < open_at or ex.time >= first:
			# Past the first active frame without a poll in the window (a very
			# short lead): nothing to open for this action.
			if ex.time >= first:
				_opened_serial[key] = ex.run_serial
			continue
		_opened_serial[key] = ex.run_serial
		_open[key] = {"serial": ex.run_serial, "cue": cue, "action_id": ex.action.action_id, "opened_at": open_at, "first_active": first}
		events.append({"kind": KIND_OPEN, "actor_id": key, "cue": cue, "action_id": ex.action.action_id})
	return events


# The cue as the `EventBus.telegraph_started` dictionary. `lead_time` is what
# is left of the lead in action seconds; "tracked" tells listeners that
# `EventBus.telegraph_ended` will close it.
static func cue_payload(cue: TelegraphCue, action_id: StringName, seconds_left: float) -> Dictionary:
	return {
		"action_id": action_id,
		"danger": int(cue.danger),
		"lead_time": seconds_left,
		"strength": cue.strength,
		"glow": cue.glow,
		"audio_event": cue.audio_event,
		"tracked": true,
	}


# Action seconds left before the first active frame of `actor_id`'s open
# telegraph (0 when none is open).
func lead_left(actor_id: StringName) -> float:
	if not _open.has(actor_id) or not _executors.has(actor_id):
		return 0.0
	var entry: Dictionary = _open[actor_id]
	var ex: ActionExecutor = _executors[actor_id]
	var first: float = entry["first_active"]
	return maxf(first - ex.time, 0.0)
