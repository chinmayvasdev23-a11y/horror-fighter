class_name SweepEvaluator
extends RefCounted
# Evaluates procedural sweeps (see SweptVolume) at progress u in [0, 1]
# through the active window. Results are in the actor's local space:
# forward is -Z, up is +Y, positive angles turn toward the actor's left.


static func eased(sweep: SweptVolume, u: float) -> float:
	return ease(clampf(u, 0.0, 1.0), sweep.ease_curve)


static func local_capsule(sweep: SweptVolume, u: float) -> PackedVector3Array:
	var e: float = eased(sweep, u)
	match sweep.mode:
		SweptVolume.Mode.ARC:
			var angle: float = deg_to_rad(lerpf(sweep.start_angle_deg, sweep.end_angle_deg, e))
			var h: float = lerpf(sweep.height, sweep.end_height, e)
			var arc_dir: Vector3 = Vector3(-sin(angle), 0.0, -cos(angle))
			var up: Vector3 = Vector3(0.0, h, 0.0)
			return PackedVector3Array([up + arc_dir * sweep.inner_radius, up + arc_dir * sweep.outer_radius])
		SweptVolume.Mode.THRUST:
			var tip: Vector3 = sweep.start_offset.lerp(sweep.end_offset, e)
			var travel: Vector3 = sweep.end_offset - sweep.start_offset
			var thrust_dir: Vector3 = travel.normalized() if travel.length_squared() > 0.000001 else Vector3.FORWARD
			return PackedVector3Array([tip - thrust_dir * sweep.blade_length, tip])
		SweptVolume.Mode.SLAM:
			var elevation: float = deg_to_rad(lerpf(sweep.start_angle_deg, sweep.end_angle_deg, e))
			var slam_dir: Vector3 = Vector3(0.0, sin(elevation), -cos(elevation))
			var pivot: Vector3 = Vector3(0.0, sweep.height, 0.0)
			return PackedVector3Array([pivot + slam_dir * sweep.inner_radius, pivot + slam_dir * sweep.outer_radius])
		SweptVolume.Mode.SHOCKWAVE:
			var radius: float = shockwave_radius(sweep, u)
			return PackedVector3Array([Vector3.ZERO, Vector3(radius, 0.0, 0.0)])
	return PackedVector3Array([Vector3.ZERO, Vector3.ZERO])


static func shockwave_radius(sweep: SweptVolume, u: float) -> float:
	return lerpf(sweep.inner_radius, sweep.outer_radius, eased(sweep, u))


static func world_capsule(sweep: SweptVolume, u: float, xform: Transform3D) -> PackedVector3Array:
	var local: PackedVector3Array = local_capsule(sweep, u)
	return PackedVector3Array([xform * local[0], xform * local[1]])
