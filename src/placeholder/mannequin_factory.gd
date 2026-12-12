class_name MannequinFactory
extends RefCounted
# Builds placeholder mannequins from MannequinRig data (TD 8.9, S2.1, D-34): a
# Node3D "Mannequin" holding a Skeleton3D "Skeleton" whose bones each carry a
# BoneAttachment3D with a box mesh (no skinning).
# Body types: humanoid, long_limbed (crawler), giant, floating_robed (no legs,
# skirt strips on a raised pelvis), many_armed (extra arm pairs) and colossus
# (giant proportions, or a serpent spine chain instead of legs).
# Every rig carries metadata on its root:
#   body_type   BossDefinition.BodyType
#   height      requested height in metres
#   sockets     PackedStringArray of MannequinRig.SOCKETS present on this body
#   arm_groups  Array of {group_id, side, bones} for arms that animate alone
#   climb_zones Array of {zone_id, bone, half_extents, connects, weak_point}
# Bones are built from "specs": {name, parent, offset, size, center, axis},
# all in metres; axis (optional) is the direction the box's length runs.

const _ARM_BONES := ["shoulder_l", "upper_arm_l", "forearm_l", "hand_l", "shoulder_r", "upper_arm_r", "forearm_r", "hand_r"]
const _LEG_BONES := ["pelvis", "thigh_l", "shin_l", "foot_l", "thigh_r", "shin_r", "foot_r"]
const _BASE_HEIGHT: float = 1.8
# Share of a humanoid's height from the pelvis to the top of the head.
const _UPPER_SHARE: float = 0.467
const DEFAULT_COLOR: Color = Color(0.8, 0.78, 0.72)
# The player's mannequin (S3.F3d): a darker slate blue, so the climber reads
# against a bone-white boss. With the same albedo, a climber's back and the
# climbed face share their normal and their shadow, so they drew in exactly
# the same grey and the climber vanished into the limb.
const PLAYER_COLOR: Color = Color(0.3, 0.4, 0.55)


static func humanoid(height: float = 1.8) -> Node3D:
	return build(height)


# The player's body: a humanoid in PLAYER_COLOR.
static func player(height: float = 1.8) -> Node3D:
	return build(height, 1.0, 1.0, PLAYER_COLOR)


static func giant(height: float = 9.0) -> Node3D:
	var rig: Node3D = build(height, 1.25)
	_set_meta(rig, BossDefinition.BodyType.GIANT, height, [])
	return rig


static func long_limbed(height: float = 2.6) -> Node3D:
	var rig: Node3D = build(height, 1.5, 1.2)
	_set_meta(rig, BossDefinition.BodyType.LONG_LIMBED, height, [])
	return rig


static func floating_robed(height: float = 2.4, strips: int = 8) -> Node3D:
	var scale: float = height / _BASE_HEIGHT
	var specs: Array[Dictionary] = _humanoid_specs(scale, 1.0, 1.0, false)
	var pelvis_y: float = height * (1.0 - _UPPER_SHARE)
	specs[0]["offset"] = Vector3(0.0, pelvis_y, 0.0)
	var hover_gap: float = height * 0.12
	var radius: float = 0.18 * scale
	var drop: float = 0.05 * scale
	var length: float = maxf(pelvis_y - drop - hover_gap, 0.1 * scale)
	for i: int in strips:
		var angle: float = TAU * float(i) / float(strips)
		specs.append({
			"name": MannequinRig.skirt_bone(i),
			"parent": MannequinRig.HOVER_BONE,
			"offset": Vector3(cos(angle) * radius, -drop, sin(angle) * radius),
			"size": Vector3(0.1 * scale, length, 0.03 * scale),
			"center": Vector3(0.0, -length * 0.5, 0.0),
		})
	var rig: Node3D = _assemble(specs, DEFAULT_COLOR)
	_set_meta(rig, BossDefinition.BodyType.FLOATING_ROBED, height, [])
	rig.set_meta(&"hover_gap", hover_gap)
	return rig


