extends TestCase
# Tests for ProceduralClips: a clip for every action and generic name, clip
# lengths, track paths that name real mannequin bones, looping flags and a
# slash whose right upper arm moves during the active window.


func _library() -> AnimationLibrary:
	return ProceduralClips.build_library(ProceduralClips.default_actions())


func test_every_action_has_a_clip() -> void:
	var lib: AnimationLibrary = _library()
	var actions: Array[ActionDefinition] = ProceduralClips.default_actions()
	assert_gt(float(actions.size()), 8.0)
	for action: ActionDefinition in actions:
		assert_true(lib.has_animation(StringName(String(action.action_id))), "clip for %s" % action.action_id)


func test_every_generic_clip_exists() -> void:
	var lib: AnimationLibrary = _library()
	for generic: String in ProceduralClips.GENERIC_NAMES:
		assert_true(lib.has_animation(StringName(generic)), "generic clip %s" % generic)


func test_action_clip_length_matches_duration() -> void:
	var lib: AnimationLibrary = _library()
	for action: ActionDefinition in ProceduralClips.default_actions():
		var clip: Animation = lib.get_animation(StringName(String(action.action_id)))
		assert_almost(clip.length, action.total_duration, 0.0001, "length of %s" % action.action_id)


func test_track_paths_name_real_bones() -> void:
	var lib: AnimationLibrary = _library()
	var bones: PackedStringArray = MannequinRig.bone_names()
	for clip_name: StringName in lib.get_animation_list():
		var clip: Animation = lib.get_animation(clip_name)
		assert_gt(float(clip.get_track_count()), 0.0, "%s has tracks" % clip_name)
		for i: int in clip.get_track_count():
			assert_eq(clip.track_get_type(i), Animation.TYPE_ROTATION_3D, "%s track type" % clip_name)
			var path: NodePath = clip.track_get_path(i)
			assert_eq(String(path.get_name(0)), "Skeleton", "%s root node" % clip_name)
			assert_true(bones.has(String(path.get_subname(0))), "%s bone %s exists" % [clip_name, path])


func test_looping_clips_use_linear_loop() -> void:
	var lib: AnimationLibrary = _library()
	for clip_name: String in ProceduralClips.LOOPING:
		var clip: Animation = lib.get_animation(StringName(clip_name))
		assert_eq(clip.loop_mode, Animation.LOOP_LINEAR, "%s loops" % clip_name)
	var hit: Animation = lib.get_animation(&"hit_light")
	assert_eq(hit.loop_mode, Animation.LOOP_NONE)


func test_slash_swing_moves_the_right_arm() -> void:
	var action: ActionDefinition = PlaceholderMoves.player_light(0)
	var actions: Array[ActionDefinition] = [action]
	var lib: AnimationLibrary = ProceduralClips.build_library(actions)
	var clip: Animation = lib.get_animation(StringName(String(action.action_id)))
	var track: int = clip.find_track(NodePath("Skeleton:upper_arm_r"), Animation.TYPE_ROTATION_3D)
	assert_true(track >= 0, "right upper arm is animated")
	if track < 0:
		return
	var start_q: Quaternion = clip.rotation_track_interpolate(track, action.first_active_time())
	var end_q: Quaternion = clip.rotation_track_interpolate(track, action.last_active_end())
	assert_gt(start_q.angle_to(end_q), 0.2)


# --- Body types (S2.2 version 2) ------------------------------------------------

func _bone_of(anim: Animation, track: int) -> String:
	return anim.track_get_path(track).get_concatenated_subnames()


func test_floating_library_has_no_leg_tracks_and_hovers() -> void:
	var rig: Node3D = MannequinFactory.floating_robed()
	var skeleton: Skeleton3D = MannequinFactory.skeleton_of(rig)
	var lib: AnimationLibrary = ProceduralClips.build_library_for(skeleton, ProceduralClips.default_actions())
	for clip_name: StringName in [&"hover_idle", &"glide"]:
		assert_true(lib.has_animation(clip_name), String(clip_name))
		assert_eq(lib.get_animation(clip_name).loop_mode, Animation.LOOP_LINEAR)
	var strips: int = 0
	for clip_name: StringName in lib.get_animation_list():
		var anim: Animation = lib.get_animation(clip_name)
		for t: int in anim.get_track_count():
			var bone_name: String = _bone_of(anim, t)
			assert_true(skeleton.find_bone(bone_name) >= 0, "%s: track for missing bone %s" % [clip_name, bone_name])
			if clip_name == &"glide" and bone_name.begins_with("skirt_"):
				strips += 1
	assert_eq(strips, 8, "every strip of the skirt moves in the glide")
	rig.free()


