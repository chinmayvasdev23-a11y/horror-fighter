extends TestCase
# Tests for MannequinFactory and MannequinRig: bone count, hierarchy,
# sockets, rest heights and the proportions of the giant and long-limbed rigs.


func _rest_pos(skeleton: Skeleton3D, bone_name: String) -> Vector3:
	return skeleton.get_bone_global_rest(skeleton.find_bone(bone_name)).origin


func test_humanoid_bone_count_and_parents() -> void:
	var rig: Node3D = MannequinFactory.humanoid()
	var skeleton: Skeleton3D = MannequinFactory.skeleton_of(rig)
	assert_not_null(skeleton)
	assert_eq(skeleton.get_bone_count(), 21)
	for bone_name: String in MannequinRig.bone_names():
		var idx: int = skeleton.find_bone(bone_name)
		assert_true(idx >= 0, "bone %s exists" % bone_name)
		var parent_idx: int = skeleton.get_bone_parent(idx)
		var expected: String = MannequinRig.parent_of(bone_name)
		if expected.is_empty():
			assert_eq(parent_idx, -1, "%s is a root" % bone_name)
		else:
			assert_eq(parent_idx, skeleton.find_bone(expected), "%s parent" % bone_name)
	rig.free()


func test_sockets_resolve() -> void:
	var rig: Node3D = MannequinFactory.humanoid()
	var skeleton: Skeleton3D = MannequinFactory.skeleton_of(rig)
	for socket_name: String in MannequinRig.SOCKETS:
		assert_true(skeleton.find_bone(socket_name) >= 0, "socket %s" % socket_name)
	rig.free()


func test_humanoid_rest_heights() -> void:
	var rig: Node3D = MannequinFactory.humanoid()
	var skeleton: Skeleton3D = MannequinFactory.skeleton_of(rig)
	var head_y: float = _rest_pos(skeleton, "head").y
	for bone_name: String in MannequinRig.bone_names():
		if bone_name != "head":
			assert_gt(head_y, _rest_pos(skeleton, bone_name).y, "head above %s" % bone_name)
	assert_lt(head_y, 1.85)
	assert_between(_rest_pos(skeleton, "foot_l").y, -0.05, 0.2)
	assert_between(_rest_pos(skeleton, "foot_r").y, -0.05, 0.2)
	rig.free()


func test_weapon_points_forward() -> void:
	var rig: Node3D = MannequinFactory.humanoid()
	var skeleton: Skeleton3D = MannequinFactory.skeleton_of(rig)
	assert_lt(_rest_pos(skeleton, "weapon_tip").z, _rest_pos(skeleton, "weapon_base").z)
	assert_gt(_rest_pos(skeleton, "hand_r").x, 0.0, "right hand on +X")
	assert_lt(_rest_pos(skeleton, "hand_l").x, 0.0, "left hand on -X")
	rig.free()


func test_attachments_are_built() -> void:
	var rig: Node3D = MannequinFactory.humanoid()
	var skeleton: Skeleton3D = MannequinFactory.skeleton_of(rig)
	var count: int = 0
	for child: Node in skeleton.get_children():
		if child is BoneAttachment3D:
			count += 1
	assert_eq(count, 20)
	rig.free()


func test_giant_height() -> void:
	var rig: Node3D = MannequinFactory.giant()
	var skeleton: Skeleton3D = MannequinFactory.skeleton_of(rig)
	assert_between(_rest_pos(skeleton, "head").y, 7.5, 9.2, "default giant is 9 m (tier L, D-29)")
	assert_eq(MannequinFactory.body_type_of(rig), BossDefinition.BodyType.GIANT)
	rig.free()


func test_long_limbed_arms_are_longer() -> void:
	var human: Node3D = MannequinFactory.humanoid()
	var tall: Node3D = MannequinFactory.long_limbed()
	var human_skeleton: Skeleton3D = MannequinFactory.skeleton_of(human)
	var tall_skeleton: Skeleton3D = MannequinFactory.skeleton_of(tall)
	var human_reach: float = (_rest_pos(human_skeleton, "chest").y - _rest_pos(human_skeleton, "hand_r").y) / 1.8
	var tall_reach: float = (_rest_pos(tall_skeleton, "chest").y - _rest_pos(tall_skeleton, "hand_r").y) / 2.6
	assert_gt(tall_reach, human_reach)
	human.free()
	tall.free()


