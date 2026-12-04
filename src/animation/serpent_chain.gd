class_name SerpentChain
extends RefCounted
# Follow-the-leader spine for serpent colossi (build plan S2.9, D-34). Pure
# maths on world positions: the first joint is pinned to the anchor (the
# body), and every later joint is dragged toward where it was, kept at its
# segment length from the joint in front. A body that moves forward leaves
# the chain trailing behind it along the path it took, with no IK solve and
# no stretching. min_height keeps joints off the ground (the body's radius).


# joints: last frame's positions, front first (count = lengths.size() + 1).
# Returns the new positions; joints[0] becomes the anchor.
static func drag(anchor: Vector3, joints: PackedVector3Array, lengths: PackedFloat32Array, min_height: float = -INF) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	if joints.is_empty():
		return out
	out.resize(joints.size())
	out[0] = anchor
	for i: int in range(1, joints.size()):
		var front: Vector3 = out[i - 1]
		var length: float = lengths[i - 1] if i - 1 < lengths.size() else 1.0
		var d: Vector3 = joints[i] - front
		if d.length_squared() < 0.0000001:
			d = joints[i] - joints[i - 1]
		if d.length_squared() < 0.0000001:
			d = Vector3.BACK
		var p: Vector3 = front + d.normalized() * length
		if p.y < min_height:
			# Slide along the ground, keeping the segment length when possible.
			p.y = min_height
			var flat: Vector3 = p - front
			if flat.length_squared() > 0.0000001:
				p = front + flat.normalized() * length
				p.y = maxf(p.y, min_height)
		out[i] = p
	return out


static func lengths_of(joints: PackedVector3Array) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	for i: int in range(1, joints.size()):
		out.append(joints[i].distance_to(joints[i - 1]))
	return out
