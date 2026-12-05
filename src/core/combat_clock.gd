class_name CombatClock
extends RefCounted
# Per-actor clock (D-03, technical design §3.2).
# advance(real_dt) returns the actor's scaled delta after hit-stop freeze,
# slow motion and the base scale. Freeze and slow durations count real time,
# so a 50 ms hit-stop is 50 ms at any frame rate. Hit-stop never touches
# Engine.time_scale: the world keeps moving while the two fighters freeze.

var base_scale: float = 1.0
# Set only by the cinematic lock (S3.7) on bystanders while a special or a
# clash runs, and put back to 1 at its exit. Kept apart from base_scale so a
# change to base_scale during the lock (a trio speeding up when one falls)
# survives the exit.
var lock_scale: float = 1.0
var local_time: float = 0.0
var frozen_time_total: float = 0.0

var _freeze_left: float = 0.0
var _slow_left: float = 0.0
var _slow_scale: float = 1.0


func freeze(seconds: float) -> void:
	# Overlapping freezes do not stack; the longer one wins.
	_freeze_left = maxf(_freeze_left, maxf(seconds, 0.0))


func slow(scale: float, seconds: float) -> void:
	_slow_scale = clampf(scale, 0.0, 1.0)
	_slow_left = maxf(_slow_left, maxf(seconds, 0.0))


func clear() -> void:
	_freeze_left = 0.0
	_slow_left = 0.0
	_slow_scale = 1.0


func is_frozen() -> bool:
	return _freeze_left > 0.0


func freeze_remaining() -> float:
	return _freeze_left


func is_slowed() -> bool:
	return _slow_left > 0.0


func current_scale() -> float:
	# Playback speed for presentation: 0 while frozen, the slow scale while
	# slowed, otherwise 1; always multiplied by base_scale and lock_scale.
	if _freeze_left > 0.0:
		return 0.0
	var s: float = _slow_scale if _slow_left > 0.0 else 1.0
	return s * base_scale * lock_scale


func advance(real_dt: float) -> float:
	var remaining: float = maxf(real_dt, 0.0)
	if _freeze_left > 0.0:
		var frozen: float = minf(_freeze_left, remaining)
		_freeze_left -= frozen
		if _freeze_left < 1e-6:
			_freeze_left = 0.0
		remaining -= frozen
		frozen_time_total += frozen
	var scaled: float = 0.0
	if remaining > 0.0 and _slow_left > 0.0:
		var slowed: float = minf(_slow_left, remaining)
		var scale_used: float = _slow_scale
		_slow_left -= slowed
		if _slow_left < 1e-6:
			_slow_left = 0.0
			_slow_scale = 1.0
		scaled += slowed * scale_used
		remaining -= slowed
	scaled += remaining
	scaled *= base_scale * lock_scale
	local_time += scaled
	return scaled
