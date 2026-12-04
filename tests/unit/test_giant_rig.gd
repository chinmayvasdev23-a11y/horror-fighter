extends TestCase
# Tests for the giant rig pieces: TwoBoneIK, AngularLimitModifier.limit_step,
# SplineSpine.distribute and GiantRigBuilder.setup.

const ROOT := Vector3(0.0, 2.0, 0.0)
const MID := Vector3(0.0, 1.0, 0.0)
const TIP := Vector3(0.0, 0.0, 0.0)


func test_ik_keeps_segment_lengths() -> void:
	var r: Dictionary = TwoBoneIK.solve(ROOT, MID, TIP, Vector3(0.5, 0.6, -0.3), Vector3(0.0, 1.0, -2.0))
	var mid: Vector3 = r["mid"]
	var tip: Vector3 = r["tip"]
	assert_almost(ROOT.distance_to(mid), 1.0, 0.001)
	assert_almost(mid.distance_to(tip), 1.0, 0.001)


func test_ik_reaches_reachable_target() -> void:
	var target: Vector3 = Vector3(0.5, 0.6, -0.3)
	var r: Dictionary = TwoBoneIK.solve(ROOT, MID, TIP, target, Vector3(0.0, 1.0, -2.0))
	var reached: bool = r["reached"]
	var tip: Vector3 = r["tip"]
	assert_true(reached)
	assert_vec_almost(tip, target, 0.001)


func test_ik_clamps_unreachable_target() -> void:
	var target: Vector3 = Vector3(0.0, -5.0, 0.0)
	var r: Dictionary = TwoBoneIK.solve(ROOT, MID, TIP, target, Vector3(0.0, 1.0, -2.0))
	var reached: bool = r["reached"]
	var tip: Vector3 = r["tip"]
	assert_false(reached)
	var dir: Vector3 = (tip - ROOT).normalized()
	assert_vec_almost(dir, (target - ROOT).normalized(), 0.001)
	assert_lt(ROOT.distance_to(tip), 2.0)


func test_ik_knee_bends_toward_pole() -> void:
	var target: Vector3 = Vector3(0.0, 0.8, 0.0)
	var front: Dictionary = TwoBoneIK.solve(ROOT, MID, TIP, target, Vector3(0.0, 1.0, -3.0))
	var back: Dictionary = TwoBoneIK.solve(ROOT, MID, TIP, target, Vector3(0.0, 1.0, 3.0))
	var front_mid: Vector3 = front["mid"]
	var back_mid: Vector3 = back["mid"]
	assert_lt(front_mid.z, -0.1)
	assert_gt(back_mid.z, 0.1)


func test_limit_step_never_exceeds_max() -> void:
	var from: Quaternion = Quaternion.IDENTITY
	var to: Quaternion = Quaternion(Vector3.UP, 2.0)
	var max_angle: float = 0.3
	var out: Quaternion = AngularLimitModifier.limit_step(from, to, max_angle)
	assert_lt(out.angle_to(from), max_angle + 0.001)
	assert_gt(out.angle_to(from), max_angle - 0.001)


func test_limit_step_returns_target_when_close() -> void:
	var to: Quaternion = Quaternion(Vector3.UP, 0.1)
	var out: Quaternion = AngularLimitModifier.limit_step(Quaternion.IDENTITY, to, 0.5)
	assert_almost(out.angle_to(to), 0.0, 0.0001)


func test_spline_spine_composes_to_total() -> void:
	var total: Quaternion = Quaternion(Vector3.RIGHT, 0.9)
	var weights: PackedFloat32Array = PackedFloat32Array([1.0, 1.0, 1.0])
	var parts: Array[Quaternion] = SplineSpine.distribute(total, weights)
	assert_eq(parts.size(), 3)
	var composed: Quaternion = Quaternion.IDENTITY
	for q: Quaternion in parts:
		composed = composed * q
	assert_lt(composed.angle_to(total), 0.001)


func test_builder_adds_modifiers_in_order() -> void:
	var rig: Node3D = MannequinFactory.giant()
	var result: Dictionary = GiantRigBuilder.setup(rig)
	var skeleton: Skeleton3D = result["skeleton"]
	assert_eq(skeleton, MannequinFactory.skeleton_of(rig))
	var modifiers: Array[SkeletonModifier3D] = []
	for child: Node in skeleton.get_children():
		if child is SkeletonModifier3D:
			modifiers.append(child as SkeletonModifier3D)
	assert_eq(modifiers.size(), 3)
	assert_true(modifiers[0] is DeadBlendModifier, "dead blend first")
	assert_true(modifiers[1] is GiantLegIKModifier)
	assert_true(modifiers[2] is AngularLimitModifier)
	assert_eq(modifiers[0], result["dead_blend"])
	rig.free()


# --- Serpent colossus spine (S2.9 version 2) ------------------------------------

func _straight_chain(count: int, length: float) -> PackedVector3Array:
	var joints: PackedVector3Array = PackedVector3Array()
	for i: int in count + 1:
		joints.append(Vector3(0.0, 1.0, float(i) * length))
	return joints


