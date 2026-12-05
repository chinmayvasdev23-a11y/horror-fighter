class_name AttackTokens
extends RefCounted
# The attack-token director of a fight (S3.8, D-32): only `capacity` boss
# actors may attack at once. A BossBrain asks for a token before it commits to
# an attack and gives it back when the attack reaches its recovery (the move
# and its chained follow-ups are over), or when the plan is dropped (stagger,
# posture break, cinematic, phase change, death). Asking again while holding
# one is free. Holders are fighter ids; nothing keeps a reference to a fighter.

var capacity: int = 1

var _holders: Array[StringName] = []


func _init(count: int = 1) -> void:
	capacity = maxi(count, 1)


# True when the actor holds a token after this call.
func request_token(actor_id: StringName) -> bool:
	if _holders.has(actor_id):
		return true
	if _holders.size() >= capacity:
		return false
	_holders.append(actor_id)
	return true


func release_token(actor_id: StringName) -> void:
	_holders.erase(actor_id)


func has_token(actor_id: StringName) -> bool:
	return _holders.has(actor_id)


func holders() -> Array[StringName]:
	return _holders.duplicate()


func clear() -> void:
	_holders.clear()
