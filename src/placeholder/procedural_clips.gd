class_name ProceduralClips
extends RefCounted
# Procedural animation clips for the placeholder mannequin (TD 8.9, S2.2).
# Clips are rotation-only tracks addressed by bone NAME ("Skeleton:<bone>"),
# so the library works with any mannequin whose AnimationPlayer root_node is
# the mannequin root. Poses are Dictionaries of bone name to Quaternion and are
# keyed at a few times; missing bones stay at rest (identity).
# Conventions (character faces -Z, right side is +X): a positive X rotation
# swings a limb forward or tilts the chest backward; a positive Y rotation
# turns the front toward the actor's left (same sign as SweptVolume ARC angles).
# Motion is exaggerated on purpose: readability matters more than realism.
# Body types (D-34): build_library_for() drops tracks for bones a skeleton
# lacks (no leg tracks on a floating or serpent body) and can exclude bones
# that another player animates (the extra arms of a many-armed body). Floating
# bodies get hover_idle and glide; build_arm_library() makes one arm's own
# clips, mirrored for the left side, so it can swing while the rest idles.

const SKELETON_PATH := "Skeleton"
const GENERIC_NAMES := ["idle", "walk", "run", "hit_light", "hit_heavy", "stagger", "fall", "guard", "deflect", "dodge", "heal"]
# Looping clips in every default library; body-specific ones in BODY_LOOPING.
const LOOPING := ["idle", "walk", "run", "guard"]
const BODY_LOOPING := ["hover_idle", "glide", "arm_idle", "crawl_idle", "crawl"]
const FLOATING_NAMES := ["hover_idle", "glide"]
const CRAWLER_NAMES := ["crawl_idle", "crawl"]
const CYCLE_STEPS := 8
# Skirt strips that hover clips animate (unused ones are filtered out).
const MAX_SKIRT_STRIPS := 16
const ARM_IDLE: StringName = &"arm_idle"


# --- Public API --------------------------------------------------------------

# Library for a skeleton: tracks for missing or excluded bones are dropped.
static func build_library_for(skeleton: Skeleton3D, actions: Array[ActionDefinition], exclude: PackedStringArray = PackedStringArray(), crawler: bool = false) -> AnimationLibrary:
	var bones: PackedStringArray = PackedStringArray()
	for i: int in skeleton.get_bone_count():
		var bone_name: String = skeleton.get_bone_name(i)
		if not exclude.has(bone_name):
			bones.append(bone_name)
	var floating: bool = skeleton.find_bone(MannequinRig.skirt_bone(0)) >= 0
	var lib: AnimationLibrary = build_library(actions, bones, floating, crawler)
	var pelvis: int = skeleton.find_bone(MannequinRig.HOVER_BONE)
	if pelvis >= 0:
		var rest: Vector3 = skeleton.get_bone_rest(pelvis).origin
		# Lying down, the hips sit about a sixth of the standing pelvis height up.
		add_fall_drop(lib, rest, rest.y * 0.16)
	return lib


# bones empty = keep every track (the humanoid default). crawler adds the
# all-fours crawl clips used on walls and ceilings (S2.10).
static func build_library(actions: Array[ActionDefinition], bones: PackedStringArray = PackedStringArray(), floating: bool = false, crawler: bool = false) -> AnimationLibrary:
	var lib: AnimationLibrary = AnimationLibrary.new()
	for action: ActionDefinition in actions:
		if action == null:
			continue
		var clip_name: StringName = StringName(String(action.action_id))
		if lib.has_animation(clip_name):
			lib.remove_animation(clip_name)
		lib.add_animation(clip_name, _action_clip(action))
	for generic: String in GENERIC_NAMES:
		var generic_name: StringName = StringName(generic)
		if not lib.has_animation(generic_name):
			lib.add_animation(generic_name, _generic_clip(generic))
	if floating:
		for generic: String in FLOATING_NAMES:
			lib.add_animation(StringName(generic), _generic_clip(generic))
	if crawler:
		for generic: String in CRAWLER_NAMES:
			lib.add_animation(StringName(generic), _generic_clip(generic))
	if not bones.is_empty():
		for clip_name: StringName in lib.get_animation_list():
			filter_tracks(lib.get_animation(clip_name), bones)
	return lib