func test_crawler_library_has_looping_crawl_clips() -> void:
	var rig: Node3D = MannequinFactory.long_limbed()
	var lib: AnimationLibrary = ProceduralClips.build_library_for(MannequinFactory.skeleton_of(rig), ProceduralClips.default_actions(), PackedStringArray(), true)
	for clip_name: StringName in [&"crawl", &"crawl_idle"]:
		assert_true(lib.has_animation(clip_name), String(clip_name))
		if lib.has_animation(clip_name):
			assert_eq(lib.get_animation(clip_name).loop_mode, Animation.LOOP_LINEAR)
	rig.free()


func test_humanoid_library_has_no_hover_clips() -> void:
	var rig: Node3D = MannequinFactory.humanoid()
	var lib: AnimationLibrary = ProceduralClips.build_library_for(MannequinFactory.skeleton_of(rig), ProceduralClips.default_actions())
	assert_false(lib.has_animation(&"glide"))
	assert_true(lib.has_animation(&"walk"))
	rig.free()


func test_arm_library_moves_only_its_arm() -> void:
	var bones: PackedStringArray = MannequinRig.arm_bones(1, "l")
	var lib: AnimationLibrary = ProceduralClips.build_arm_library(PlaceholderMoves.dummy_moves(), bones, "l")
	var sweep: ActionDefinition = PlaceholderMoves.dummy_sweep()
	assert_true(lib.has_animation(sweep.action_id))
	assert_true(lib.has_animation(ProceduralClips.ARM_IDLE))
	assert_almost(lib.get_animation(sweep.action_id).length, sweep.total_duration)
	for clip_name: StringName in lib.get_animation_list():
		var anim: Animation = lib.get_animation(clip_name)
		assert_gt(float(anim.get_track_count()), 0.0, String(clip_name))
		for t: int in anim.get_track_count():
			assert_true(bones.has(_bone_of(anim, t)), "%s animates only its arm" % clip_name)


func test_left_arm_mirrors_the_right() -> void:
	var pose: Dictionary = {"upper_arm_r": Quaternion(Vector3(0.3, 0.5, 0.2).normalized(), 0.8), "chest": Quaternion.IDENTITY}
	var right: Dictionary = ProceduralClips.remap_arm(pose, MannequinRig.arm_bones(1, "r"), "r")
	var left: Dictionary = ProceduralClips.remap_arm(pose, MannequinRig.arm_bones(1, "l"), "l")
	assert_false(right.has("chest"), "only arm bones are kept")
	var qr: Quaternion = right["arm_1_r_upper_arm"]
	var ql: Quaternion = left["arm_1_l_upper_arm"]
	var v: Vector3 = Vector3(0.2, -1.0, 0.1)
	var mirrored: Vector3 = qr * v
	var expected: Vector3 = Vector3(-mirrored.x, mirrored.y, mirrored.z)
	var v_mirror: Vector3 = Vector3(-v.x, v.y, v.z)
	assert_vec_almost(ql * v_mirror, expected, 0.0001, "left rotation is the mirror image")


func test_fall_lowers_the_hips_to_the_floor() -> void:
	# A dead body used to lie flat a metre above the ground.
	var rig: Node3D = MannequinFactory.humanoid()
	var skeleton: Skeleton3D = MannequinFactory.skeleton_of(rig)
	var lib: AnimationLibrary = ProceduralClips.build_library_for(skeleton, ProceduralClips.default_actions())
	var fall: Animation = lib.get_animation(&"fall")
	var track: int = fall.find_track(NodePath("Skeleton:pelvis"), Animation.TYPE_POSITION_3D)
	assert_true(track >= 0, "fall moves the pelvis")
	if track >= 0:
		var end: Vector3 = fall.position_track_interpolate(track, fall.length)
		assert_lt(end.y, 0.25, "hips end near the floor")
		var start: Vector3 = fall.position_track_interpolate(track, 0.0)
		assert_almost(start.y, skeleton.get_bone_rest(skeleton.find_bone("pelvis")).origin.y, 0.001)
	rig.free()
