class_name FlashMonitor
extends RefCounted
# Measures flashes in what is actually drawn (S4.7): feed it the average
# relative luminance of each frame (or of the flashing region) and it counts
# general flashes in the last second the way the W3C text for WCAG 2.3.1
# does. Used by tests, by the capture tools that check bot fights, and as a
# safety net for the distortion shader. FlashLimiter decides what may be
# requested; this checks what came out.
#
# A transition is the change between adjacent peaks and valleys of the
# luminance over time. It counts when it is 0.10 or more (of the 0-1 range)
# and its darker end is below 0.80. A flash is two counted, opposing
# transitions in a row (up then down, or down then up). A transition that is
# too small or too bright breaks the chain.

const MIN_CHANGE: float = 0.10
const DARKER_BELOW: float = 0.80
const WINDOW: float = 1.0
# A move against the run smaller than this does not turn it (sensor noise,
# a slow fade with tiny wobble).
const NOISE: float = 0.005

var _started: bool = false
# Direction of the current run: +1 rising, -1 falling, 0 not yet known.
var _direction: int = 0
# Where the current run began (the last valley or peak) and its furthest
# point so far, with the time it reached it.
var _run_start: float = 0.0
var _extreme: float = 0.0
var _extreme_time: float = 0.0
# Finished transitions: {"time": end time, "dir": +1, -1, or 0 when too small
# to count, which breaks the chain}.
var _transitions: Array[Dictionary] = []


func add_sample(time: float, luminance: float) -> void:
	var value: float = clampf(luminance, 0.0, 1.0)
	if not _started:
		_started = true
		_run_start = value
		_extreme = value
		_extreme_time = time
		return
	if _direction == 0:
		if absf(value - _run_start) >= NOISE:
			_direction = 1 if value > _run_start else -1
			_extreme = value
			_extreme_time = time
		return
	var beyond: float = (value - _extreme) * float(_direction)
	if beyond > 0.0:
		# The time is when the extreme was first reached, not the end of a
		# plateau, so a transition is dated where it happened.
		_extreme = value
		_extreme_time = time
	elif beyond == 0.0:
		pass
	elif absf(value - _extreme) >= NOISE:
		_transitions.append(_transition_of(_run_start, _extreme, _extreme_time))
		_run_start = _extreme
		_direction = -_direction
		_extreme = value
		_extreme_time = time
	_forget_before(time - WINDOW)


func transitions_in_window(time: float) -> int:
	# The longest chain of counted, opposing transitions that ended in the last
	# second, including the run still in progress. Two make one flash.
	var list: Array[Dictionary] = _transitions.duplicate()
	if _started and _direction != 0:
		list.append(_transition_of(_run_start, _extreme, _extreme_time))
	var best: int = 0
	var chain: int = 0
	var previous_dir: int = 0
	var oldest: float = time - WINDOW
	for entry: Dictionary in list:
		var end: float = entry["time"]
		if end <= oldest:
			continue
		var dir: int = entry["dir"]
		if dir == 0:
			chain = 0
		elif previous_dir != 0 and dir == -previous_dir:
			chain += 1
		else:
			chain = 1
		previous_dir = dir
		best = maxi(best, chain)
	return best


func flashes_in_window(time: float) -> int:
	# Whole flashes (pairs of transitions) in the last second.
	return transitions_in_window(time) >> 1


func exceeds(time: float, max_flashes: int = 3) -> bool:
	# True when the last second holds more than max_flashes whole flashes. A
	# half flash at the edge of the window (the tail of one that began before
	# it) is not a flash of its own.
	return flashes_in_window(time) > max_flashes


func reset() -> void:
	_started = false
	_direction = 0
	_transitions.clear()


func _transition_of(from_value: float, to_value: float, end_time: float) -> Dictionary:
	var change: float = to_value - from_value
	var counted: bool = absf(change) >= MIN_CHANGE and minf(from_value, to_value) < DARKER_BELOW
	var dir: int = 0
	if counted:
		dir = 1 if change > 0.0 else -1
	return {"time": end_time, "dir": dir}


func _forget_before(oldest: float) -> void:
	while not _transitions.is_empty() and float(_transitions[0]["time"]) <= oldest:
		_transitions.remove_at(0)