# The fall clip only rotates bones, so on its own the body would tip over
# around the hips and lie a metre above the floor. This adds a pelvis
# position track that lowers the hips to the ground as the body tips.
# pelvis_rest is the pelvis rest position of the skeleton the clip plays on.
static func add_fall_drop(lib: AnimationLibrary, pelvis_rest: Vector3, ground_height: float) -> void:
	if not lib.has_animation(&"fall"):
		return
	var anim: Animation = lib.get_animation(&"fall")
	var track: int = anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(track, NodePath("%s:%s" % [SKELETON_PATH, MannequinRig.HOVER_BONE]))
	var low: Vector3 = Vector3(pelvis_rest.x, ground_height, pelvis_rest.z)
	anim.position_track_insert_key(track, 0.0, pelvis_rest)
	anim.position_track_insert_key(track, 0.35, pelvis_rest.lerp(low, 0.3))
	anim.position_track_insert_key(track, 1.0, low)
	anim.position_track_insert_key(track, 1.5, low)


# Clips for one arm group (S2.3): each attack's weapon-arm swing mapped onto
# this arm's four bones (shoulder, upper arm, forearm, hand), mirrored for the
# left side, plus a looping arm_idle. Non-attack actions get no clip.
static func build_arm_library(actions: Array[ActionDefinition], arm_bones: PackedStringArray, side: String) -> AnimationLibrary:
	var lib: AnimationLibrary = AnimationLibrary.new()
	for action: ActionDefinition in actions:
		if action == null or not action.has_active_windows():
			continue
		var keys: Array[Dictionary] = []
		for k: Dictionary in _attack_keys(action):
			var pose: Dictionary = k["pose"]
			keys.append(_key(k["t"], remap_arm(pose, arm_bones, side)))
		var clip_name: StringName = StringName(String(action.action_id))
		if lib.has_animation(clip_name):
			lib.remove_animation(clip_name)
		lib.add_animation(clip_name, _clip(action.total_duration, keys))
	var idle: Array[Dictionary] = []
	for i: int in CYCLE_STEPS + 1:
		var phase: float = float(i) / float(CYCLE_STEPS)
		var s: float = sin(TAU * phase + float(arm_bones.size()))
		var pose: Dictionary = {
			"shoulder_r": _rot(0.0, 3.0 * s),
			"upper_arm_r": _rot(10.0 + 4.0 * s, 0.0, -6.0),
			"forearm_r": _rot(20.0 + 3.0 * s),
		}
		idle.append(_key(1.4 * phase, remap_arm(pose, arm_bones, side)))
	lib.add_animation(ARM_IDLE, _clip(1.4, idle, true))
	return lib


# Moves the right-arm part of a pose onto other arm bones; "l" mirrors it
# across the character's YZ plane (x stays, y and z rotations flip).
static func remap_arm(pose: Dictionary, arm_bones: PackedStringArray, side: String) -> Dictionary:
	var out: Dictionary = {}
	var source := ["shoulder_r", "upper_arm_r", "forearm_r", "hand_r"]
	for i: int in mini(source.size(), arm_bones.size()):
		var from: String = source[i]
		if not pose.has(from):
			continue
		var q: Quaternion = pose[from]
		if side == "l":
			q = Quaternion(q.x, -q.y, -q.z, q.w)
		out[arm_bones[i]] = q
	return out


# Removes tracks whose bone is not in `bones`.
static func filter_tracks(anim: Animation, bones: PackedStringArray) -> void:
	for t: int in range(anim.get_track_count() - 1, -1, -1):
		var path: NodePath = anim.track_get_path(t)
		var bone_name: String = path.get_concatenated_subnames()
		if not bones.has(bone_name):
			anim.remove_track(t)


static func default_actions() -> Array[ActionDefinition]:
	var out: Array[ActionDefinition] = []
	for i: int in 3:
		out.append(PlaceholderMoves.player_light(i))
	out.append(PlaceholderMoves.player_heavy())
	out.append(PlaceholderMoves.player_heal())
	out.append(PlaceholderMoves.player_special().opener)
	out.append_array(PlaceholderMoves.dummy_moves())
	var cfg: DefenseConfig = DefenseConfig.new()
	out.append(DefenseState.build_dodge_action(cfg))
	out.append(DefenseState.build_deflect_action(cfg))
	out.append(DefenseState.build_guard_action())
	return out


