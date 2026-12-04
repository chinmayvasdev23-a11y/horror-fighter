class_name HitHistory
extends RefCounted
# Per-action-instance record of who each hit group has struck (D-04): a group
# may hit a target at most max_hits times, and not again within
# rehit_cooldown seconds.

var _entries: Dictionary = {}


func clear() -> void:
	_entries.clear()


func can_hit(group: int, target_id: StringName, now: float, max_hits: int, cooldown: float) -> bool:
	var key: String = _key(group, target_id)
	if not _entries.has(key):
		return true
	var entry: Dictionary = _entries[key]
	var hits: int = entry["count"]
	var last: float = entry["last"]
	if hits >= max_hits:
		return false
	return now - last >= cooldown - 0.000001


func record(group: int, target_id: StringName, now: float) -> void:
	var key: String = _key(group, target_id)
	var previous: int = 0
	if _entries.has(key):
		previous = _entries[key]["count"]
	_entries[key] = {"count": previous + 1, "last": now}


func count(group: int, target_id: StringName) -> int:
	var key: String = _key(group, target_id)
	if not _entries.has(key):
		return 0
	return _entries[key]["count"]


func _key(group: int, target_id: StringName) -> String:
	return "%d|%s" % [group, target_id]
