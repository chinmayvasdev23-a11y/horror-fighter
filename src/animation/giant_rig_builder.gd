class_name GiantRigBuilder
extends RefCounted
# Adds the giant procedural-animation stack to a mannequin (build plan S2.9,
# TD 8.8): DeadBlendModifier first, then GiantLegIKModifier, then
# AngularLimitModifier. The spine is bent through SplineSpine by whoever
# drives the pose; it needs no node here.
# Hurt capsules follow the adjusted bones automatically because
# SkeletonSockets samples the final bone poses after all modifiers ran.
# Works for L and XL bodies (D-29). A serpent colossus (seg_0 present, no
# legs) gets a SerpentChainModifier on its spine segments instead of leg IK.

const LEG_THIGHS := ["thigh_l", "thigh_r"]
const LEG_SHINS := ["shin_l", "shin_r"]
const LEG_FEET := ["foot_l", "foot_r"]


# Returns {"skeleton", "dead_blend", "leg_ik", "angular_limit"} (plus
# "serpent" on serpent bodies, where leg_ik is null), or an empty Dictionary
# when the mannequin has no skeleton. Pass add_dead_blend = false when a dead
# blend modifier is already first under the skeleton (MannequinSetup).
static func setup(mannequin: Node3D, add_dead_blend: bool = true) -> Dictionary:
	var skeleton: Skeleton3D = MannequinFactory.skeleton_of(mannequin)
	if skeleton == null:
		return {}
	var dead_blend: DeadBlendModifier = null
	if add_dead_blend:
		dead_blend = DeadBlendModifier.new()
		dead_blend.name = "DeadBlend"
		skeleton.add_child(dead_blend)
	if skeleton.find_bone(MannequinRig.segment_bone(0)) >= 0:
		var serpent: SerpentChainModifier = SerpentChainModifier.new()
		serpent.name = "SerpentChain"
		serpent.segment_bones = segment_bones_of(skeleton)
		var first: int = skeleton.find_bone(MannequinRig.segment_bone(0))
		var tail: int = skeleton.find_bone(MannequinRig.SEGMENT_TIP)
		serpent.min_height = skeleton.get_bone_global_rest(tail).origin.y if tail >= 0 else 0.0
		serpent.min_height = minf(serpent.min_height, skeleton.get_bone_global_rest(first).origin.y)
		skeleton.add_child(serpent)
		var limit: AngularLimitModifier = AngularLimitModifier.new()
		limit.name = "AngularLimit"
		limit.bones = serpent.segment_bones
		skeleton.add_child(limit)
		return {"skeleton": skeleton, "dead_blend": dead_blend, "leg_ik": null, "serpent": serpent, "angular_limit": limit}
	var leg_ik: GiantLegIKModifier = GiantLegIKModifier.new()
	leg_ik.name = "GiantLegIK"
	leg_ik.thigh_bones = PackedStringArray(LEG_THIGHS)
	leg_ik.shin_bones = PackedStringArray(LEG_SHINS)
	leg_ik.foot_bones = PackedStringArray(LEG_FEET)
	leg_ik.pelvis_bone = "pelvis"
	skeleton.add_child(leg_ik)
	var angular_limit: AngularLimitModifier = AngularLimitModifier.new()
	angular_limit.name = "AngularLimit"
	# Only the IK legs; arms and torso follow the attack clips exactly.
	var legs: PackedStringArray = PackedStringArray(LEG_THIGHS)
	legs.append_array(PackedStringArray(LEG_SHINS))
	legs.append_array(PackedStringArray(LEG_FEET))
	angular_limit.bones = legs
	skeleton.add_child(angular_limit)
	return {
		"skeleton": skeleton,
		"dead_blend": dead_blend,
		"leg_ik": leg_ik,
		"angular_limit": angular_limit,
	}


static func segment_bones_of(skeleton: Skeleton3D) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var i: int = 0
	while skeleton.find_bone(MannequinRig.segment_bone(i)) >= 0:
		out.append(MannequinRig.segment_bone(i))
		i += 1
	if skeleton.find_bone(MannequinRig.SEGMENT_TIP) >= 0:
		out.append(MannequinRig.SEGMENT_TIP)
	return out