# --- Quaternion and pose helpers ---------------------------------------------

# Rotation from degrees about X (pitch), Y (yaw) and Z (roll); X is applied first.
static func _rot(x_deg: float, y_deg: float = 0.0, z_deg: float = 0.0) -> Quaternion:
	var qx: Quaternion = Quaternion(Vector3.RIGHT, deg_to_rad(x_deg))
	var qy: Quaternion = Quaternion(Vector3.UP, deg_to_rad(y_deg))
	var qz: Quaternion = Quaternion(Vector3.BACK, deg_to_rad(z_deg))
	return qy * qx * qz


# Combines two poses; bones in both get their rotations multiplied.
static func _merge(a: Dictionary, b: Dictionary) -> Dictionary:
	var out: Dictionary = a.duplicate()
	for bone: String in b.keys():
		var qb: Quaternion = b[bone]
		if out.has(bone):
			var qa: Quaternion = out[bone]
			out[bone] = qa * qb
		else:
			out[bone] = qb
	return out


# Scales a pose toward rest: 0 = rest, 1 = unchanged.
static func _scaled(pose: Dictionary, weight: float) -> Dictionary:
	var out: Dictionary = {}
	for bone: String in pose.keys():
		var q: Quaternion = pose[bone]
		out[bone] = Quaternion.IDENTITY.slerp(q, weight)
	return out


static func _key(time: float, pose: Dictionary) -> Dictionary:
	return {"t": time, "pose": pose}


static func _crouch(amount: float) -> Dictionary:
	return {
		"thigh_l": _rot(amount),
		"thigh_r": _rot(amount),
		"shin_l": _rot(-amount * 1.6),
		"shin_r": _rot(-amount * 1.6),
		"spine": _rot(-amount * 0.4),
	}


# Builds an Animation from keys sorted by time. Every bone used by any key gets
# one rotation track with a key at every keyed time.
static func _clip(length: float, keys: Array[Dictionary], loop: bool = false) -> Animation:
	var anim: Animation = Animation.new()
	anim.length = length
	anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	var bones: Dictionary = {}
	for k: Dictionary in keys:
		var pose: Dictionary = k["pose"]
		for bone: String in pose.keys():
			bones[bone] = true
	for bone: String in bones.keys():
		var track: int = anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(track, NodePath("%s:%s" % [SKELETON_PATH, bone]))
		for k: Dictionary in keys:
			var time: float = clampf(k["t"], 0.0, length)
			var pose: Dictionary = k["pose"]
			var q: Quaternion = Quaternion.IDENTITY
			if pose.has(bone):
				q = pose[bone]
			anim.rotation_track_insert_key(track, time, q)
	return anim


# --- Action clips ------------------------------------------------------------

static func _action_clip(action: ActionDefinition) -> Animation:
	var length: float = action.total_duration
	if action.has_active_windows():
		return _clip(length, _attack_keys(action))
	if action.has_tag("dodge"):
		return _clip(length, _dodge_keys(length))
	if action.has_tag("deflect") or action.has_tag("guard"):
		return _clip(length, _guard_keys(length))
	if action.has_tag("heal"):
		return _clip(length, _heal_keys(length))
	var keys: Array[Dictionary] = [
		_key(0.0, {}),
		_key(length * 0.3, _merge(_crouch(10.0), {"spine": _rot(-8.0)})),
		_key(length, {}),
	]
	return _clip(length, keys)


