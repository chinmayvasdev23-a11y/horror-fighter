class_name ScaleFraming
extends RefCounted
# Lock-on framing by boss scale tier (D-29, technical design §9, S3.14). Pure:
# CameraRig asks it where to put the camera, tests check the answers.
#
# The rig orbits the player: the camera sits on an arm of length `arm` behind
# an anchor above the player, turned by yaw and pitch (pitch > 0 looks down
# from above, < 0 looks up from below). solve() searches pitch and arm length
# for the view that keeps the player's head and waist and the locked point in
# frame, with the camera above the floor; the player's feet are kept in frame
# when that costs little. It prefers the normal lock-on pitch and arm:
#   S, M   the usual lock-on; M pulls back a little.
#   L      pulls back and raises the anchor.
#   XL     a wide pull-back; the target may sit off-screen by at most
#          max_off_deg when no view can show both.
# Overhead targets (a ceiling crawler, a hovering boss, a colossus head) widen
# the pitch range downward, so the camera lowers and looks up instead of
# stopping at the normal clamp; the arm may shorten so the camera stays above
# the floor while it looks up. Locks never break at the pitch clamp, only on
# distance (lock_holds).

# Comfort margin: points count as framed inside this share of the half-FOV.
const FRAME_INSET: float = 0.9
const PITCH_STEP_DEG: float = 2.0
const ARM_STEPS: int = 8
# The arm may shorten to this share of its length (never below MIN_ARM) to
# look up at an overhead target without going through the floor.
const ARM_SHORTEN: float = 0.45
const MIN_ARM: float = 1.6
# Target elevation (seen from the anchor) at which the pitch range starts and
# finishes widening downward.
const OVERHEAD_START_DEG: float = 30.0
const OVERHEAD_FULL_DEG: float = 60.0
const OVERHEAD_PITCH_MIN_DEG: float = -60.0
# Cost weights of solve(): breaking the frame is far worse than moving away
# from the preferred pitch or lengthening the arm.
const COST_OFF_FRAME: float = 100.0
const COST_FEET: float = 2.0
const COST_TARGET_EDGE: float = 0.5
const COST_PITCH: float = 0.05
const COST_ARM: float = 0.1

# Per tier: extra arm at least and at most (m), anchor raise (m), FOV bonus
# (degrees) and how far the target may sit outside the frame (degrees).
const PROFILES := [
	{"min_pullback": 0.0, "max_pullback": 0.0, "raise": 0.0, "fov_bonus": 0.0, "max_off_deg": 0.0},
	{"min_pullback": 0.0, "max_pullback": 0.8, "raise": 0.1, "fov_bonus": 3.0, "max_off_deg": 0.0},
	{"min_pullback": 0.8, "max_pullback": 3.5, "raise": 0.6, "fov_bonus": 10.0, "max_off_deg": 4.0},
	{"min_pullback": 2.5, "max_pullback": 10.0, "raise": 1.4, "fov_bonus": 14.0, "max_off_deg": 10.0},
]


static func profile(tier: int) -> Dictionary:
	var at: int = clampi(tier, 0, PROFILES.size() - 1)
	var p: Dictionary = PROFILES[at]
	return p


static func camera_basis(yaw: float, pitch: float) -> Basis:
	return Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -pitch)


static func camera_position(anchor: Vector3, yaw: float, pitch: float, arm: float, shoulder: float) -> Vector3:
	return anchor + camera_basis(yaw, pitch) * Vector3(shoulder, 0.0, arm)


static func off_frame_deg(cam_pos: Vector3, cam_basis: Basis, point: Vector3, vfov_deg: float, aspect: float) -> float:
	# How many degrees the point lies outside the (inset) frame; 0 inside.
	# Points behind the camera count as 90 degrees out or more.
	var local: Vector3 = cam_basis.transposed() * (point - cam_pos)
	var depth: float = -local.z
	var half_v: float = deg_to_rad(vfov_deg * 0.5) * FRAME_INSET
	var half_h: float = atan(tan(deg_to_rad(vfov_deg * 0.5)) * aspect) * FRAME_INSET
	if depth <= 0.001:
		return 90.0 + rad_to_deg(atan2(-depth, Vector2(local.x, local.y).length() + 0.001))
	var v: float = absf(atan2(local.y, depth)) - half_v
	var h: float = absf(atan2(local.x, depth)) - half_h
	return rad_to_deg(maxf(maxf(v, h), 0.0))


static func elevation_deg(anchor: Vector3, target: Vector3) -> float:
	# Angle of the target above (positive) or below the anchor's horizon.
	var to: Vector3 = target - anchor
	return rad_to_deg(atan2(to.y, maxf(Vector2(to.x, to.z).length(), 0.001)))


static func pitch_min_for(target_elevation_deg: float, normal_min_deg: float) -> float:
	# Lower pitch limit: the normal clamp, widening toward
	# OVERHEAD_PITCH_MIN_DEG as the target climbs overhead.
	var t: float = clampf((target_elevation_deg - OVERHEAD_START_DEG) / (OVERHEAD_FULL_DEG - OVERHEAD_START_DEG), 0.0, 1.0)
	return lerpf(normal_min_deg, minf(OVERHEAD_PITCH_MIN_DEG, normal_min_deg), t)


static func preferred_pitch_deg(default_pitch_deg: float, target_elevation_deg: float) -> float:
	# The ordinary lock-on bias: tilt toward a tall target by half its
	# elevation (the rig's behaviour before S3.14).
	return default_pitch_deg - target_elevation_deg * 0.5


