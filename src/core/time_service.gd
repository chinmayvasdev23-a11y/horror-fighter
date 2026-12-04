extends Node
# Autoload "TimeService": owns Engine.time_scale (technical design §3.2).
# Use request()/release() for global slow motion or dilation. Per-actor
# hit-stop lives in CombatClock and never comes through here.

signal scale_changed(scale: float)

const PRIORITY_DEBUG: int = 900
const PRIORITY_CINEMATIC: int = 500
const PRIORITY_GAMEPLAY: int = 100

var stack: TimeScaleStack = TimeScaleStack.new()
var _applied: float = 1.0
var _last_usec: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_last_usec = Time.get_ticks_usec()


func request(id: StringName, scale: float, priority: int = PRIORITY_GAMEPLAY, duration: float = -1.0) -> void:
	stack.request(id, scale, priority, duration)
	_apply()


func release(id: StringName) -> void:
	stack.release(id)
	_apply()


func current_scale() -> float:
	return _applied


func _process(_delta: float) -> void:
	# Durations run on real time, independent of the scale being applied
	# (a request for scale 0 must still be able to expire).
	var now: int = Time.get_ticks_usec()
	var real_dt: float = float(now - _last_usec) / 1000000.0
	_last_usec = now
	stack.tick(minf(real_dt, 0.25))
	_apply()


func _apply() -> void:
	var scale: float = stack.effective_scale()
	if not is_equal_approx(scale, _applied):
		_applied = scale
		Engine.time_scale = scale
		scale_changed.emit(scale)
