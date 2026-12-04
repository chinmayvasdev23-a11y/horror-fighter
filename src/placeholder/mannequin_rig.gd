class_name MannequinRig
extends RefCounted
# Data for the placeholder mannequin skeleton (TD 8.9): bone names, parents,
# rest offsets and box sizes for a 1.8 m humanoid. Y is up and the character
# faces -Z, so its right side is +X (_r bones) and its left side is -X (_l).
# MannequinFactory scales these numbers to other heights and proportions.
# Bones are listed parents first so they can be added in order.
# Extra bones on other body types (D-34) follow fixed patterns:
#   many-armed: arm_<n>_<side>_<part> for pair n >= 1 (pair 0 is shoulder_l...),
#   floating robed: skirt_<n> strips hanging from the pelvis (the hover bone),
#   serpent colossus: seg_<n> spine segments from the pelvis back to the tail.

const BONES := [
	{"name": "pelvis", "parent": "", "offset": Vector3(0.0, 0.95, 0.0), "size": Vector3(0.32, 0.2, 0.2)},
	{"name": "spine", "parent": "pelvis", "offset": Vector3(0.0, 0.12, 0.0), "size": Vector3(0.3, 0.16, 0.19)},
	{"name": "chest", "parent": "spine", "offset": Vector3(0.0, 0.2, 0.0), "size": Vector3(0.38, 0.26, 0.22)},
	{"name": "neck", "parent": "chest", "offset": Vector3(0.0, 0.2, 0.0), "size": Vector3(0.08, 0.1, 0.08)},
	{"name": "head", "parent": "neck", "offset": Vector3(0.0, 0.1, 0.0), "size": Vector3(0.18, 0.22, 0.2)},
	{"name": "shoulder_l", "parent": "chest", "offset": Vector3(-0.1, 0.18, 0.0), "size": Vector3(0.12, 0.08, 0.08)},
	{"name": "upper_arm_l", "parent": "shoulder_l", "offset": Vector3(-0.12, -0.02, 0.0), "size": Vector3(0.08, 0.3, 0.08)},
	{"name": "forearm_l", "parent": "upper_arm_l", "offset": Vector3(-0.03, -0.28, 0.0), "size": Vector3(0.07, 0.28, 0.07)},
	{"name": "hand_l", "parent": "forearm_l", "offset": Vector3(-0.02, -0.26, 0.0), "size": Vector3(0.07, 0.1, 0.05)},
	{"name": "shoulder_r", "parent": "chest", "offset": Vector3(0.1, 0.18, 0.0), "size": Vector3(0.12, 0.08, 0.08)},
	{"name": "upper_arm_r", "parent": "shoulder_r", "offset": Vector3(0.12, -0.02, 0.0), "size": Vector3(0.08, 0.3, 0.08)},
	{"name": "forearm_r", "parent": "upper_arm_r", "offset": Vector3(0.03, -0.28, 0.0), "size": Vector3(0.07, 0.28, 0.07)},
	{"name": "hand_r", "parent": "forearm_r", "offset": Vector3(0.02, -0.26, 0.0), "size": Vector3(0.07, 0.1, 0.05)},
	{"name": "thigh_l", "parent": "pelvis", "offset": Vector3(-0.09, -0.05, 0.0), "size": Vector3(0.12, 0.44, 0.12)},
	{"name": "shin_l", "parent": "thigh_l", "offset": Vector3(0.0, -0.44, 0.0), "size": Vector3(0.09, 0.42, 0.09)},
	{"name": "foot_l", "parent": "shin_l", "offset": Vector3(0.0, -0.42, 0.0), "size": Vector3(0.1, 0.08, 0.26)},
	{"name": "thigh_r", "parent": "pelvis", "offset": Vector3(0.09, -0.05, 0.0), "size": Vector3(0.12, 0.44, 0.12)},
	{"name": "shin_r", "parent": "thigh_r", "offset": Vector3(0.0, -0.44, 0.0), "size": Vector3(0.09, 0.42, 0.09)},
	{"name": "foot_r", "parent": "shin_r", "offset": Vector3(0.0, -0.42, 0.0), "size": Vector3(0.1, 0.08, 0.26)},
	{"name": "weapon_base", "parent": "hand_r", "offset": Vector3(0.0, -0.05, -0.05), "size": Vector3(0.04, 0.04, 1.0)},
	{"name": "weapon_tip", "parent": "weapon_base", "offset": Vector3(0.0, 0.0, -1.0), "size": Vector3(0.02, 0.02, 0.02)},
]

# Bones other systems look up by name (weapon sweeps, camera, hurt capsules).
const SOCKETS := ["weapon_base", "weapon_tip", "head", "chest", "pelvis", "foot_l", "foot_r", "hand_l", "hand_r"]

const LEG_BONES := ["thigh_l", "shin_l", "foot_l", "thigh_r", "shin_r", "foot_r"]
const ARM_PARTS := ["shoulder", "upper_arm", "forearm", "hand"]
const HOVER_BONE := "pelvis"
# End point of a serpent spine (no box); the last segment aims at it.
const SEGMENT_TIP := "seg_tip"


static func arm_bone(pair: int, side: String, part: String) -> String:
	# Pair 0 is the standard arm (shoulder_l, upper_arm_l...).
	if pair == 0:
		return "%s_%s" % [part, side]
	return "arm_%d_%s_%s" % [pair, side, part]


static func arm_bones(pair: int, side: String) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for part: String in ARM_PARTS:
		out.append(arm_bone(pair, side, part))
	return out


static func segment_bone(index: int) -> String:
	return "seg_%d" % index


static func skirt_bone(index: int) -> String:
	return "skirt_%d" % index


static func entry(bone_name: String) -> Dictionary:
	for b: Dictionary in BONES:
		var n: String = b["name"]
		if n == bone_name:
			return b
	return {}


static func bone_names() -> PackedStringArray:
	var names: PackedStringArray = PackedStringArray()
	for b: Dictionary in BONES:
		var n: String = b["name"]
		names.append(n)
	return names


static func parent_of(bone_name: String) -> String:
	for b: Dictionary in BONES:
		var n: String = b["name"]
		if n == bone_name:
			var p: String = b["parent"]
			return p
	return ""