# --- Body types from the boss references (D-34) ------------------------------

func _check_common(rig: Node3D, label: String, min_y: float) -> void:
	var skeleton: Skeleton3D = MannequinFactory.skeleton_of(rig)
	assert_not_null(skeleton, label)
	if skeleton == null:
		return
	for i: int in skeleton.get_bone_count():
		var parent: int = skeleton.get_bone_parent(i)
		assert_true(parent < i, "%s: %s comes after its parent" % [label, skeleton.get_bone_name(i)])
		if i > 0:
			assert_true(parent >= 0, "%s: %s has a parent" % [label, skeleton.get_bone_name(i)])
		var y: float = skeleton.get_bone_global_rest(i).origin.y
		assert_true(y >= min_y, "%s: %s rest %.2f above %.2f" % [label, skeleton.get_bone_name(i), y, min_y])
	for socket_name: String in MannequinFactory.sockets_of(rig):
		assert_true(skeleton.find_bone(socket_name) >= 0, "%s: socket %s" % [label, socket_name])
	assert_true(MannequinFactory.sockets_of(rig).has("weapon_tip"), "%s carries a weapon" % label)


func test_every_body_type_builds() -> void:
	for t: int in BossDefinition.BodyType.size():
		var body_type: BossDefinition.BodyType = t as BossDefinition.BodyType
		var rig: Node3D = MannequinFactory.for_body(body_type)
		var label: String = BossDefinition.BodyType.keys()[t]
		assert_eq(MannequinFactory.body_type_of(rig), body_type, label)
		var floor_margin: float = -0.05
		if body_type == BossDefinition.BodyType.FLOATING_ROBED:
			floor_margin = rig.get_meta(&"hover_gap")
		_check_common(rig, label, floor_margin)
		rig.free()


func test_floating_robed_has_no_legs_and_hovers() -> void:
	var rig: Node3D = MannequinFactory.floating_robed(2.4, 6)
	var skeleton: Skeleton3D = MannequinFactory.skeleton_of(rig)
	for leg: String in MannequinRig.LEG_BONES:
		assert_eq(skeleton.find_bone(leg), -1, "no %s" % leg)
	assert_false(MannequinFactory.sockets_of(rig).has("foot_l"))
	var hover_gap: float = rig.get_meta(&"hover_gap")
	assert_gt(hover_gap, 0.1)
	for i: int in 6:
		var bone_name: String = MannequinRig.skirt_bone(i)
		var idx: int = skeleton.find_bone(bone_name)
		assert_true(idx >= 0, bone_name)
		assert_eq(skeleton.get_bone_parent(idx), skeleton.find_bone(MannequinRig.HOVER_BONE))
		var attach: BoneAttachment3D = skeleton.get_node("Attach_%s" % bone_name) as BoneAttachment3D
		var box: MeshInstance3D = attach.get_node("Box") as MeshInstance3D
		var size: Vector3 = (box.mesh as BoxMesh).size
		var bottom: float = skeleton.get_bone_global_rest(idx).origin.y + box.position.y - size.y * 0.5
		assert_between(bottom, hover_gap - 0.01, hover_gap + 0.01, "strip ends at the hover gap")
	var head_top: float = _rest_pos(skeleton, "head").y + 0.22 * 2.4 / 1.8
	assert_between(head_top, 2.3, 2.5, "total height matches")
	rig.free()


func test_many_armed_arm_groups() -> void:
	var rig: Node3D = MannequinFactory.many_armed(3.0, 3)
	var skeleton: Skeleton3D = MannequinFactory.skeleton_of(rig)
	var groups: Array[ArmGroupDef] = MannequinFactory.arm_group_defs(rig)
	assert_eq(groups.size(), 4, "3 pairs: the 2 extra pairs are 4 arm groups")
	for g: ArmGroupDef in groups:
		assert_empty(g.validate(), String(g.group_id))
		for bone_name: String in g.bones:
			assert_true(skeleton.find_bone(bone_name) >= 0, bone_name)
	var extra: int = skeleton.find_bone(MannequinRig.arm_bone(2, "l", "hand"))
	assert_true(extra >= 0)
	assert_lt(skeleton.get_bone_global_rest(extra).origin.x, 0.0, "left arm on -X")
	var upper: float = skeleton.get_bone_global_rest(skeleton.find_bone("shoulder_r")).origin.y
	var lower: float = skeleton.get_bone_global_rest(skeleton.find_bone(MannequinRig.arm_bone(2, "r", "shoulder"))).origin.y
	assert_gt(upper, lower, "extra pairs sit lower on the torso")
	assert_eq(skeleton.get_bone_count(), 21 + 2 * 2 * 4)
	rig.free()