static func _attack_keys(action: ActionDefinition) -> Array[Dictionary]:
	var length: float = action.total_duration
	var first: float = clampf(action.first_active_time(), 0.0, length)
	var last: float = clampf(action.last_active_end(), first, length)
	var sweep: SweptVolume = null
	if not action.sweeps.is_empty():
		sweep = action.sweeps[0]
	var start_pose: Dictionary = _merge(_swing_pose(sweep, 0.0), _crouch(14.0))
	var mid_pose: Dictionary = _merge(_swing_pose(sweep, 0.5), _crouch(8.0))
	var end_pose: Dictionary = _merge(_swing_pose(sweep, 1.0), _crouch(8.0))
	var keys: Array[Dictionary] = []
	keys.append(_key(0.0, {}))
	keys.append(_key(first * 0.5, _scaled(start_pose, 0.5)))
	keys.append(_key(first, start_pose))
	keys.append(_key((first + last) * 0.5, mid_pose))
	keys.append(_key(last, end_pose))
	if last < length - 0.001:
		keys.append(_key(last + (length - last) * 0.4, _scaled(end_pose, 0.5)))
		keys.append(_key(length, {}))
	return keys


# Weapon-arm pose at progress u (0 = swing start, 1 = swing end) of the sweep.
static func _swing_pose(sweep: SweptVolume, u: float) -> Dictionary:
	var mode: SweptVolume.Mode = SweptVolume.Mode.ARC
	var a0: float = -70.0
	var a1: float = 70.0
	var curve: float = 1.0
	if sweep != null:
		mode = sweep.mode
		a0 = sweep.start_angle_deg
		a1 = sweep.end_angle_deg
		curve = sweep.ease_curve
	var e: float = ease(clampf(u, 0.0, 1.0), curve)
	match mode:
		SweptVolume.Mode.SLAM:
			var elevation: float = lerpf(a0, a1, e)
			return {
				"upper_arm_r": _rot(90.0 + elevation),
				"forearm_r": _rot(lerpf(40.0, 5.0, e)),
				"upper_arm_l": _rot(60.0 + elevation * 0.5, 0.0, 10.0),
				"chest": _rot(lerpf(15.0, -35.0, e)),
				"spine": _rot(lerpf(8.0, -20.0, e)),
				"head": _rot(lerpf(10.0, -15.0, e)),
			}
		SweptVolume.Mode.THRUST:
			return {
				"chest": _rot(-8.0 * e, lerpf(-30.0, 25.0, e)),
				"pelvis": _rot(0.0, lerpf(-12.0, 10.0, e)),
				"shoulder_r": _rot(0.0, lerpf(0.0, 15.0, e)),
				"upper_arm_r": _rot(lerpf(30.0, 85.0, e)),
				"forearm_r": _rot(lerpf(110.0, 5.0, e)),
				"upper_arm_l": _rot(30.0, 0.0, 15.0),
			}
		SweptVolume.Mode.SHOCKWAVE:
			return {
				"upper_arm_r": _rot(lerpf(170.0, 35.0, e)),
				"upper_arm_l": _rot(lerpf(170.0, 35.0, e)),
				"forearm_r": _rot(lerpf(20.0, 10.0, e)),
				"forearm_l": _rot(lerpf(20.0, 10.0, e)),
				"chest": _rot(lerpf(20.0, -40.0, e)),
				"spine": _rot(lerpf(10.0, -25.0, e)),
				"head": _rot(lerpf(15.0, -20.0, e)),
			}
		_:
			var angle: float = lerpf(a0, a1, e)
			return {
				"pelvis": _rot(0.0, angle * 0.2),
				"spine": _rot(0.0, angle * 0.3),
				"chest": _rot(0.0, angle * 0.6),
				"shoulder_r": _rot(0.0, angle * 0.3),
				"upper_arm_r": _rot(80.0, angle * 0.5),
				"forearm_r": _rot(30.0),
				"upper_arm_l": _rot(25.0, 0.0, 15.0),
				"head": _rot(0.0, -angle * 0.3),
			}


# --- Defensive and utility key sets (shared by actions and generic clips) ----

static func _dodge_keys(length: float) -> Array[Dictionary]:
	var deep: Dictionary = _merge(_crouch(45.0), {
		"spine": _rot(-30.0),
		"chest": _rot(-15.0, 0.0, 12.0),
		"upper_arm_r": _rot(-30.0),
		"upper_arm_l": _rot(-30.0),
		"head": _rot(10.0),
	})
	var keys: Array[Dictionary] = [
		_key(0.0, {}),
		_key(length * 0.25, deep),
		_key(length * 0.65, _scaled(deep, 0.7)),
		_key(length, {}),
	]
	return keys