func test_serpent_drag_keeps_lengths() -> void:
	var joints: PackedVector3Array = _straight_chain(6, 2.0)
	var lengths: PackedFloat32Array = SerpentChain.lengths_of(joints)
	var moved: PackedVector3Array = SerpentChain.drag(Vector3(3.0, 1.0, -1.0), joints, lengths)
	assert_vec_almost(moved[0], Vector3(3.0, 1.0, -1.0))
	for i: int in range(1, moved.size()):
		assert_almost(moved[i].distance_to(moved[i - 1]), 2.0, 0.0001, "segment %d length" % i)


func test_serpent_tail_follows_the_path() -> void:
	# The head goes 20 m along -Z, then 20 m along +X; the tail ends up on the
	# path the head travelled (on the first leg of it, at x = 0).
	var joints: PackedVector3Array = _straight_chain(8, 2.0)
	var lengths: PackedFloat32Array = SerpentChain.lengths_of(joints)
	var head: Vector3 = joints[0]
	for step: int in 200:
		head += Vector3(0.0, 0.0, -0.1)
		joints = SerpentChain.drag(head, joints, lengths)
	for step: int in 60:
		head += Vector3(0.1, 0.0, 0.0)
		joints = SerpentChain.drag(head, joints, lengths)
	var tail: Vector3 = joints[joints.size() - 1]
	assert_lt(tail.x, 1.5, "the tail has not cut the corner yet")
	# A dragged chain cuts the corner a little, so the tail sits slightly
	# farther back than the 10 m of the ideal path.
	assert_lt(tail.z, head.z + 13.0)
	assert_gt(joints[1].x, 3.5, "the front segments turned with the head")


func test_serpent_drag_stays_above_ground() -> void:
	var joints: PackedVector3Array = _straight_chain(4, 1.0)
	var lengths: PackedFloat32Array = SerpentChain.lengths_of(joints)
	var moved: PackedVector3Array = SerpentChain.drag(Vector3(0.0, 6.0, 0.0), joints, lengths, 0.5)
	for p: Vector3 in moved:
		assert_true(p.y >= 0.5 - 0.0001)


func test_builder_on_serpent_uses_the_chain() -> void:
	var rig: Node3D = MannequinFactory.colossus(30.0, 10)
	var result: Dictionary = GiantRigBuilder.setup(rig)
	var skeleton: Skeleton3D = result["skeleton"]
	var modifiers: Array[SkeletonModifier3D] = []
	for child: Node in skeleton.get_children():
		if child is SkeletonModifier3D:
			modifiers.append(child as SkeletonModifier3D)
	assert_eq(modifiers.size(), 3)
	assert_true(modifiers[0] is DeadBlendModifier)
	assert_true(modifiers[1] is SerpentChainModifier)
	assert_true(modifiers[2] is AngularLimitModifier)
	var serpent: SerpentChainModifier = result["serpent"]
	assert_eq(serpent.segment_bones.size(), 11, "10 segments and the tip")
	assert_eq(serpent.segment_bones[10], MannequinRig.SEGMENT_TIP)
	assert_gt(serpent.min_height, 0.0)
	rig.free()


func test_serpent_modifier_drags_the_tail_in_the_tree() -> void:
	var rig: Node3D = MannequinFactory.colossus(30.0, 10)
	var result: Dictionary = GiantRigBuilder.setup(rig, false)
	# Without the angular limit, so the bones match the chain on every frame.
	var limit: Node = result["angular_limit"]
	limit.get_parent().remove_child(limit)
	limit.free()
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	tree.root.add_child(rig)
	var serpent: SerpentChainModifier = result["serpent"]
	var skeleton: Skeleton3D = result["skeleton"]
	await tree.process_frame
	await tree.process_frame
	var before: PackedVector3Array = serpent.joints()
	assert_eq(before.size(), 11)
	rig.position = Vector3(12.0, 0.0, 0.0)
	for i: int in 3:
		await tree.process_frame
	var after: PackedVector3Array = serpent.joints()
	assert_almost(after[0].x, 12.0, 0.5, "the front moved with the body")
	assert_lt(after[after.size() - 1].x, 11.0, "the tail lags behind")
	# Modified poses exist only during the update: read them through
	# SkeletonSockets, which copies them in skeleton_updated.
	var sockets: SkeletonSockets = SkeletonSockets.new()
	sockets.bind(skeleton)
	await tree.process_frame
	sockets.sample()
	assert_true(sockets.has_final_pose())
	after = serpent.joints()
	var tip_world: Vector3 = sockets.bone_transform(StringName(MannequinRig.SEGMENT_TIP)).origin
	assert_vec_almost(tip_world, after[after.size() - 1], 0.5, "bones follow the dragged joints")
	tree.root.remove_child(rig)
	rig.free()


func test_angular_limit_leaves_attack_bones_alone() -> void:
	# Arms must follow attack clips exactly so the visible blow matches the
	# hit window; only the IK legs are slowed.
	var rig: Node3D = MannequinFactory.giant()
	var result: Dictionary = GiantRigBuilder.setup(rig)
	var limit: AngularLimitModifier = result["angular_limit"]
	assert_true(limit.bones.has("thigh_l"))
	assert_true(limit.bones.has("foot_r"))
	assert_false(limit.bones.has("upper_arm_r"), "weapon arm is never slowed")
	assert_false(limit.bones.has("chest"))
	rig.free()