func test_colossus_climb_zones() -> void:
	var rig: Node3D = MannequinFactory.colossus(30.0)
	var skeleton: Skeleton3D = MannequinFactory.skeleton_of(rig)
	assert_between(_rest_pos(skeleton, "head").y, 24.0, 30.0)
	var zones: Array[ClimbZoneDef] = MannequinFactory.climb_zone_defs(rig)
	assert_gt(float(zones.size()), 3.0)
	var ids: PackedStringArray = PackedStringArray()
	for z: ClimbZoneDef in zones:
		ids.append(String(z.zone_id))
	var weak: int = 0
	for z: ClimbZoneDef in zones:
		assert_empty(z.validate(), String(z.zone_id))
		assert_true(skeleton.find_bone(String(z.bone)) >= 0, "zone bone %s" % z.bone)
		for other: String in z.connects:
			assert_true(ids.has(other), "%s connects to %s" % [z.zone_id, other])
		if z.weak_point_region != &"":
			weak += 1
	assert_eq(weak, 1, "the head is the weak point")
	rig.free()


func test_serpent_colossus_spine_chain() -> void:
	var rig: Node3D = MannequinFactory.colossus(30.0, 12)
	var skeleton: Skeleton3D = MannequinFactory.skeleton_of(rig)
	for leg: String in MannequinRig.LEG_BONES:
		assert_eq(skeleton.find_bone(leg), -1, "no %s" % leg)
	var previous: int = skeleton.find_bone("pelvis")
	for k: int in 12:
		var idx: int = skeleton.find_bone(MannequinRig.segment_bone(k))
		assert_true(idx >= 0, "seg_%d" % k)
		assert_eq(skeleton.get_bone_parent(idx), previous, "seg_%d follows the chain" % k)
		previous = idx
	var tail: Vector3 = skeleton.get_bone_global_rest(previous).origin
	assert_gt(tail.z, 10.0, "the tail runs behind the body (+Z)")
	assert_lt(tail.y, 3.0, "the tail lies near the ground")
	var zones: Array[ClimbZoneDef] = MannequinFactory.climb_zone_defs(rig)
	var on_spine: int = 0
	for z: ClimbZoneDef in zones:
		if String(z.bone).begins_with("seg_"):
			on_spine += 1
	assert_gt(float(on_spine), 2.0, "the spine is climbable")
	rig.free()


static func _luminance(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b


func _albedo(rig: Node3D, bone_name: String) -> Color:
	var box: MeshInstance3D = MannequinFactory.skeleton_of(rig).get_node("Attach_%s/Box" % bone_name) as MeshInstance3D
	return ((box.mesh as BoxMesh).material as StandardMaterial3D).albedo_color


# S3.F3d: the player's mannequin reads against a boss's in the same light. A
# climber's back and the climbed face share a normal and a shadow, so only
# the albedo can tell them apart.
func test_the_player_mannequin_contrasts_with_the_bosses() -> void:
	var player: Node3D = MannequinFactory.player()
	var boss: Node3D = MannequinFactory.humanoid()
	assert_eq(MannequinFactory.skeleton_of(player).get_bone_count(), MannequinFactory.skeleton_of(boss).get_bone_count(), "same rig")
	var p: Color = _albedo(player, "chest")
	var b: Color = _albedo(boss, "chest")
	assert_lt(_luminance(p), _luminance(b) * 0.6, "the player is clearly darker than a boss")
	assert_gt(_luminance(p), 0.2, "but not lost in a dark arena")
	assert_gt(absf(p.b - p.r) - absf(b.b - b.r), 0.15, "and of another hue")
	player.free()
	boss.free()
