extends TestCase

# ScaleFraming (S3.14): framing by tier, overhead pitch, lock break.

const PLAYER_HEIGHT: float = 1.8
const ASPECT: float = 16.0 / 9.0


func request(tier: int, target: Vector3) -> ScaleFraming.Request:
	# The player stands at the origin facing -Z, toward the target.
	var r: ScaleFraming.Request = ScaleFraming.Request.new()
	r.player_feet = Vector3.ZERO
	r.player_height = PLAYER_HEIGHT
	r.target = target
	r.tier = tier
	r.yaw = atan2(-target.x, -target.z) if Vector2(target.x, target.z).length() > 0.05 else 0.0
	r.aspect = ASPECT
	return r


func check_view(r: ScaleFraming.Request, res: ScaleFraming.Result, label: String, feet_too: bool = true) -> void:
	# Recomputes the camera from the result, independently of the solver's
	# own bookkeeping, and checks what it sees.
	var anchor: Vector3 = r.player_feet + Vector3(0.0, r.anchor_height + res.raise, 0.0)
	var cam: Vector3 = ScaleFraming.camera_position(anchor, r.yaw, res.pitch, res.arm, r.shoulder)
	var basis: Basis = ScaleFraming.camera_basis(r.yaw, res.pitch)
	var feet: float = ScaleFraming.off_frame_deg(cam, basis, r.player_feet, res.fov_deg, r.aspect)
	var waist: float = ScaleFraming.off_frame_deg(cam, basis, r.player_feet + Vector3(0.0, PLAYER_HEIGHT * 0.5, 0.0), res.fov_deg, r.aspect)
	var head: float = ScaleFraming.off_frame_deg(cam, basis, r.player_feet + Vector3(0.0, PLAYER_HEIGHT, 0.0), res.fov_deg, r.aspect)
	var target: float = ScaleFraming.off_frame_deg(cam, basis, r.target, res.fov_deg, r.aspect)
	if feet_too:
		assert_almost(feet, 0.0, 0.0001, "%s: player's feet in frame" % label)
	assert_almost(waist, 0.0, 0.0001, "%s: player's waist in frame" % label)
	assert_true(cam.y >= r.player_feet.y + r.floor_clearance - 0.0001, "%s: camera above the floor" % label)
	assert_almost(head, 0.0, 0.0001, "%s: player's head in frame" % label)
	assert_true(target <= res.max_off_deg + 0.0001, "%s: target %.1f deg out, limit %.1f" % [label, target, res.max_off_deg])
	assert_true(res.within_limits(), "%s: within limits" % label)


func test_profiles_grow_with_tier() -> void:
	var last_pull: float = -1.0
	for tier: int in 4:
		var p: Dictionary = ScaleFraming.profile(tier)
		var pull: float = p["max_pullback"]
		assert_gt(pull, last_pull - 0.0001, "tier %d pulls back at least as far" % tier)
		last_pull = pull
	var s: Dictionary = ScaleFraming.profile(BossDefinition.ScaleTier.S)
	var xl: Dictionary = ScaleFraming.profile(BossDefinition.ScaleTier.XL)
	assert_almost(s["max_off_deg"], 0.0, 0.0001, "small targets are always framed")
	assert_gt(xl["max_pullback"], 5.0, "XL pulls back wide")
	assert_eq(ScaleFraming.profile(9), xl, "out-of-range tiers clamp")


func test_off_frame_inside_beside_and_behind() -> void:
	var b: Basis = Basis.IDENTITY
	assert_almost(ScaleFraming.off_frame_deg(Vector3.ZERO, b, Vector3(0, 0, -5), 70.0, ASPECT), 0.0)
	assert_gt(ScaleFraming.off_frame_deg(Vector3.ZERO, b, Vector3(0, 10, -5), 70.0, ASPECT), 20.0, "far above the top edge")
	assert_gt(ScaleFraming.off_frame_deg(Vector3.ZERO, b, Vector3(0, 0, 5), 70.0, ASPECT), 89.0, "behind")
	var wide: float = ScaleFraming.off_frame_deg(Vector3.ZERO, b, Vector3(6, 0, -5), 70.0, ASPECT)
	var narrow: float = ScaleFraming.off_frame_deg(Vector3.ZERO, b, Vector3(6, 0, -5), 70.0, 1.0)
	assert_lt(wide, narrow, "a wider screen frames more to the side")


func test_small_target_keeps_the_ordinary_lock_on() -> void:
	var r: ScaleFraming.Request = request(BossDefinition.ScaleTier.S, Vector3(0, 1.3, -3))
	var res: ScaleFraming.Result = ScaleFraming.solve(r)
	var elevation: float = ScaleFraming.elevation_deg(Vector3(0, r.anchor_height, 0), r.target)
	assert_almost(rad_to_deg(res.pitch), ScaleFraming.preferred_pitch_deg(r.default_pitch_deg, elevation), 0.0001, "preferred pitch")
	assert_almost(res.arm, r.arm, 0.0001, "no pull-back")
	assert_almost(res.raise, 0.0)
	assert_almost(res.fov_deg, r.base_fov_deg)
	check_view(r, res, "humanoid at 3 m")


