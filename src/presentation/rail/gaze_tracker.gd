class_name GazeTracker
extends RefCounted
# What the player is looking at and for how long (S5.7): a ray from the eye
# against each object's sphere, and a dwell timer. Looking away drains the
# timer rather than dropping it, so a shaky hand does not start over. An object
# that has just acted stays quiet until the gaze has left it.

# The sphere of the object already looked at is this much larger, so the gaze
# does not flicker on its edge.
const STICKY: float = 1.25
# The timer drains this many times faster than it fills.
const DRAIN: float = 2.0

var target: RailObjectDef = null
# Seconds looked at.
var progress: float = 0.0

var _looking: bool = false
var _spent: RailObjectDef = null


func reset() -> void:
	target = null
	progress = 0.0
	_looking = false
	_spent = null


# The nearest object the ray from `eye` along `forward` (a unit vector) passes
# through, within its max distance. blocked(eye, object) -> bool hides an
# object behind a wall.
func pick(eye: Vector3, forward: Vector3, objects: Array[RailObjectDef], blocked: Callable = Callable()) -> RailObjectDef:
	var best: RailObjectDef = null
	var best_along: float = INF
	for o: RailObjectDef in objects:
		var to: Vector3 = o.position - eye
		var along: float = to.dot(forward)
		if along <= 0.0 or along > o.max_distance or along >= best_along:
			continue
		var reach: float = o.radius * (STICKY if o == target else 1.0)
		if (to - forward * along).length() > reach:
			continue
		if blocked.is_valid() and bool(blocked.call(eye, o)):
			continue
		best = o
		best_along = along
	return best


# Advances the timer for the object now looked at (null = none). Returns the
# object when its dwell completes, once.
func update(delta: float, seen: RailObjectDef) -> RailObjectDef:
	_looking = seen != null
	if seen == null:
		progress = maxf(progress - delta * DRAIN, 0.0)
		if progress <= 0.0:
			target = null
			_spent = null
		return null
	if seen != target:
		target = seen
		progress = 0.0
		_spent = null
	if target == _spent:
		return null
	progress = minf(progress + delta, target.dwell)
	if progress >= target.dwell - 0.0001:
		_spent = target
		return target
	return null


# The player selects what they are looking at, without waiting.
func confirm() -> RailObjectDef:
	if not _looking or target == null or target == _spent:
		return null
	progress = target.dwell
	_spent = target
	return target


# True while the gaze is on an object that can still act.
func is_on_target() -> bool:
	return _looking and target != null and target != _spent


func fraction() -> float:
	if target == null or target == _spent or target.dwell <= 0.0:
		return 0.0
	return clampf(progress / target.dwell, 0.0, 1.0)
