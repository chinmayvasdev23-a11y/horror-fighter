extends TestCase
# SurfaceCrawler (S2.10): body alignment, smooth edges from floor to wall to
# ceiling in a box room, staying on the surface, and the drop attack.
# The room is analytic: floor y = 0 (normal +Y), back wall z = -5 (normal +Z)
# and ceiling y = 4 (normal -Y), all spanning x, z in [-5, 5] and y in [0, 4].

const DT: float = 1.0 / 60.0
const PLANES := [
	{"point": Vector3(0.0, 0.0, 0.0), "normal": Vector3(0.0, 1.0, 0.0)},
	{"point": Vector3(0.0, 0.0, -5.0), "normal": Vector3(0.0, 0.0, 1.0)},
	{"point": Vector3(0.0, 4.0, 0.0), "normal": Vector3(0.0, -1.0, 0.0)},
]


static func room_ray(from: Vector3, to: Vector3) -> Dictionary:
	var best_t: float = INF
	var best: Dictionary = {}
	var d: Vector3 = to - from
	for plane: Dictionary in PLANES:
		var n: Vector3 = plane["normal"]
		var p0: Vector3 = plane["point"]
		var denom: float = d.dot(n)
		if denom >= -0.000001:
			continue
		var t: float = (p0 - from).dot(n) / denom
		if t < 0.0 or t > 1.0 or t >= best_t:
			continue
		var hit: Vector3 = from + d * t
		if hit.x < -5.01 or hit.x > 5.01 or hit.y < -0.01 or hit.y > 4.01 or hit.z < -5.01 or hit.z > 5.01:
			continue
		best_t = t
		best = {"position": hit, "normal": n}
	return best


# Samples {point, tangent, up} every `step` metres along floor, wall, ceiling.
func _room_path(step: float) -> Array[Dictionary]:
	var legs := [
		[Vector3(0.0, 0.0, 3.0), Vector3(0.0, 0.0, -5.0), Vector3.UP],
		[Vector3(0.0, 0.0, -5.0), Vector3(0.0, 4.0, -5.0), Vector3.BACK],
		[Vector3(0.0, 4.0, -5.0), Vector3(0.0, 4.0, 3.0), Vector3.DOWN],
	]
	var out: Array[Dictionary] = []
	for leg: Array in legs:
		var a: Vector3 = leg[0]
		var b: Vector3 = leg[1]
		var up: Vector3 = leg[2]
		var length: float = a.distance_to(b)
		var steps: int = int(ceil(length / step))
		for i: int in steps:
			out.append({"point": a.lerp(b, float(i) / float(steps)), "tangent": (b - a).normalized(), "up": up})
	return out


func _crawler() -> SurfaceCrawler:
	var c: SurfaceCrawler = SurfaceCrawler.new()
	c.raycast = room_ray
	c.turn_rate_deg = 300.0
	return c


func test_classify_and_align() -> void:
	assert_eq(SurfaceCrawler.classify(Vector3.UP), SurfaceCrawler.Surface.FLOOR)
	assert_eq(SurfaceCrawler.classify(Vector3.BACK), SurfaceCrawler.Surface.WALL)
	assert_eq(SurfaceCrawler.classify(Vector3.DOWN), SurfaceCrawler.Surface.CEILING)
	var b: Basis = SurfaceCrawler.align_basis(Vector3.BACK, Vector3(0.0, 1.0, 0.3))
	assert_vec_almost(b.y, Vector3.BACK)
	assert_vec_almost(-b.z, Vector3.UP, 0.0001, "forward is the hint on the wall plane")
	assert_almost(b.determinant(), 1.0, 0.0001, "a proper rotation")
	var parallel: Basis = SurfaceCrawler.align_basis(Vector3.UP, Vector3.UP)
	assert_almost(parallel.determinant(), 1.0, 0.0001)


func test_turn_toward_is_limited() -> void:
	var v: Vector3 = SurfaceCrawler.turn_toward(Vector3.UP, Vector3.BACK, deg_to_rad(10.0))
	assert_almost(rad_to_deg(v.angle_to(Vector3.UP)), 10.0, 0.01)
	var flipped: Vector3 = SurfaceCrawler.turn_toward(Vector3.UP, Vector3.DOWN, deg_to_rad(30.0))
	assert_almost(rad_to_deg(flipped.angle_to(Vector3.UP)), 30.0, 0.01, "opposite vectors still turn")


