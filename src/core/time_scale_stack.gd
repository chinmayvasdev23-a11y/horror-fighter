class_name TimeScaleStack
extends RefCounted
# Prioritised global time-scale requests (technical design §3.2).
# Systems ask for a scale with a priority instead of writing
# Engine.time_scale directly; the highest priority active request wins
# (ties go to the most recent). Durations count real (unscaled) time.
# Menus pause with SceneTree.paused, not through this stack.

var _requests: Array[Dictionary] = []
var _serial: int = 0


func request(id: StringName, scale: float, priority: int = 0, duration: float = -1.0) -> void:
	release(id)
	_serial += 1
	_requests.append({
		"id": id,
		"scale": maxf(scale, 0.0),
		"priority": priority,
		"remaining": duration,
		"serial": _serial,
	})


func release(id: StringName) -> void:
	for i: int in range(_requests.size() - 1, -1, -1):
		if _requests[i]["id"] == id:
			_requests.remove_at(i)


func has_request(id: StringName) -> bool:
	for r: Dictionary in _requests:
		if r["id"] == id:
			return true
	return false


func clear() -> void:
	_requests.clear()


func tick(real_dt: float) -> void:
	for i: int in range(_requests.size() - 1, -1, -1):
		var remaining: float = _requests[i]["remaining"]
		if remaining < 0.0:
			continue
		remaining -= real_dt
		if remaining <= 0.0:
			_requests.remove_at(i)
		else:
			_requests[i]["remaining"] = remaining


func effective_scale() -> float:
	var best: Dictionary = {}
	for r: Dictionary in _requests:
		if best.is_empty():
			best = r
			continue
		var p: int = r["priority"]
		var bp: int = best["priority"]
		var s: int = r["serial"]
		var bs: int = best["serial"]
		if p > bp or (p == bp and s > bs):
			best = r
	if best.is_empty():
		return 1.0
	var scale: float = best["scale"]
	return scale