func test_framing_keeps_both_in_view_for_set_sizes() -> void:
	# [tier, boss height, lock point as a share of height, distances]
	var cases: Array = [
		[BossDefinition.ScaleTier.S, 2.4, 0.6, [2.0, 4.0, 8.0]],
		[BossDefinition.ScaleTier.M, 4.5, 0.8, [2.5, 5.0, 10.0]],
		[BossDefinition.ScaleTier.L, 9.0, 0.6, [3.0, 6.0, 12.0]],
		[BossDefinition.ScaleTier.L, 9.0, 1.0, [4.0, 8.0, 14.0]],
		[BossDefinition.ScaleTier.XL, 30.0, 0.6, [8.0, 14.0, 24.0]],
		[BossDefinition.ScaleTier.XL, 30.0, 1.0, [12.0, 18.0, 26.0]],
	]
	for c: Array in cases:
		var tier: int = c[0]
		var height_m: float = c[1]
		var share: float = c[2]
		var distances: Array = c[3]
		for d: float in distances:
			var r: ScaleFraming.Request = request(tier, Vector3(0.0, height_m * share, -d))
			var res: ScaleFraming.Result = ScaleFraming.solve(r)
			check_view(r, res, "tier %s, %.0f m point at %.0f m" % [BossDefinition.ScaleTier.keys()[tier], height_m * share, d])


func test_xl_pulls_back_raises_and_widens() -> void:
	var r: ScaleFraming.Request = request(BossDefinition.ScaleTier.XL, Vector3(0, 18, -10))
	var res: ScaleFraming.Result = ScaleFraming.solve(r)
	assert_gt(res.arm, r.arm + 2.0, "wide pull-back")
	assert_gt(res.raise, 1.0, "anchor raised")
	assert_gt(res.fov_deg, r.base_fov_deg + 10.0, "wider field of view")
	var l: ScaleFraming.Result = ScaleFraming.solve(request(BossDefinition.ScaleTier.L, Vector3(0, 5, -6)))
	assert_lt(l.arm, res.arm, "L pulls back less than XL")
	assert_gt(l.arm, r.arm, "L pulls back")


func test_xl_target_off_screen_is_limited() -> void:
	# At a colossus's feet its head cannot be framed with the player; the
	# solver gets as close as it can within the tier's limit.
	var r: ScaleFraming.Request = request(BossDefinition.ScaleTier.XL, Vector3(0, 30, -3))
	var res: ScaleFraming.Result = ScaleFraming.solve(r)
	assert_almost(res.player_off_deg, 0.0, 0.0001, "the player stays framed")
	assert_lt(res.target_off_deg, 45.0, "the head is never far outside")


func test_overhead_target_widens_pitch_downward() -> void:
	assert_almost(ScaleFraming.pitch_min_for(0.0, -15.0), -15.0)
	assert_almost(ScaleFraming.pitch_min_for(ScaleFraming.OVERHEAD_START_DEG, -15.0), -15.0)
	assert_almost(ScaleFraming.pitch_min_for(ScaleFraming.OVERHEAD_FULL_DEG, -15.0), ScaleFraming.OVERHEAD_PITCH_MIN_DEG)
	assert_almost(ScaleFraming.pitch_min_for(89.0, -15.0), ScaleFraming.OVERHEAD_PITCH_MIN_DEG, 0.0001, "no further")
	var mid: float = ScaleFraming.pitch_min_for(45.0, -15.0)
	assert_between(mid, ScaleFraming.OVERHEAD_PITCH_MIN_DEG, -15.0, "widens gradually")


func test_ceiling_crawler_overhead_is_framed_from_below() -> void:
	# A crawler on a 5 m ceiling, nearly above the player.
	var r: ScaleFraming.Request = request(BossDefinition.ScaleTier.S, Vector3(0, 4.6, -1.5))
	var res: ScaleFraming.Result = ScaleFraming.solve(r)
	assert_lt(rad_to_deg(res.pitch), r.pitch_min_deg - 1.0, "the camera lowers past the normal clamp and looks up")
	check_view(r, res, "ceiling crawler")


func test_lock_breaks_on_distance_not_pitch() -> void:
	var anchor: Vector3 = Vector3(0, 1.5, 0)
	assert_true(ScaleFraming.lock_holds(anchor, Vector3(0, 12, 0.5), 40.0), "straight overhead keeps the lock")
	assert_true(ScaleFraming.lock_holds(anchor, Vector3(0, 1.5, -30), 40.0))
	assert_false(ScaleFraming.lock_holds(anchor, Vector3(0, 1.5, -41), 40.0), "too far")
	assert_false(ScaleFraming.lock_holds(anchor, Vector3(0, 42, -10), 40.0), "height counts toward distance")