func test_crawls_floor_wall_ceiling_smoothly() -> void:
	var c: SurfaceCrawler = _crawler()
	var path: Array[Dictionary] = _room_path(2.5 * DT)
	c.place(path[0]["point"], path[0]["up"], path[0]["tangent"])
	var max_step: float = deg_to_rad(c.turn_rate_deg) * DT + 0.0001
	var previous_up: Vector3 = c.up
	var seen_wall: bool = false
	var seen_ceiling: bool = false
	for i: int in path.size():
		var s: Dictionary = path[i]
		c.follow(s["point"], s["tangent"], s["up"], DT)
		assert_true(c.up.angle_to(previous_up) <= max_step, "step %d turns at most the turn rate" % i)
		previous_up = c.up
		var off_surface: float = minf(absf(c.position.y), minf(absf(c.position.z + 5.0), absf(c.position.y - 4.0)))
		assert_lt(off_surface, 0.01, "step %d stays on a surface" % i)
		var b: Basis = c.basis()
		assert_almost(b.determinant(), 1.0, 0.001)
		var point: Vector3 = s["point"]
		if absf(point.y - 2.0) < 0.05 and absf(point.z + 5.0) < 0.01:
			assert_gt(c.up.dot(Vector3.BACK), 0.99, "aligned to the wall halfway up")
			seen_wall = true
		if absf(point.z + 1.0) < 0.05 and point.y > 3.99:
			assert_gt(c.up.dot(Vector3.DOWN), 0.99, "aligned to the ceiling")
			assert_eq(c.surface(), SurfaceCrawler.Surface.CEILING)
			seen_ceiling = true
		if absf(point.z - 1.0) < 0.05 and point.y < 0.01:
			assert_gt(c.up.dot(Vector3.UP), 0.99, "upright on the floor before the wall")
	assert_true(seen_wall)
	assert_true(seen_ceiling)


func test_turns_before_reaching_the_wall() -> void:
	var c: SurfaceCrawler = _crawler()
	c.place(Vector3(0.0, 0.0, -4.5), Vector3.UP, Vector3.FORWARD)
	c.follow(Vector3(0.0, 0.0, -4.5), Vector3.FORWARD, Vector3.UP, DT)
	assert_gt(c.up.angle_to(Vector3.UP), 0.01, "the wall ahead starts the turn")


func test_drop_from_ceiling_lands_on_floor() -> void:
	var c: SurfaceCrawler = _crawler()
	c.place(Vector3(0.0, 4.0, 0.0), Vector3.DOWN, Vector3.FORWARD)
	assert_true(c.can_drop_onto(Vector3(0.3, 0.0, 0.5)))
	assert_false(c.can_drop_onto(Vector3(4.0, 0.0, 0.0)), "too far to the side")
	var landed_at: Array[Vector3] = []
	c.landed.connect(func(p: Vector3) -> void: landed_at.append(p))
	assert_true(c.begin_drop())
	assert_false(c.begin_drop(), "already falling")
	for i: int in 120:
		c.step_drop(DT)
		if c.state == SurfaceCrawler.State.CRAWLING:
			break
	assert_eq(c.state, SurfaceCrawler.State.CRAWLING)
	assert_eq(landed_at.size(), 1)
	assert_almost(c.position.y, 0.0, 0.001)
	assert_gt(c.up.dot(Vector3.UP), 0.99)
	assert_false(c.can_drop_onto(Vector3(0.0, -1.0, 0.0)), "no drop from the floor")


func test_limb_target_keeps_animated_height() -> void:
	var target: Vector3 = SurfaceCrawler.limb_target(Vector3(0.5, 3.8, 0.0), Vector3(0.0, 4.0, 0.0), Vector3.DOWN, Vector3(0.5, 4.0, 0.0))
	assert_vec_almost(target, Vector3(0.5, 3.8, 0.0), 0.0001, "a raised hand stays raised below the ceiling")
	var planted: Vector3 = SurfaceCrawler.limb_target(Vector3(0.5, 4.1, 0.0), Vector3(0.0, 4.0, 0.0), Vector3.DOWN, Vector3(0.5, 4.0, 0.0))
	assert_vec_almost(planted, Vector3(0.5, 4.0, 0.0), 0.0001, "a tip through the surface is put on it")