static func many_armed(height: float = 3.0, arm_pairs: int = 3) -> Node3D:
	var scale: float = height / _BASE_HEIGHT
	var specs: Array[Dictionary] = _humanoid_specs(scale, 1.0, 1.0, true)
	# The standard pair (pair 0) carries the weapon and animates with the
	# body; every extra pair is an arm group with its own driver (S2.3).
	var groups: Array[Dictionary] = []
	for pair: int in range(1, maxi(arm_pairs, 1)):
		var shrink: float = pow(0.9, float(pair))
		for side: String in ["r", "l"]:
			var side_sign: float = 1.0 if side == "r" else -1.0
			var parent: String = "chest"
			for part: String in MannequinRig.ARM_PARTS:
				var base: Dictionary = MannequinRig.entry("%s_%s" % [part, side])
				var offset: Vector3 = base["offset"]
				var size: Vector3 = base["size"]
				if part == "shoulder":
					offset = Vector3(0.1 * side_sign, 0.18 - 0.13 * float(pair), 0.02 * float(pair))
				var bone_name: String = MannequinRig.arm_bone(pair, side, part)
				var spec: Dictionary = {
					"name": bone_name,
					"parent": parent,
					"offset": offset * scale * (1.0 if part == "shoulder" else shrink),
					"size": Vector3(size.x * scale * shrink, size.y * scale * shrink, size.z * scale * shrink),
				}
				specs.append(spec)
				parent = bone_name
			groups.append({"group_id": StringName("arm_%d_%s" % [pair, side]), "side": side, "bones": MannequinRig.arm_bones(pair, side)})
	_fill_centers(specs)
	var rig: Node3D = _assemble(specs, DEFAULT_COLOR)
	_set_meta(rig, BossDefinition.BodyType.MANY_ARMED, height, [])
	rig.set_meta(&"arm_groups", groups)
	return rig


static func colossus(height: float = 30.0, segments: int = 0) -> Node3D:
	if segments <= 0:
		var rig: Node3D = build(height, 1.35)
		var zones: Array[Dictionary] = [
			_zone(&"left_shin", &"shin_l", Vector3(0.6, 1.6, 0.6), [&"left_thigh"], &""),
			_zone(&"left_thigh", &"thigh_l", Vector3(0.8, 1.8, 0.8), [&"left_shin", &"back"], &""),
			_zone(&"right_shin", &"shin_r", Vector3(0.6, 1.6, 0.6), [&"right_thigh"], &""),
			_zone(&"right_thigh", &"thigh_r", Vector3(0.8, 1.8, 0.8), [&"right_shin", &"back"], &""),
			_zone(&"back", &"chest", Vector3(1.6, 1.6, 0.4), [&"left_thigh", &"right_thigh", &"left_arm", &"right_arm", &"head"], &""),
			_zone(&"left_arm", &"upper_arm_l", Vector3(0.6, 2.0, 0.6), [&"back"], &""),
			_zone(&"right_arm", &"upper_arm_r", Vector3(0.6, 2.0, 0.6), [&"back"], &""),
			_zone(&"head", &"head", Vector3(0.9, 1.0, 0.9), [&"back"], &"head"),
		]
		_set_meta(rig, BossDefinition.BodyType.COLOSSUS, height, zones)
		rig.set_meta(&"segments", 0)
		return rig
	return _serpent_colossus(height, segments)


# Body by type, at the type's default height when height <= 0.
static func for_body(body_type: BossDefinition.BodyType, height: float = -1.0) -> Node3D:
	match body_type:
		BossDefinition.BodyType.LONG_LIMBED:
			return long_limbed(height if height > 0.0 else 2.6)
		BossDefinition.BodyType.GIANT:
			return giant(height if height > 0.0 else 9.0)
		BossDefinition.BodyType.FLOATING_ROBED:
			return floating_robed(height if height > 0.0 else 2.4)
		BossDefinition.BodyType.MANY_ARMED:
			return many_armed(height if height > 0.0 else 3.0)
		BossDefinition.BodyType.COLOSSUS:
			return colossus(height if height > 0.0 else 30.0)
	return humanoid(height if height > 0.0 else 1.8)


