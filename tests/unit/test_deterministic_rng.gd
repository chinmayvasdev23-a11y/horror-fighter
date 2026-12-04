extends TestCase


func test_same_seed_same_sequence() -> void:
	var a: DeterministicRng = DeterministicRng.new(1234)
	var b: DeterministicRng = DeterministicRng.new(1234)
	for i: int in 20:
		assert_eq(a.int_range(0, 1000), b.int_range(0, 1000))


func test_state_round_trip() -> void:
	var a: DeterministicRng = DeterministicRng.new(99)
	a.next_float()
	var state: int = a.get_state()
	var expected: float = a.next_float()
	a.set_state(state)
	assert_almost(a.next_float(), expected)


func test_derive_is_stable_and_distinct() -> void:
	var s1: int = DeterministicRng.derive(42, [&"boss_a", 1])
	var s2: int = DeterministicRng.derive(42, [&"boss_a", 1])
	var s3: int = DeterministicRng.derive(42, [&"boss_a", 2])
	assert_eq(s1, s2)
	assert_ne(s1, s3)


func test_pick_weighted_respects_zero_weights() -> void:
	var r: DeterministicRng = DeterministicRng.new(7)
	var weights: PackedFloat32Array = PackedFloat32Array([0.0, 1.0, 0.0])
	for i: int in 50:
		assert_eq(r.pick_weighted(weights), 1)
	assert_eq(r.pick_weighted(PackedFloat32Array([0.0, 0.0])), -1)


func test_pick_weighted_distribution() -> void:
	var r: DeterministicRng = DeterministicRng.new(11)
	var counts: Array[int] = [0, 0]
	for i: int in 4000:
		counts[r.pick_weighted(PackedFloat32Array([1.0, 3.0]))] += 1
	assert_between(float(counts[1]) / 4000.0, 0.70, 0.80)


func test_chance_edges() -> void:
	var r: DeterministicRng = DeterministicRng.new(5)
	assert_false(r.chance(0.0))
	assert_true(r.chance(1.0))


func test_shuffle_is_permutation() -> void:
	var r: DeterministicRng = DeterministicRng.new(3)
	var items: Array = [1, 2, 3, 4, 5, 6]
	r.shuffle(items)
	items.sort()
	assert_eq(items, [1, 2, 3, 4, 5, 6])
