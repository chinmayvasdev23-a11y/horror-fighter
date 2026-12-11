class_name HapticPlayer
extends RefCounted
# Plays haptic patterns and the two continuous effects (low-HP heartbeat,
# climbing grip) and returns the motor levels for each frame. Pure logic: the
# HapticsDirector sends the result to the pads. Time is real time, not the
# fighter's clock, so hit-stop does not stretch a rumble.

const MAX_VOICES: int = 4
# A pattern may start this much after its sound (B2: 25-75 ms).
const MAX_DELAY: float = 0.075
const HEARTBEAT_HP_THRESHOLD: float = 0.3
const HEARTBEAT_SLOW_INTERVAL: float = 1.0
const HEARTBEAT_FAST_INTERVAL: float = 0.5
const GRIP_BASE: float = 0.1
const GRIP_STRAIN: float = 0.2

# comfort/haptics: scales everything; 0 turns the rumble off.
var master: float = 1.0
# comfort/heartbeat_haptics
var heartbeat_enabled: bool = true

var _voices: Array[Dictionary] = []
var _hp_ratio: float = 1.0
var _beat_timer: float = 0.0
var _grip: float = -1.0


func play(pattern: HapticPattern, strength: float = 1.0, delay: float = 0.0) -> bool:
	# False when the rumble is off or every voice is busy with louder patterns.
	if pattern == null or master <= 0.0:
		return false
	var voice: Dictionary = {"pattern": pattern, "time": -clampf(delay, 0.0, MAX_DELAY), "strength": clampf(strength, 0.0, 1.0)}
	for i: int in _voices.size():
		var old: HapticPattern = _voices[i]["pattern"]
		if old.id == pattern.id:
			_voices[i] = voice
			return true
	if _voices.size() >= MAX_VOICES:
		var weakest: int = 0
		for i: int in _voices.size():
			var a: HapticPattern = _voices[i]["pattern"]
			var b: HapticPattern = _voices[weakest]["pattern"]
			if a.priority < b.priority:
				weakest = i
		var weakest_pattern: HapticPattern = _voices[weakest]["pattern"]
		if weakest_pattern.priority > pattern.priority:
			return false
		_voices.remove_at(weakest)
	_voices.append(voice)
	return true


func voice_count() -> int:
	return _voices.size()


# Player health, 0-1. The heartbeat runs below HEARTBEAT_HP_THRESHOLD while
# alive, faster as health falls.
func set_hp_ratio(ratio: float) -> void:
	_hp_ratio = clampf(ratio, 0.0, 1.0)


func heartbeat_active() -> bool:
	return heartbeat_enabled and master > 0.0 and _hp_ratio > 0.0 and _hp_ratio < HEARTBEAT_HP_THRESHOLD


func heartbeat_interval() -> float:
	var low: float = 1.0 - clampf(_hp_ratio / HEARTBEAT_HP_THRESHOLD, 0.0, 1.0)
	return lerpf(HEARTBEAT_SLOW_INTERVAL, HEARTBEAT_FAST_INTERVAL, low)


# Climbing grip: a steady low rumble, stronger with strain (0-1). Negative
# (the default) means not climbing.
func set_grip(strain: float) -> void:
	_grip = -1.0 if strain < 0.0 else clampf(strain, 0.0, 1.0)


func clear() -> void:
	_voices.clear()
	_beat_timer = 0.0
	_grip = -1.0


# Advances by real seconds and returns (weak, strong) motor levels, 0-1.
func tick(real_dt: float) -> Vector2:
	if master <= 0.0:
		_voices.clear()
		_beat_timer = 0.0
		return Vector2.ZERO
	if heartbeat_active():
		_beat_timer -= real_dt
		if _beat_timer <= 0.0:
			var closeness: float = 1.0 - _hp_ratio / HEARTBEAT_HP_THRESHOLD
			play(HapticPatterns.heartbeat_beat(), lerpf(0.5, 1.0, closeness))
			_beat_timer = heartbeat_interval()
	else:
		_beat_timer = 0.0
	var out: Vector2 = Vector2.ZERO
	var alive: Array[Dictionary] = []
	for voice: Dictionary in _voices:
		var pattern: HapticPattern = voice["pattern"]
		var t: float = voice["time"]
		var strength: float = voice["strength"]
		var level: Vector2 = pattern.sample(t) if t >= 0.0 else Vector2.ZERO
		out.x = maxf(out.x, level.x * strength)
		out.y = maxf(out.y, level.y * strength)
		t += real_dt
		if t < pattern.duration():
			voice["time"] = t
			alive.append(voice)
	_voices = alive
	if _grip >= 0.0:
		out.x = maxf(out.x, GRIP_BASE + GRIP_STRAIN * _grip)
	return Vector2(clampf(out.x * master, 0.0, 1.0), clampf(out.y * master, 0.0, 1.0))