static func skeleton_of(rig: Node3D) -> Skeleton3D:
	return rig.get_node_or_null("Skeleton") as Skeleton3D


static func body_type_of(rig: Node3D) -> BossDefinition.BodyType:
	if rig.has_meta(&"body_type"):
		var t: int = rig.get_meta(&"body_type")
		return t as BossDefinition.BodyType
	return BossDefinition.BodyType.HUMANOID


static func sockets_of(rig: Node3D) -> PackedStringArray:
	if rig.has_meta(&"sockets"):
		var s: PackedStringArray = rig.get_meta(&"sockets")
		return s
	return PackedStringArray(MannequinRig.SOCKETS)


# ArmGroupDef resources for a many-armed rig (empty for other bodies).
static func arm_group_defs(rig: Node3D) -> Array[ArmGroupDef]:
	var out: Array[ArmGroupDef] = []
	if not rig.has_meta(&"arm_groups"):
		return out
	var groups: Array = rig.get_meta(&"arm_groups")
	for g: Dictionary in groups:
		var def: ArmGroupDef = ArmGroupDef.new()
		def.group_id = g["group_id"]
		def.side = g["side"]
		def.bones = g["bones"]
		out.append(def)
	return out


# ClimbZoneDef resources from a colossus rig's metadata, sized from the
# requested height (S3.13 uses them; S3.10 copies them into boss data).
static func climb_zone_defs(rig: Node3D) -> Array[ClimbZoneDef]:
	var out: Array[ClimbZoneDef] = []
	if not rig.has_meta(&"climb_zones"):
		return out
	var height: float = rig.get_meta(&"height", 30.0)
	var unit: float = height / 30.0
	var zones: Array = rig.get_meta(&"climb_zones")
	for z: Dictionary in zones:
		var def: ClimbZoneDef = ClimbZoneDef.new()
		def.zone_id = z["zone_id"]
		def.bone = z["bone"]
		var extents: Vector3 = z["half_extents"]
		def.half_extents = extents * unit
		var connects: PackedStringArray = PackedStringArray()
		var links: Array = z["connects"]
		for c: StringName in links:
			connects.append(String(c))
		def.connects = connects
		def.weak_point_region = z["weak_point"]
		out.append(def)
	return out


static func build(height: float = 1.8, arm_scale: float = 1.0, leg_scale: float = 1.0, color: Color = DEFAULT_COLOR) -> Node3D:
	var specs: Array[Dictionary] = _humanoid_specs(height / _BASE_HEIGHT, arm_scale, leg_scale, true)
	var rig: Node3D = _assemble(specs, color)
	_set_meta(rig, BossDefinition.BodyType.HUMANOID, height, [])
	return rig


# --- Specs ---------------------------------------------------------------------

static func _humanoid_specs(scale: float, arm_scale: float, leg_scale: float, with_legs: bool) -> Array[Dictionary]:
	var specs: Array[Dictionary] = []
	for b: Dictionary in MannequinRig.BONES:
		var bone_name: String = b["name"]
		if not with_legs and MannequinRig.LEG_BONES.has(bone_name):
			continue
		var size: Vector3 = b["size"]
		var group: float = _group_scale(bone_name, arm_scale, leg_scale)
		var box: Vector3 = size * scale
		if _is_limb(bone_name):
			box = Vector3(size.x * scale, size.y * scale * group, size.z * scale)
		var spec: Dictionary = {
			"name": bone_name,
			"parent": b["parent"],
			"offset": _scaled_offset(b, scale, arm_scale, leg_scale),
			"size": box,
		}
		if bone_name == "weapon_tip":
			spec["no_box"] = true
		specs.append(spec)
	_fill_centers(specs)
	return specs


