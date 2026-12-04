class_name SkeletonSockets
extends RefCounted
# Caches the previous and current world transform of every bone of a
# Skeleton3D so combat can read socket positions interpolated by alpha and
# resolve bone-attached hurt capsules (build plan S2.6, TD 4.3-4.4).
# Call sample() once per physics step, before the combat step.
# Also resolves lock points (bone sockets, S3.14) and climb zones (S3.13) to
# world transforms, so both ride the animated body.
# Modifier output (IK, the serpent chain, flinches, uncanny layers) exists
# only while the skeleton updates: Godot restores the unmodified pose after
# skeleton_updated. So the final pose is copied in that signal, and sample()
# uses the latest copy. Before the first update (a skeleton outside the tree,
# or a test that sets poses directly) sample() reads the pose itself.

var _skeleton: Skeleton3D = null
var _names: Array[StringName] = []
var _index: Dictionary = {}
var _previous: Array[Transform3D] = []
var _current: Array[Transform3D] = []
# Skeleton-space global poses copied at the last skeleton_updated.
var _final: Array[Transform3D] = []


func bind(skeleton: Skeleton3D) -> void:
	if _skeleton != null and is_instance_valid(_skeleton) and _skeleton.skeleton_updated.is_connected(_on_skeleton_updated):
		_skeleton.skeleton_updated.disconnect(_on_skeleton_updated)
	_skeleton = skeleton
	_final.clear()
	_names.clear()
	_index.clear()
	_previous.clear()
	_current.clear()
	if skeleton == null:
		return
	for i: int in skeleton.get_bone_count():
		var bone_name: StringName = StringName(skeleton.get_bone_name(i))
		_names.append(bone_name)
		_index[bone_name] = i
	skeleton.skeleton_updated.connect(_on_skeleton_updated)
	sample()
	sample()


func _on_skeleton_updated() -> void:
	var count: int = _skeleton.get_bone_count()
	if _final.size() != count:
		_final.resize(count)
	for i: int in count:
		_final[i] = _skeleton.get_bone_global_pose(i)


func has_final_pose() -> bool:
	return not _final.is_empty()


func sample() -> void:
	if _skeleton == null:
		return
	var origin: Transform3D = _skeleton_xform()
	var count: int = _names.size()
	var fresh: Array[Transform3D] = []
	var use_final: bool = _final.size() == count
	for i: int in count:
		fresh.append(origin * (_final[i] if use_final else _skeleton.get_bone_global_pose(i)))
	if _current.size() == count:
		_previous = _current
	else:
		_previous = fresh
	_current = fresh


func has_socket(socket: StringName) -> bool:
	return _index.has(socket)


func lookup(socket: StringName, alpha: float) -> Vector3:
	if not _index.has(socket):
		return _skeleton_xform().origin
	var i: int = _index[socket]
	if i >= _current.size():
		return _skeleton_xform().origin
	var a: Vector3 = _previous[i].origin
	var b: Vector3 = _current[i].origin
	return a.lerp(b, alpha)


func bone_transform(bone: StringName) -> Transform3D:
	if not _index.has(bone):
		return _skeleton_xform()
	var i: int = _index[bone]
	if i >= _current.size():
		return _skeleton_xform()
	return _current[i]


func zone_transform(zone: ClimbZoneDef) -> Transform3D:
	return bone_transform(zone.bone) * zone.local_transform()


func bone_transform_interpolated(bone: StringName, alpha: float) -> Transform3D:
	if not _index.has(bone):
		return _skeleton_xform()
	var i: int = _index[bone]
	if i >= _current.size():
		return _skeleton_xform()
	return _previous[i].interpolate_with(_current[i], alpha)


func world_capsules(defs: Array[HurtCapsuleDef], root_xform: Transform3D) -> Array[WorldCapsule]:
	var out: Array[WorldCapsule] = []
	for d: HurtCapsuleDef in defs:
		if d == null:
			continue
		if d.bone == &"":
			out.append(WorldCapsule.from_def(d, root_xform))
		else:
			out.append(WorldCapsule.from_def(d, bone_transform(d.bone)))
	return out


func _skeleton_xform() -> Transform3D:
	if _skeleton == null:
		return Transform3D.IDENTITY
	if _skeleton.is_inside_tree():
		return _skeleton.global_transform
	return _skeleton.transform
