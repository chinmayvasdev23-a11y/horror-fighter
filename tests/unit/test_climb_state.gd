extends TestCase
# S3.13: climbing a moving body (pure maths).


func _zone(id: StringName, connects: PackedStringArray = PackedStringArray()) -> ClimbZoneDef:
	var z: ClimbZoneDef = ClimbZoneDef.new()
	z.zone_id = id
	z.bone = &"spine"
	z.half_extents = Vector3(1.0, 2.0, 0.5)
	z.grip_cost = 10.0
	z.connects = connects
	return z


func test_riding_stays_attached_under_rotation_and_translation() -> void:
	var z: ClimbZoneDef = _zone(&"back")
	var climb: ClimbState = ClimbState.new()
	var start: Transform3D = Transform3D(Basis.IDENTITY, Vector3(0, 10, 0))
	climb.attach(z, start, Vector3(0.4, 10.5, 3.0))
	assert_true(climb.is_climbing())
	# Snapped onto the +Z face, at the nearest point.
	assert_vec_almost(climb.world_transform(start).origin, Vector3(0.4, 10.5, 0.5), 0.0001)
	# The body turns 90 degrees about up, tilts, and walks 5 m.
	var moved: Transform3D = Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.RIGHT, 0.3), Vector3(5, 12, -2))
	var expected: Vector3 = moved * Vector3(0.4, 0.5, 0.5)
	var ridden: Transform3D = climb.world_transform(moved)
	assert_vec_almost(ridden.origin, expected, 0.0001)
	# Same distance from the zone centre as before: still on the body.
	assert_almost(ridden.origin.distance_to(moved.origin), climb.world_transform(start).origin.distance_to(start.origin), 0.0001)
	# The climber's up follows the zone's up.
	assert_vec_almost(ridden.basis.y, moved.basis.orthonormalized().y, 0.0001)


func test_moving_stays_inside_the_zone() -> void:
	var z: ClimbZoneDef = _zone(&"back")
	z.grip_cost = 0.0
	var climb: ClimbState = ClimbState.new()
	climb.attach(z, Transform3D.IDENTITY, Vector3.ZERO)
	for i: int in 600:
		climb.step(Vector2(0.0, 1.0), 1.0 / 60.0)
	assert_almost(climb.local.y, 2.0, 0.0001, "stops at the top edge")
	for i: int in 120:
		climb.step(Vector2(-1.0, 0.0), 1.0 / 60.0)
	assert_almost(climb.local.x, -1.0, 0.0001, "stops at the side edge")
	assert_true(climb.is_climbing())


func test_grip_drains_and_the_climber_falls() -> void:
	var climb: ClimbState = ClimbState.new(100.0)
	climb.attach(_zone(&"arm"), Transform3D.IDENTITY, Vector3.ZERO)
	# 10 grip per second while holding still: 9.9 s holds.
	for i: int in 594:
		assert_eq(climb.step(Vector2.ZERO, 1.0 / 60.0), ClimbState.Result.HOLDING)
	assert_almost(climb.grip, 1.0, 0.01)
	var result: ClimbState.Result = ClimbState.Result.HOLDING
	for i: int in 10:
		result = climb.step(Vector2.ZERO, 1.0 / 60.0)
		if result != ClimbState.Result.HOLDING:
			break
	assert_eq(result, ClimbState.Result.FELL_STAMINA)
	assert_false(climb.is_climbing())


func test_moving_costs_more_grip_than_holding() -> void:
	var still: ClimbState = ClimbState.new()
	var moving: ClimbState = ClimbState.new()
	still.attach(_zone(&"a"), Transform3D.IDENTITY, Vector3.ZERO)
	moving.attach(_zone(&"a"), Transform3D.IDENTITY, Vector3.ZERO)
	still.step(Vector2.ZERO, 1.0)
	moving.step(Vector2(0.0, 0.5), 1.0)
	assert_almost(still.grip, 90.0, 0.0001)
	assert_almost(moving.grip, 85.0, 0.0001)