static func _serpent_colossus(height: float, segments: int) -> Node3D:
	var scale: float = height / _BASE_HEIGHT
	var specs: Array[Dictionary] = _humanoid_specs(scale, 1.35, 1.0, false)
	var pelvis_y: float = height * (1.0 - _UPPER_SHARE)
	specs[0]["offset"] = Vector3(0.0, pelvis_y, 0.0)
	# The body descends from the pelvis to the ground in a quarter arc, then
	# runs straight back along +Z (behind the character, which faces -Z).
	var total: float = height * 1.6
	var seg_len: float = total / float(segments)
	var thick_front: float = 0.16 * scale
	var thick_tail: float = 0.05 * scale
	var points: Array[Vector3] = [Vector3(0.0, pelvis_y, 0.0)]
	var radius: float = maxf(pelvis_y - thick_front * 0.5, seg_len)
	var arc_len: float = radius * PI * 0.5
	for k: int in range(1, segments + 1):
		var s: float = seg_len * float(k)
		var p: Vector3
		if s <= arc_len:
			var a: float = s / radius
			p = Vector3(0.0, thick_front * 0.5 + radius * cos(a), radius * sin(a))
		else:
			p = Vector3(0.0, thick_front * 0.5, radius + (s - arc_len))
		points.append(p)
	var zones: Array[Dictionary] = []
	var parent: String = "pelvis"
	for k: int in segments:
		var bone_name: String = MannequinRig.segment_bone(k)
		var t: float = float(k) / float(maxi(segments - 1, 1))
		var thick: float = lerpf(thick_front, thick_tail, t)
		var dir: Vector3 = points[k + 1] - points[k]
		specs.append({
			"name": bone_name,
			"parent": parent,
			"offset": points[k] - points[k - 1] if k > 0 else Vector3.ZERO,
			"size": Vector3(thick, thick, dir.length()),
			"center": dir * 0.5,
			"axis": dir,
		})
		if k % 2 == 0:
			var links: Array[StringName] = []
			if k >= 2:
				links.append(StringName("seg_%d" % (k - 2)))
			else:
				links.append(&"back")
			if k + 2 < segments:
				links.append(StringName("seg_%d" % (k + 2)))
			zones.append(_zone(StringName(bone_name), StringName(bone_name), Vector3(thick * 0.6, thick * 0.6, dir.length() * 0.5) / (height / 30.0), links, &""))
		parent = bone_name
	specs.append({
		"name": MannequinRig.SEGMENT_TIP,
		"parent": parent,
		"offset": points[segments] - points[segments - 1],
		"size": Vector3.ONE,
		"center": Vector3.ZERO,
		"no_box": true,
	})
	zones.append(_zone(&"back", &"chest", Vector3(1.6, 1.6, 0.4), [&"seg_0", &"left_arm", &"right_arm", &"head"], &""))
	zones.append(_zone(&"left_arm", &"upper_arm_l", Vector3(0.6, 2.0, 0.6), [&"back"], &""))
	zones.append(_zone(&"right_arm", &"upper_arm_r", Vector3(0.6, 2.0, 0.6), [&"back"], &""))
	zones.append(_zone(&"head", &"head", Vector3(0.9, 1.0, 0.9), [&"back"], &"head"))
	var rig: Node3D = _assemble(specs, DEFAULT_COLOR)
	_set_meta(rig, BossDefinition.BodyType.COLOSSUS, height, zones)
	rig.set_meta(&"segments", segments)
	return rig


static func _zone(zone_id: StringName, bone: StringName, half_extents_at_30m: Vector3, connects: Array, weak_point: StringName) -> Dictionary:
	return {"zone_id": zone_id, "bone": bone, "half_extents": half_extents_at_30m, "connects": connects, "weak_point": weak_point}


# Box centre in bone space for specs without one: halfway toward the first
# child, or a fixed spot for the bones at the end of a chain.
static func _fill_centers(specs: Array[Dictionary]) -> void:
	for spec: Dictionary in specs:
		if spec.has("center"):
			continue
		var bone_name: String = spec["name"]
		var box: Vector3 = spec["size"]
		var center: Vector3 = Vector3.ZERO
		if bone_name == "head":
			center = Vector3(0.0, box.y * 0.5, 0.0)
		elif bone_name == "hand_l" or bone_name == "hand_r" or bone_name.ends_with("_hand"):
			center = Vector3(0.0, -box.y * 0.5, 0.0)
		elif bone_name == "foot_l" or bone_name == "foot_r":
			center = Vector3(0.0, -box.y * 0.25, -box.z * 0.25)
		else:
			for c: Dictionary in specs:
				var parent_name: String = c["parent"]
				if parent_name == bone_name:
					var child_offset: Vector3 = c["offset"]
					center = child_offset * 0.5
					break
		spec["center"] = center


