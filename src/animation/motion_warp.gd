class_name MotionWarp
extends RefCounted
# Motion warping (D-13, technical design §8.4): inside an action's
# WarpWindow, the actor's movement is bent toward its target so the action
# ends stop_distance away from it. Limits: at most max_distance of warped
# travel per action, and no warping when the target is more than
# switch_off_angle_deg off the actor's forward direction (a dodged lunge
# stays dodged). Positions are flattened to the floor plane.


static func velocity(from: Vector3, forward: Vector3, target: Vector3, window: WarpWindow, action_time: float, travelled: float) -> Dictionary:
	# Returns {"active": bool, "velocity": Vector3, "direction": Vector3}.
	var none: Dictionary = {"active": false, "velocity": Vector3.ZERO, "direction": forward}
	if window == null or not window.contains(action_time):
		return none
	var remaining_time: float = window.end - action_time
	if remaining_time <= 0.0001:
		return none
	var to_target: Vector3 = target - from
	to_target.y = 0.0
	var dist: float = to_target.length()
	if dist < 0.0001:
		return none
	var dir: Vector3 = to_target / dist
	var fwd: Vector3 = Vector3(forward.x, 0.0, forward.z)
	if fwd.length_squared() > 0.000001 and rad_to_deg(fwd.normalized().angle_to(dir)) > window.switch_off_angle_deg:
		return none
	var need: float = maxf(0.0, dist - window.stop_distance)
	var budget: float = maxf(0.0, window.max_distance - travelled)
	var travel: float = minf(need, budget)
	return {"active": true, "velocity": dir * (travel / remaining_time), "direction": dir}
