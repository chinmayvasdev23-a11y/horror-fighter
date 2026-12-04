class_name DeterministicRng
extends RefCounted
# Seeded random numbers for gameplay decisions (technical design §3.4).
# A run seed derives encounter seeds, so a replayed attempt with the same
# inputs makes the same AI choices. Presentation-only randomness (particles,
# sound variation) must use a separate instance so it never shifts gameplay
# rolls.

var seed_value: int = 0

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(initial_seed: int = 0) -> void:
	reseed(initial_seed)


static func derive(parent_seed: int, parts: Array) -> int:
	var key: Array = [parent_seed]
	key.append_array(parts)
	return hash(key)


func reseed(new_seed: int) -> void:
	seed_value = new_seed
	_rng.seed = new_seed


func get_state() -> int:
	return _rng.state


func set_state(state: int) -> void:
	_rng.state = state


func next_float() -> float:
	return _rng.randf()


func float_range(from: float, to: float) -> float:
	return _rng.randf_range(from, to)


func int_range(from: int, to: int) -> int:
	return _rng.randi_range(from, to)


func chance(probability: float) -> bool:
	if probability <= 0.0:
		return false
	if probability >= 1.0:
		return true
	return _rng.randf() < probability


func pick_weighted(weights: PackedFloat32Array) -> int:
	# Returns an index chosen in proportion to its weight, or -1 when every
	# weight is zero or negative.
	var total: float = 0.0
	for w: float in weights:
		if w > 0.0:
			total += w
	if total <= 0.0:
		return -1
	var roll: float = _rng.randf() * total
	var last_valid: int = -1
	for i: int in weights.size():
		var w: float = weights[i]
		if w <= 0.0:
			continue
		last_valid = i
		if roll < w:
			return i
		roll -= w
	return last_valid


func shuffle(items: Array) -> void:
	# Fisher-Yates using this generator (Array.shuffle() uses the global one).
	for i: int in range(items.size() - 1, 0, -1):
		var j: int = _rng.randi_range(0, i)
		var tmp: Variant = items[i]
		items[i] = items[j]
		items[j] = tmp