# Changes the colour of a mannequin built here (all its boxes share one
# material).
static func recolor(mannequin: Node3D, color: Color) -> void:
	for node: Node in mannequin.find_children("*", "MeshInstance3D", true, false):
		var mesh: BoxMesh = (node as MeshInstance3D).mesh as BoxMesh
		if mesh != null and mesh.material is StandardMaterial3D:
			(mesh.material as StandardMaterial3D).albedo_color = color


static func _assemble(specs: Array[Dictionary], color: Color) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "Mannequin"
	var skeleton: Skeleton3D = Skeleton3D.new()
	skeleton.name = "Skeleton"
	root.add_child(skeleton)
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	for spec: Dictionary in specs:
		var bone_name: String = spec["name"]
		var parent_name: String = spec["parent"]
		var idx: int = skeleton.add_bone(bone_name)
		if not parent_name.is_empty():
			skeleton.set_bone_parent(idx, skeleton.find_bone(parent_name))
		var offset: Vector3 = spec["offset"]
		skeleton.set_bone_rest(idx, Transform3D(Basis.IDENTITY, offset))
	skeleton.reset_bone_poses()
	for spec: Dictionary in specs:
		if spec.has("no_box"):
			continue
		var bone_name: String = spec["name"]
		var box: BoxMesh = BoxMesh.new()
		var size: Vector3 = spec["size"]
		box.size = size
		box.material = material
		var mesh_instance: MeshInstance3D = MeshInstance3D.new()
		mesh_instance.name = "Box"
		mesh_instance.mesh = box
		var center: Vector3 = spec["center"]
		var basis: Basis = Basis.IDENTITY
		if spec.has("axis"):
			var axis: Vector3 = spec["axis"]
			if axis.length_squared() > 0.000001:
				var up: Vector3 = Vector3.UP if absf(axis.normalized().dot(Vector3.UP)) < 0.99 else Vector3.FORWARD
				basis = Basis.looking_at(axis.normalized(), up)
		mesh_instance.transform = Transform3D(basis, center)
		var attachment: BoneAttachment3D = BoneAttachment3D.new()
		attachment.name = "Attach_%s" % bone_name
		skeleton.add_child(attachment)
		attachment.bone_name = bone_name
		attachment.add_child(mesh_instance)
	return root


static func _set_meta(rig: Node3D, body_type: BossDefinition.BodyType, height: float, zones: Array) -> void:
	rig.set_meta(&"body_type", body_type)
	rig.set_meta(&"height", height)
	var skeleton: Skeleton3D = skeleton_of(rig)
	var sockets: PackedStringArray = PackedStringArray()
	for socket_name: String in MannequinRig.SOCKETS:
		if skeleton != null and skeleton.find_bone(socket_name) >= 0:
			sockets.append(socket_name)
	rig.set_meta(&"sockets", sockets)
	rig.set_meta(&"climb_zones", zones)


static func _group_scale(bone_name: String, arm_scale: float, leg_scale: float) -> float:
	if _ARM_BONES.has(bone_name):
		return arm_scale
	if _LEG_BONES.has(bone_name):
		return leg_scale
	return 1.0


static func _is_limb(bone_name: String) -> bool:
	return bone_name != "pelvis" and (_ARM_BONES.has(bone_name) or _LEG_BONES.has(bone_name))


static func _scaled_offset(bone: Dictionary, scale: float, arm_scale: float, leg_scale: float) -> Vector3:
	var bone_name: String = bone["name"]
	var offset: Vector3 = bone["offset"]
	return offset * scale * _group_scale(bone_name, arm_scale, leg_scale)
