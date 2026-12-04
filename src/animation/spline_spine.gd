class_name SplineSpine
extends RefCounted
# Spline spine placeholder (build plan S2.9). Splits one spine bend across N
# bones by weight so the chain curves smoothly instead of hinging at one
# bone. For rotations about a single axis the parts compose back to the total.


# Bone i receives slerp(IDENTITY, total, weights[i] / sum). Zero or negative
# weight sums fall back to equal shares.
static func distribute(total: Quaternion, weights: PackedFloat32Array) -> Array[Quaternion]:
	var result: Array[Quaternion] = []
	var count: int = weights.size()
	if count == 0:
		return result
	var sum: float = 0.0
	for w: float in weights:
		sum += maxf(w, 0.0)
	for w: float in weights:
		var share: float = 1.0 / float(count)
		if sum > 0.0000001:
			share = maxf(w, 0.0) / sum
		result.append(Quaternion.IDENTITY.slerp(total, share))
	return result