func test_rest_spot_refills_grip() -> void:
	var z: ClimbZoneDef = _zone(&"shoulder")
	z.rest_spot = true
	var climb: ClimbState = ClimbState.new()
	climb.grip = 20.0
	climb.attach(z, Transform3D.IDENTITY, Vector3.ZERO)
	climb.step(Vector2.ZERO, 2.0)
	assert_almost(climb.grip, 70.0, 0.0001)
	climb.step(Vector2.ZERO, 10.0)
	assert_almost(climb.grip, 100.0, 0.0001, "capped at max")
	climb.step(Vector2(1.0, 0.0), 1.0)
	assert_almost(climb.grip, 85.0, 0.0001, "moving on a rest spot still costs grip")


func test_shake_off_resolution() -> void:
	var z: ClimbZoneDef = _zone(&"back")
	var climb: ClimbState = ClimbState.new()
	climb.attach(z, Transform3D.IDENTITY, Vector3.ZERO)
	assert_eq(climb.shake(1.0), ClimbState.Result.HOLDING, "a normal shake costs 30 grip")
	assert_almost(climb.grip, 70.0, 0.0001)
	assert_eq(climb.shake(2.0), ClimbState.Result.HOLDING)
	assert_almost(climb.grip, 10.0, 0.0001)
	assert_eq(climb.shake(0.5), ClimbState.Result.SHAKEN_OFF, "15 beats the 10 left")
	assert_false(climb.is_climbing())
	assert_eq(climb.shake(1.0), ClimbState.Result.NOT_CLIMBING)


func test_shake_resistance_scales_the_cost() -> void:
	var z: ClimbZoneDef = _zone(&"spike")
	z.shake_resistance = 2.0
	var climb: ClimbState = ClimbState.new()
	climb.attach(z, Transform3D.IDENTITY, Vector3.ZERO)
	climb.shake(2.0)
	assert_almost(climb.grip, 70.0, 0.0001)


func test_jump_only_between_connected_zones() -> void:
	var back: ClimbZoneDef = _zone(&"back", PackedStringArray(["head"]))
	var head: ClimbZoneDef = _zone(&"head")
	var leg: ClimbZoneDef = _zone(&"leg")
	var back_world: Transform3D = Transform3D(Basis.IDENTITY, Vector3(0, 10, 0))
	var head_world: Transform3D = Transform3D(Basis.IDENTITY, Vector3(0, 13, 0))
	var climb: ClimbState = ClimbState.new()
	climb.attach(back, back_world, Vector3(0, 12, 1))
	assert_false(climb.can_jump_to(leg), "not linked")
	assert_false(climb.jump_to(leg, back_world, Transform3D.IDENTITY))
	assert_eq(climb.zone, back)
	assert_true(climb.jump_to(head, back_world, head_world))
	assert_eq(climb.zone, head)
	assert_almost(climb.grip, 90.0, 0.0001, "a jump costs grip")
	# Landed at the nearest point of the head zone's face (its bottom edge).
	assert_vec_almost(climb.world_transform(head_world).origin, Vector3(0, 12, 0.5), 0.0001)
	# The link works both ways.
	assert_true(climb.can_jump_to(back))


func test_no_jump_without_grip() -> void:
	var back: ClimbZoneDef = _zone(&"back", PackedStringArray(["head"]))
	var head: ClimbZoneDef = _zone(&"head")
	var climb: ClimbState = ClimbState.new()
	climb.attach(back, Transform3D.IDENTITY, Vector3.ZERO)
	climb.grip = 5.0
	assert_false(climb.can_jump_to(head))


func test_weak_point_comes_from_the_zone() -> void:
	var z: ClimbZoneDef = _zone(&"head")
	z.weak_point_region = &"head"
	var climb: ClimbState = ClimbState.new()
	assert_eq(climb.weak_point_region(), &"")
	climb.attach(z, Transform3D.IDENTITY, Vector3.ZERO)
	assert_eq(climb.weak_point_region(), &"head")