static func _guard_pose() -> Dictionary:
	return {
		"upper_arm_r": _rot(35.0, 0.0, -25.0),
		"forearm_r": _rot(115.0, 35.0),
		"upper_arm_l": _rot(20.0, 0.0, 12.0),
		"chest": _rot(-4.0, -8.0),
		"thigh_l": _rot(8.0),
		"thigh_r": _rot(8.0),
		"shin_l": _rot(-14.0),
		"shin_r": _rot(-14.0),
	}


static func _guard_keys(length: float) -> Array[Dictionary]:
	var held: Dictionary = _guard_pose()
	var up_time: float = minf(0.12, length * 0.3)
	var keys: Array[Dictionary] = [
		_key(0.0, {}),
		_key(up_time, held),
		_key(length * 0.85, held),
		_key(length, {}),
	]
	return keys


static func _heal_pose() -> Dictionary:
	return {
		"upper_arm_l": _rot(40.0, 0.0, 15.0),
		"forearm_l": _rot(125.0, -30.0),
		"chest": _rot(-8.0),
		"head": _rot(-14.0),
		"thigh_l": _rot(6.0),
		"thigh_r": _rot(6.0),
		"shin_l": _rot(-10.0),
		"shin_r": _rot(-10.0),
	}


static func _heal_keys(length: float) -> Array[Dictionary]:
	var held: Dictionary = _heal_pose()
	var keys: Array[Dictionary] = [
		_key(0.0, {}),
		_key(length * 0.25, held),
		_key(length * 0.8, held),
		_key(length, {}),
	]
	return keys


# --- Generic clips -------------------------------------------------------------

static func _generic_clip(clip_name: String) -> Animation:
	match clip_name:
		"idle":
			return _cycle_clip(1.6, "idle")
		"walk":
			return _cycle_clip(1.0, "walk")
		"run":
			return _cycle_clip(0.7, "run")
		"guard":
			return _cycle_clip(0.8, "guard")
		"hit_light":
			return _clip(0.35, _hit_keys(0.35, 1.0))
		"hit_heavy":
			return _clip(0.6, _hit_keys(0.6, 2.2))
		"stagger":
			return _clip(1.2, _stagger_keys())
		"fall":
			return _clip(1.5, _fall_keys())
		"deflect":
			return _clip(0.3, _deflect_keys())
		"dodge":
			return _clip(0.5, _dodge_keys(0.5))
		"heal":
			return _clip(1.3, _heal_keys(1.3))
		"hover_idle":
			return _cycle_clip(2.2, "hover_idle")
		"glide":
			return _cycle_clip(1.2, "glide")
		"crawl_idle":
			return _cycle_clip(1.8, "crawl_idle")
		"crawl":
			return _cycle_clip(0.9, "crawl")
	return _clip(1.0, [_key(0.0, {}), _key(1.0, {})])


static func _cycle_clip(length: float, kind: String) -> Animation:
	var keys: Array[Dictionary] = []
	for i: int in CYCLE_STEPS + 1:
		var phase: float = float(i) / float(CYCLE_STEPS)
		keys.append(_key(length * phase, _cycle_pose(kind, phase)))
	return _clip(length, keys, true)