# Everything solve() needs about the rig and the fight. Distances in metres,
# angles in degrees.
class Request:
	extends RefCounted
	var player_feet: Vector3 = Vector3.ZERO
	var player_height: float = 1.8
	var anchor_height: float = 1.55
	var target: Vector3 = Vector3.ZERO
	var tier: int = 0
	var yaw: float = 0.0
	var arm: float = 4.2
	var shoulder: float = 0.3
	var default_pitch_deg: float = 12.0
	var pitch_min_deg: float = -15.0
	var pitch_max_deg: float = 35.0
	var base_fov_deg: float = 70.0
	var aspect: float = 16.0 / 9.0
	# The camera stays at least this far above the player's feet.
	var floor_clearance: float = 0.45


# What solve() found: pitch (radians, as the rig stores it), arm length,
# anchor raise, the FOV to use, and how far the target, the player's head and
# waist, and the player's feet sit out of frame in that view (0 = framed).
class Result:
	extends RefCounted
	var pitch: float = 0.0
	var arm: float = 0.0
	var raise: float = 0.0
	var fov_deg: float = 70.0
	var target_off_deg: float = 0.0
	var player_off_deg: float = 0.0
	var feet_off_deg: float = 0.0
	var max_off_deg: float = 0.0

	func within_limits() -> bool:
		return player_off_deg <= 0.0 and target_off_deg <= max_off_deg


static func solve(req: Request) -> Result:
	var prof: Dictionary = profile(req.tier)
	var raise_m: float = prof["raise"]
	var min_pull: float = prof["min_pullback"]
	var max_pull: float = prof["max_pullback"]
	var fov_bonus: float = prof["fov_bonus"]
	var max_off: float = prof["max_off_deg"]
	var anchor: Vector3 = req.player_feet + Vector3(0.0, req.anchor_height + raise_m, 0.0)
	var head: Vector3 = req.player_feet + Vector3(0.0, req.player_height, 0.0)
	var waist: Vector3 = req.player_feet + Vector3(0.0, req.player_height * 0.5, 0.0)
	var floor_y: float = req.player_feet.y + req.floor_clearance
	var fov: float = req.base_fov_deg + fov_bonus
	var elevation: float = elevation_deg(anchor, req.target)
	var low: float = pitch_min_for(elevation, req.pitch_min_deg)
	var high: float = req.pitch_max_deg
	var preferred: float = clampf(preferred_pitch_deg(req.default_pitch_deg, elevation), low, high)
	var preferred_arm: float = req.arm + min_pull
	var shortest: float = minf(maxf(req.arm * ARM_SHORTEN, MIN_ARM), req.arm)
	var arms: Array[float] = [preferred_arm]
	for a: int in ARM_STEPS:
		arms.append(lerpf(shortest, req.arm + max_pull, float(a) / float(ARM_STEPS - 1)))
	# The preferred pitch first, then the grid, so an exact preferred view
	# wins ties.
	var pitches: Array[float] = [preferred]
	var p: float = low
	while p <= high + 0.001:
		pitches.append(p)
		p += PITCH_STEP_DEG
	var best: Result = null
	var best_cost: float = INF
	for arm_len: float in arms:
		for pitch_deg: float in pitches:
			var pitch_rad: float = deg_to_rad(pitch_deg)
			var cam: Vector3 = camera_position(anchor, req.yaw, pitch_rad, arm_len, req.shoulder)
			if cam.y < floor_y:
				continue
			var basis: Basis = camera_basis(req.yaw, pitch_rad)
			var t_off: float = off_frame_deg(cam, basis, req.target, fov, req.aspect)
			var p_off: float = maxf(off_frame_deg(cam, basis, head, fov, req.aspect), off_frame_deg(cam, basis, waist, fov, req.aspect))
			var f_off: float = off_frame_deg(cam, basis, req.player_feet, fov, req.aspect)
			var cost: float = (COST_OFF_FRAME * (maxf(t_off - max_off, 0.0) + p_off)
					+ COST_FEET * f_off
					+ COST_TARGET_EDGE * t_off
					+ COST_PITCH * absf(pitch_deg - preferred)
					+ COST_ARM * absf(arm_len - preferred_arm))
			if cost < best_cost - 0.000001:
				best_cost = cost
				best = Result.new()
				best.pitch = pitch_rad
				best.arm = arm_len
				best.raise = raise_m
				best.fov_deg = fov
				best.target_off_deg = t_off
				best.player_off_deg = p_off
				best.feet_off_deg = f_off
				best.max_off_deg = max_off
				if best_cost <= 0.0:
					# The preferred view frames everything: nothing beats it.
					return best
	if best == null:
		# Every view was under the floor (a player standing in a pit): keep
		# the ordinary lock-on view.
		best = Result.new()
		best.pitch = deg_to_rad(preferred)
		best.arm = preferred_arm
		best.raise = raise_m
		best.fov_deg = fov
		best.max_off_deg = max_off
	return best


static func lock_holds(anchor: Vector3, target: Vector3, break_distance: float) -> bool:
	# A lock ends when the target is farther than break_distance in 3D, so a
	# target overhead counts its height. Elevation never ends a lock: the pitch
	# range widens instead (pitch_min_for), so a target straight above the
	# player stays locked.
	return anchor.distance_to(target) <= break_distance
