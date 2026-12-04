extends TestCase
# Tests for HitFlinch and ReactionLayerModifier (S2.7). The hit direction is
# the direction the blow travels; the upper body leans along it.

const HIT_FROM_PLUS_X := Vector3(-1.0, 0.0, 0.0)


func _angle_deg(q: Quaternion) -> float:
	return rad_to_deg(q.get_angle())


func test_identity_before_start_and_after_duration() -> void:
	var f: HitFlinch = HitFlinch.new()
	assert_false(f.is_active())
	assert_almost(_angle_deg(f.rotation_for(&"head", Basis.IDENTITY)), 0.0, 0.0001)
	f.start(HIT_FROM_PLUS_X, 1.0)
	assert_true(f.is_active())
	f.advance(0.3)
	assert_false(f.is_active())
	assert_almost(_angle_deg(f.rotation_for(&"head", Basis.IDENTITY)), 0.0, 0.0001)


func test_peak_head_angle() -> void:
	var f: HitFlinch = HitFlinch.new()
	f.start(HIT_FROM_PLUS_X, 1.0)
	f.advance(0.06)
	assert_almost(_angle_deg(f.rotation_for(&"head", Basis.IDENTITY)), 18.0 * 0.25, 0.05)
	assert_almost(_angle_deg(f.rotation_for(&"spine", Basis.IDENTITY)), 18.0 * 0.30, 0.05)
	assert_almost(_angle_deg(f.rotation_for(&"neck", Basis.IDENTITY)), 18.0 * 0.15, 0.05)
	var g: HitFlinch = HitFlinch.new()
	g.start(HIT_FROM_PLUS_X, 0.5)
	g.advance(0.06)
	assert_almost(_angle_deg(g.rotation_for(&"head", Basis.IDENTITY)), 18.0 * 0.5 * 0.25, 0.05)


func test_unweighted_bone_is_identity() -> void:
	var f: HitFlinch = HitFlinch.new()
	f.start(HIT_FROM_PLUS_X, 1.0)
	f.advance(0.06)
	assert_almost(_angle_deg(f.rotation_for(&"hand_l", Basis.IDENTITY)), 0.0, 0.0001)


func test_turns_away_from_hit() -> void:
	var f: HitFlinch = HitFlinch.new()
	# Blow from +X travels toward -X: the head's up axis tips toward -X.
	f.start(HIT_FROM_PLUS_X, 1.0)
	f.advance(0.06)
	var up: Vector3 = f.rotation_for(&"head", Basis.IDENTITY) * Vector3.UP
	assert_lt(up.x, -0.01)
	assert_almost(up.z, 0.0, 0.0001)
	# Blow from -Z travels toward +Z: the head's up axis tips toward +Z.
	var g: HitFlinch = HitFlinch.new()
	g.start(Vector3(0.0, 0.0, 1.0), 1.0)
	g.advance(0.06)
	var up_z: Vector3 = g.rotation_for(&"head", Basis.IDENTITY) * Vector3.UP
	assert_gt(up_z.z, 0.01)


func test_character_basis_is_respected() -> void:
	var f: HitFlinch = HitFlinch.new()
	f.start(HIT_FROM_PLUS_X, 1.0)
	f.advance(0.06)
	# Character turned 90 degrees about Y: the world -X blow is local +Z or -Z.
	var basis: Basis = Basis(Vector3.UP, deg_to_rad(90.0))
	var local_up: Vector3 = f.rotation_for(&"head", basis) * Vector3.UP
	var world_up: Vector3 = basis * local_up
	assert_lt(world_up.x, -0.01)


func test_restart_does_not_pop() -> void:
	var f: HitFlinch = HitFlinch.new()
	f.start(HIT_FROM_PLUS_X, 1.0)
	f.advance(0.06 + 0.05)
	var before: float = _angle_deg(f.rotation_for(&"head", Basis.IDENTITY))
	f.start(HIT_FROM_PLUS_X, 1.0)
	var right_after: float = _angle_deg(f.rotation_for(&"head", Basis.IDENTITY))
	assert_almost(right_after, before, 0.05)
	f.advance(0.004)
	var next: float = _angle_deg(f.rotation_for(&"head", Basis.IDENTITY))
	assert_almost(next, before, 0.5)
	assert_true(f.is_active())
	f.advance(0.3)
	assert_false(f.is_active())


func test_react_tiers() -> void:
	var m: ReactionLayerModifier = ReactionLayerModifier.new()
	assert_true(m.react(HitFeel.Reaction.LIGHT, HIT_FROM_PLUS_X))
	assert_false(m.react(HitFeel.Reaction.HEAVY, HIT_FROM_PLUS_X))
	assert_false(m.react(HitFeel.Reaction.CRITICAL, HIT_FROM_PLUS_X))
	assert_false(m.react(HitFeel.Reaction.NONE, HIT_FROM_PLUS_X))
	m.free()


func test_hitstop_queues_then_starts() -> void:
	var m: ReactionLayerModifier = ReactionLayerModifier.new()
	m.time_scale = 0.0
	assert_true(m.react(HitFeel.Reaction.LIGHT, HIT_FROM_PLUS_X))
	assert_true(m.is_pending())
	m.step(0.1)
	m.step(0.1)
	assert_false(m.flinch().is_active())
	assert_true(m.is_pending())
	m.time_scale = 1.0
	m.step(0.06)
	assert_false(m.is_pending())
	assert_true(m.flinch().is_active())
	assert_almost(_angle_deg(m.flinch().rotation_for(&"head", Basis.IDENTITY)), 18.0 * 0.25, 0.05)
	m.time_scale = 0.0
	var frozen: float = _angle_deg(m.flinch().rotation_for(&"head", Basis.IDENTITY))
	m.step(0.1)
	assert_almost(_angle_deg(m.flinch().rotation_for(&"head", Basis.IDENTITY)), frozen, 0.0001)
	m.time_scale = 1.0
	m.step(0.3)
	assert_false(m.flinch().is_active())
	m.free()