# Pose of a looping clip at phase 0..1; phase 1 equals phase 0 so loops are seamless.
static func _cycle_pose(kind: String, phase: float) -> Dictionary:
	var s: float = sin(TAU * phase)
	var c: float = cos(TAU * phase)
	match kind:
		"idle":
			return {
				"chest": _rot(2.5 * s),
				"spine": _rot(1.0 * s),
				"head": _rot(-1.5 * s),
				"upper_arm_r": _rot(0.0, 0.0, -4.0 - 1.5 * s),
				"upper_arm_l": _rot(0.0, 0.0, 4.0 + 1.5 * s),
				"forearm_r": _rot(12.0),
				"forearm_l": _rot(12.0),
			}
		"walk":
			return _stride_pose(s, c, 30.0, 30.0, 25.0, 20.0, -4.0, 6.0)
		"run":
			return _stride_pose(s, c, 55.0, 50.0, 45.0, 85.0, -14.0, 10.0)
		"guard":
			return _merge(_guard_pose(), {"chest": _rot(1.5 * s), "forearm_r": _rot(2.0 * s)})
		"hover_idle":
			return _merge({
				"pelvis": _rot(3.0 * s, 0.0, 2.0 * c),
				"spine": _rot(-1.5 * s),
				"chest": _rot(2.0 * c),
				"head": _rot(-2.0 * s, 4.0 * c),
				"upper_arm_r": _rot(8.0, 0.0, -10.0 - 3.0 * s),
				"upper_arm_l": _rot(8.0, 0.0, 10.0 + 3.0 * s),
				"forearm_r": _rot(25.0),
				"forearm_l": _rot(25.0),
			}, _skirt_pose(phase, 0.0, 7.0))
		"glide":
			return _merge({
				"pelvis": _rot(-10.0),
				"spine": _rot(-6.0),
				"chest": _rot(-4.0, 3.0 * s),
				"head": _rot(12.0),
				"upper_arm_r": _rot(-30.0 + 5.0 * s, 0.0, -15.0),
				"upper_arm_l": _rot(-30.0 - 5.0 * s, 0.0, 15.0),
				"forearm_r": _rot(15.0),
				"forearm_l": _rot(15.0),
			}, _skirt_pose(phase, -28.0, 10.0))
		"crawl_idle":
			return _crawl_pose(0.0, 0.0, s)
		"crawl":
			return _crawl_pose(s, c, 0.0)
	return {}


# All fours (S2.10): the pelvis pitches the body forward, legs and arms swing
# back down to the surface, the head looks ahead. stride (sin of the phase)
# moves diagonal pairs together; lift (cos) raises the swinging limbs.
static func _crawl_pose(stride: float, lift: float, breathe: float) -> Dictionary:
	return {
		"pelvis": _rot(-65.0),
		"spine": _rot(-8.0 + 2.0 * breathe),
		"chest": _rot(-6.0, 6.0 * stride),
		"neck": _rot(25.0),
		"head": _rot(30.0, -8.0 * stride),
		"thigh_l": _rot(65.0 + 22.0 * stride),
		"thigh_r": _rot(65.0 - 22.0 * stride),
		"shin_l": _rot(-30.0 - 25.0 * maxf(0.0, lift)),
		"shin_r": _rot(-30.0 - 25.0 * maxf(0.0, -lift)),
		"upper_arm_r": _rot(65.0 + 25.0 * stride),
		"upper_arm_l": _rot(65.0 - 25.0 * stride),
		"forearm_r": _rot(15.0 + 20.0 * maxf(0.0, -lift)),
		"forearm_l": _rot(15.0 + 20.0 * maxf(0.0, lift)),
	}


# Skirt strips: a common lean (negative = trailing back) plus a flutter whose
# phase differs per strip so the hem ripples.
static func _skirt_pose(phase: float, lean: float, flutter: float) -> Dictionary:
	var out: Dictionary = {}
	for i: int in MAX_SKIRT_STRIPS:
		var offset: float = float(i) * 0.37
		var wave: float = sin(TAU * (phase + offset))
		out[MannequinRig.skirt_bone(i)] = _rot(lean + flutter * wave, 0.0, flutter * 0.4 * cos(TAU * (phase + offset)))
	return out


static func _stride_pose(s: float, c: float, thigh: float, shin: float, arm: float, elbow: float, lean: float, twist: float) -> Dictionary:
	return {
		"thigh_l": _rot(thigh * s),
		"thigh_r": _rot(-thigh * s),
		"shin_l": _rot(-shin * maxf(0.0, c)),
		"shin_r": _rot(-shin * maxf(0.0, -c)),
		"upper_arm_r": _rot(arm * s),
		"upper_arm_l": _rot(-arm * s),
		"forearm_r": _rot(elbow),
		"forearm_l": _rot(elbow),
		"spine": _rot(lean),
		"chest": _rot(0.0, twist * s),
		"pelvis": _rot(0.0, -twist * 0.5 * s),
	}


