extends TestCase
# SkeletonSockets: bone positions follow the pose, interpolate by alpha, and
# bone-attached hurt capsules resolve through SimFighter.hurt_provider.

var _rig: Node3D = null
var _skeleton: Skeleton3D = null


func before_each() -> void:
	_rig = MannequinFactory.humanoid()
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	tree.root.add_child(_rig)
	_skeleton = MannequinFactory.skeleton_of(_rig)


func after_each() -> void:
	if _rig != null:
		if _rig.get_parent() != null:
			_rig.get_parent().remove_child(_rig)
		_rig.free()
		_rig = null


func test_lookup_interpolates_between_samples() -> void:
	var sockets: SkeletonSockets = SkeletonSockets.new()
	sockets.bind(_skeleton)
	sockets.sample()
	var first: Vector3 = _skeleton.global_transform * _skeleton.get_bone_global_pose(_skeleton.find_bone("hand_r")).origin
	var arm: int = _skeleton.find_bone("upper_arm_r")
	_skeleton.set_bone_pose_rotation(arm, Quaternion(Vector3.FORWARD, 1.0))
	sockets.sample()
	var second: Vector3 = _skeleton.global_transform * _skeleton.get_bone_global_pose(_skeleton.find_bone("hand_r")).origin
	assert_gt(first.distance_to(second), 0.05, "pose change moved the hand")
	assert_vec_almost(sockets.lookup(&"hand_r", 0.0), first)
	assert_vec_almost(sockets.lookup(&"hand_r", 1.0), second)
	assert_vec_almost(sockets.lookup(&"hand_r", 0.5), (first + second) * 0.5)


func test_unknown_socket_is_skeleton_origin() -> void:
	var sockets: SkeletonSockets = SkeletonSockets.new()
	sockets.bind(_skeleton)
	assert_vec_almost(sockets.lookup(&"nope", 0.5), _skeleton.global_transform.origin)
	assert_vec_almost(sockets.bone_transform(&"nope").origin, _skeleton.global_transform.origin)


func test_world_capsules_use_bone_for_bone_defs() -> void:
	var sockets: SkeletonSockets = SkeletonSockets.new()
	sockets.bind(_skeleton)
	var root_def: HurtCapsuleDef = HurtCapsuleDef.new()
	var head_def: HurtCapsuleDef = HurtCapsuleDef.new()
	head_def.region_id = &"head"
	head_def.bone = &"head"
	head_def.point_a = Vector3.ZERO
	head_def.point_b = Vector3.ZERO
	var defs: Array[HurtCapsuleDef] = [root_def, head_def]
	var root_xform: Transform3D = Transform3D(Basis.IDENTITY, Vector3(10.0, 0.0, 0.0))
	var caps: Array[WorldCapsule] = sockets.world_capsules(defs, root_xform)
	assert_eq(caps.size(), 2)
	assert_vec_almost(caps[0].a, root_xform * root_def.point_a)
	var head_pos: Vector3 = _skeleton.global_transform * _skeleton.get_bone_global_pose(_skeleton.find_bone("head")).origin
	assert_vec_almost(caps[1].a, head_pos, 0.01)
	assert_lt(caps[1].a.distance_to(caps[0].a), 20.0)


func test_hurt_target_uses_provider() -> void:
	var sockets: SkeletonSockets = SkeletonSockets.new()
	sockets.bind(_skeleton)
	var fighter: SimFighter = SimFighter.new(&"f", 1)
	fighter.xform = Transform3D(Basis.IDENTITY, Vector3(3.0, 0.0, 0.0))
	var head_def: HurtCapsuleDef = HurtCapsuleDef.new()
	head_def.bone = &"head"
	head_def.point_a = Vector3.ZERO
	head_def.point_b = Vector3.ZERO
	fighter.hurt_defs = [head_def]
	var root_target: HurtTarget = fighter.hurt_target()
	assert_vec_almost(root_target.capsules[0].a, Vector3(3.0, 0.0, 0.0))
	fighter.hurt_provider = _provide.bind(sockets, fighter.hurt_defs, fighter.xform)
	var target: HurtTarget = fighter.hurt_target()
	assert_vec_almost(target.position, Vector3(3.0, 0.0, 0.0))
	assert_eq(target.capsules.size(), 1)
	var head_pos: Vector3 = sockets.bone_transform(&"head").origin
	assert_vec_almost(target.capsules[0].a, head_pos, 0.01)


func _provide(sockets: SkeletonSockets, defs: Array[HurtCapsuleDef], xform: Transform3D) -> Array[WorldCapsule]:
	return sockets.world_capsules(defs, xform)