static func _hit_keys(length: float, strength: float) -> Array[Dictionary]:
	var flinch: Dictionary = {
		"spine": _rot(12.0 * strength),
		"chest": _rot(10.0 * strength, 6.0 * strength),
		"head": _rot(14.0 * strength, -8.0 * strength),
		"upper_arm_r": _rot(0.0, 0.0, 10.0 * strength),
		"upper_arm_l": _rot(0.0, 0.0, -10.0 * strength),
		"thigh_l": _rot(6.0 * strength),
		"thigh_r": _rot(6.0 * strength),
		"shin_l": _rot(-10.0 * strength),
		"shin_r": _rot(-10.0 * strength),
	}
	var keys: Array[Dictionary] = [
		_key(0.0, {}),
		_key(length * 0.22, flinch),
		_key(length * 0.55, _scaled(flinch, 0.5)),
		_key(length, {}),
	]
	return keys


static func _stagger_keys() -> Array[Dictionary]:
	var back: Dictionary = {
		"spine": _rot(22.0),
		"chest": _rot(18.0),
		"head": _rot(22.0),
		"upper_arm_r": _rot(0.0, 0.0, 35.0),
		"upper_arm_l": _rot(0.0, 0.0, -35.0),
		"thigh_l": _rot(10.0),
		"thigh_r": _rot(-10.0),
	}
	var sway_left: Dictionary = {
		"spine": _rot(14.0, 12.0),
		"chest": _rot(12.0, 20.0, 8.0),
		"head": _rot(16.0, -10.0),
		"upper_arm_r": _rot(10.0, 0.0, 25.0),
		"upper_arm_l": _rot(10.0, 0.0, -25.0),
		"thigh_l": _rot(-8.0),
		"thigh_r": _rot(12.0),
	}
	var sway_right: Dictionary = {
		"spine": _rot(18.0, -10.0),
		"chest": _rot(15.0, -18.0, -8.0),
		"head": _rot(26.0, 8.0),
		"upper_arm_r": _rot(10.0, 0.0, 20.0),
		"upper_arm_l": _rot(10.0, 0.0, -20.0),
		"thigh_l": _rot(10.0),
		"thigh_r": _rot(-8.0),
	}
	var keys: Array[Dictionary] = [
		_key(0.0, {}),
		_key(0.15, back),
		_key(0.5, sway_left),
		_key(0.85, sway_right),
		_key(1.2, {}),
	]
	return keys


static func _fall_keys() -> Array[Dictionary]:
	var tipping: Dictionary = {
		"pelvis": _rot(25.0),
		"spine": _rot(15.0),
		"chest": _rot(12.0),
		"head": _rot(18.0),
		"upper_arm_r": _rot(0.0, 0.0, 45.0),
		"upper_arm_l": _rot(0.0, 0.0, -45.0),
		"thigh_l": _rot(15.0),
		"shin_l": _rot(-25.0),
	}
	var down: Dictionary = {
		"pelvis": _rot(85.0),
		"spine": _rot(6.0),
		"chest": _rot(4.0),
		"head": _rot(10.0, 15.0),
		"upper_arm_r": _rot(0.0, 0.0, 50.0),
		"upper_arm_l": _rot(0.0, 0.0, -60.0),
		"thigh_l": _rot(10.0, 0.0, -8.0),
		"thigh_r": _rot(-5.0, 0.0, 10.0),
		"shin_l": _rot(-20.0),
	}
	var keys: Array[Dictionary] = [
		_key(0.0, {}),
		_key(0.35, tipping),
		_key(1.0, down),
		_key(1.5, down),
	]
	return keys


static func _deflect_keys() -> Array[Dictionary]:
	var raised: Dictionary = {
		"upper_arm_r": _rot(45.0, 0.0, -10.0),
		"forearm_r": _rot(100.0, -20.0),
		"chest": _rot(0.0, 14.0),
		"spine": _rot(-4.0),
	}
	var across: Dictionary = {
		"upper_arm_r": _rot(35.0, 0.0, -30.0),
		"forearm_r": _rot(115.0, 55.0),
		"chest": _rot(-4.0, -14.0),
		"spine": _rot(-6.0),
	}
	var keys: Array[Dictionary] = [
		_key(0.0, {}),
		_key(0.07, raised),
		_key(0.17, across),
		_key(0.3, {}),
	]
	return keys
