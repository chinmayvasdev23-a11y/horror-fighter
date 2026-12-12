class_name RailView
extends Node3D
# The first-person camera of a path scene (S5.7, technical design 9 and 11.5):
# a PathFollow3D carries the eye along the scene's Path3D, the player looks
# around inside the scene's limits (right stick, mouse, or the move keys, as
# the walking is automatic), and what they look at is picked, timed and acted
# on. RailStage connects it to a Sequencer: the stage calls travel_to() and
# show_*(), the view answers with signals; it decides nothing about the story.
# The owner calls advance() each frame (movement and look). The gaze runs in
# _physics_process, where the space state is safe to ray-cast.

# A game action was pressed while the scene is up and the gaze did not use it.
signal action_pressed(action: StringName)
signal skip_requested
signal choice_selected(index: int)
# Something was examined or found (not a choice answer).
signal object_activated(object_id: StringName)
signal hotspot_found(collectible_id: StringName)

# Degrees per second at full stick, slower than the fight camera.
const STICK_SPEED_DEG: float = 90.0
# The same feel as the fight camera (CameraRig).
const MOUSE_DEG_PER_PIXEL: float = 0.12
const NOTE_SECONDS: float = 4.5
const SKIP_SLACK: float = 0.05
const WORLD_MASK: int = 1 << 0
# The "look here" spot of an answer with nothing to look at: how far ahead of
# the eye, how far below and apart (degrees), and its size.
const SPOT_DISTANCE: float = 2.0
const SPOT_PITCH_DEG: float = 22.0
const SPOT_SPREAD_DEG: float = 24.0
# Large enough that looking at the name above the spot counts too.
const SPOT_RADIUS: float = 0.24
const SPOT_DWELL: float = 1.5

var def: RailSceneDef = null
var motion: RailMotion = RailMotion.new()
var look: RailLook = RailLook.new()
var gaze: GazeTracker = GazeTracker.new()
var shake: CameraShake = CameraShake.new()
var camera: Camera3D = null
var hud: RailHud = null

var _path: Path3D = null
var _follow: PathFollow3D = null
var _head: Node3D = null
var _open: bool = false
# The resting view's turn away from the path, at the start and end of a travel.
var _face_from: float = 0.0
var _face_to: float = 0.0
var _mouse_delta: Vector2 = Vector2.ZERO
var _mouse_before: Input.MouseMode = Input.MOUSE_MODE_VISIBLE
var _shake_strength: float = 0.0
var _shake_left: float = 0.0
# collectible_id -> true, and object_id -> true for what has been examined.
var _found: Dictionary = {}
var _examined: Dictionary = {}
var _choice_id: StringName = &""
var _options: Array[ChoiceOption] = []
var _choice_seconds: float = 0.0
var _choice_left: float = 0.0
# One thing to look at per option: the scene's object, or a spot made for it.
var _answers: Array[RailObjectDef] = []
# Answers still to be set up (done in the physics step, where walls are known).
var _answers_due: bool = false
var _hint_action: StringName = &""
# Stick and trigger actions now held, so motion events press only once.
var _held: Dictionary = {}


func _init() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_path = Path3D.new()
	_path.name = "Path"
	add_child(_path)
	_follow = PathFollow3D.new()
	_follow.name = "Follow"
	_follow.loop = false
	_follow.rotation_mode = PathFollow3D.ROTATION_NONE
	# Cubic sampling between baked points makes the speed waver over the cap.
	_follow.cubic_interp = false
	_path.add_child(_follow)
	_head = Node3D.new()
	_head.name = "Head"
	_follow.add_child(_head)
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.near = 0.05
	camera.far = 200.0
	_head.add_child(camera)
	hud = RailHud.new()
	hud.name = "Hud"
	add_child(hud)


func _ready() -> void:
	SettingsService.changed.connect(_on_setting_changed)


func _exit_tree() -> void:
	close()
	if SettingsService.changed.is_connected(_on_setting_changed):
		SettingsService.changed.disconnect(_on_setting_changed)


# Sets the scene up at the start of its path. Call before open().
func load_scene(scene: RailSceneDef) -> void:
	def = scene
	_path.curve = scene.path
	_head.position = Vector3(0.0, scene.eye_height, 0.0)
	motion.reset(0.0)
	look.set_limits(scene.yaw_limit_deg, scene.pitch_up_deg, scene.pitch_down_deg)
	look.snap(RailMotion.heading_at(scene.path, 0.0))
	gaze.reset()
	_examined.clear()
	_face_from = 0.0
	_face_to = 0.0


# Collectibles already found (from the save); they stay quiet.
func set_found(collectible_ids: Array) -> void:
	_found.clear()
	for id: Variant in collectible_ids:
		_found[StringName(str(id))] = true


func is_found(collectible_id: StringName) -> bool:
	return _found.has(collectible_id)


# Takes the screen: the camera, the mouse and the overlay.
func open() -> void:
	if _open or def == null:
		return
	_open = true
	_mouse_before = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_mouse_delta = Vector2.ZERO
	camera.fov = SettingsService.get_float("display/fov")
	_place()
	camera.make_current()
	hud.open()


func close() -> void:
	if not _open:
		return
	_open = false
	hide_choice()
	hud.close()
	gaze.reset()
	_hint_action = &""
	_held.clear()
	_shake_left = 0.0
	Input.mouse_mode = _mouse_before


func is_open() -> bool:
	return _open


func is_moving() -> bool:
	return motion.is_moving()


# Where the eye is in the world.
func eye() -> Vector3:
	return _head.global_position


# The heading the view rests at: the path's direction, turned as the mark asks.
func want_heading() -> float:
	var face: float = lerp_angle(_face_from, _face_to, motion.fraction())
	return RailMotion.heading_at(def.path, motion.distance, look.base_yaw) + face


# Starts walking to a mark and returns the seconds it takes (0 for an unknown
# mark). `speed` 0 uses the scene's speed; nothing goes over the comfort cap.
func travel_to(mark_id: StringName, speed: float) -> float:
	var mark: RailMarkDef = def.mark(mark_id) if def != null else null
	if mark == null:
		push_warning("RailView: unknown mark %s" % mark_id)
		return 0.0
	_face_from = lerp_angle(_face_from, _face_to, motion.fraction())
	_face_to = deg_to_rad(mark.face_yaw_deg)
	var pace: float = speed if speed > 0.0 else def.speed
	var seconds: float = motion.start(mark_id, clampf(mark.distance, 0.0, def.length()), minf(pace, RailSceneDef.MAX_SPEED))
	if seconds <= 0.0:
		_face_from = _face_to
	return seconds


# The travel to `mark_id` is over: stand there, facing as the mark asks.
func end_travel(mark_id: StringName) -> void:
	if def == null or mark_id != motion.target_mark:
		return
	# A skip cut the walk short; a sliver left by rounding is not one.
	var skipped: bool = motion.remaining() > SKIP_SLACK
	motion.arrive(mark_id)
	_face_from = _face_to
	if skipped:
		look.base_yaw = want_heading()
	_place()


# Camera shake from the sequence, scaled by the comfort setting.
func add_shake(strength: float, seconds: float) -> void:
	_shake_strength = clampf(strength, 0.0, 1.0)
	_shake_left = maxf(seconds, 0.0)
	shake.add(_shake_strength)


# Turns the view toward a world point, as far as the limits allow.
func look_toward(point: Vector3) -> void:
	var off: Vector2 = RailLook.offsets_to(eye(), point, look.base_yaw)
	look.add(off.x - look.yaw, off.y - look.pitch)
	_place()


# Movement, look and the choice timer.
func advance(delta: float) -> void:
	if not _open:
		return
	motion.advance(delta)
	look.turn_toward(want_heading(), delta)
	_apply_look_input(delta)
	if _shake_left > 0.0:
		_shake_left -= delta
		shake.trauma = maxf(shake.trauma, _shake_strength)
	shake.comfort_scale = SettingsService.get_float("comfort/camera_shake")
	var offset: Vector3 = shake.tick(delta)
	_place()
	# Shake in pitch and yaw only: the view never rolls.
	camera.rotation = Vector3(offset.x, offset.y, 0.0)
	hud.advance(delta)
	if not _options.is_empty() and _choice_seconds > 0.0:
		_choice_left = maxf(_choice_left - delta, 0.0)
		hud.set_time_left(_choice_left / _choice_seconds)
	_place_markers()


# One gaze step: pick what is looked at, run its timer, act when it completes.
func look_step(delta: float) -> void:
	if not _open:
		return
	if _answers_due:
		_answers_due = false
		_set_up_answers()
		_place_markers()
	var seen: RailObjectDef = gaze.pick(eye(), look.forward(), gaze_objects(), _blocked)
	var done: RailObjectDef = gaze.update(delta, seen)
	if done != null:
		_activate(done)
	_show_reticle()


# The objects that react to the gaze right now: during a choice its answers,
# otherwise what can still be examined; hidden collectibles both times.
func gaze_objects() -> Array[RailObjectDef]:
	var out: Array[RailObjectDef] = []
	if def == null:
		return out
	for o: RailObjectDef in def.objects:
		if o.is_collectible():
			if not _found.has(o.collectible_id):
				out.append(o)
		elif not o.is_choice() and _options.is_empty() and not _examined.has(o.object_id):
			out.append(o)
	out.append_array(_answers)
	return out


# What answers option `index` of the open choice, or null.
func answer_object(index: int) -> RailObjectDef:
	return _answers[index] if index >= 0 and index < _answers.size() else null


# True when that answer is a spot made for it rather than a thing in the scene.
func is_spot(index: int) -> bool:
	var object: RailObjectDef = answer_object(index)
	return object != null and def.choice_object(_choice_id, object.option_id) != object


# A game action was pressed. Interact and light attack select what is looked
# at and go no further; anything else is for the sequence.
func press(action: StringName) -> void:
	if not _open:
		return
	if action == InputActions.INTERACT or action == InputActions.ATTACK_LIGHT:
		var chosen: RailObjectDef = gaze.confirm()
		if chosen != null:
			_activate(chosen)
			_show_reticle()
			return
	if action == InputActions.SKIP:
		skip_requested.emit()
	action_pressed.emit(action)


func show_line(speaker_key: String, text_key: String) -> void:
	hud.show_line(speaker_key, text_key)


func hide_line() -> void:
	hud.hide_line()


func show_input_hint(action: StringName) -> void:
	_hint_action = action
	hud.show_hint(tr("RAIL_CONTINUE_HINT") % _binding_names(action))


func hide_input_hint() -> void:
	_hint_action = &""
	hud.hide_hint()


# Offers a choice. Every answer is given by looking: at its object in the scene,
# or, when it has none the player could look at from here, at a spot ahead with
# its name, so a choice can never be stuck.
func show_choice(choice_id: StringName, prompt_key: String, options: Array[ChoiceOption], seconds: float) -> void:
	hide_choice()
	_choice_id = choice_id
	_options = options.duplicate()
	_choice_seconds = maxf(seconds, 0.0)
	_choice_left = _choice_seconds
	_answers_due = true
	gaze.reset()
	hud.show_choice(prompt_key, _choice_seconds > 0.0)


func hide_choice() -> void:
	if _options.is_empty():
		return
	_choice_id = &""
	_options = []
	_answers = []
	_answers_due = false
	gaze.reset()
	hud.hide_choice()


func _physics_process(delta: float) -> void:
	look_step(delta)


func _unhandled_input(event: InputEvent) -> void:
	if not _open:
		return
	if event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_mouse_delta += (event as InputEventMouseMotion).relative
		return
	for action: StringName in InputActions.all_actions():
		if not InputMap.has_action(action):
			continue
		if event.is_action_released(action):
			_held.erase(action)
		elif event.is_action_pressed(action) and not _held.has(action):
			if event is InputEventJoypadMotion:
				_held[action] = true
			press(action)


# Adds mouse movement in pixels to the next advance() (also used by tests).
func add_mouse(pixels: Vector2) -> void:
	_mouse_delta += pixels


func _apply_look_input(delta: float) -> void:
	var stick: Vector2 = Input.get_vector(InputActions.CAMERA_LEFT, InputActions.CAMERA_RIGHT, InputActions.CAMERA_DOWN, InputActions.CAMERA_UP)
	stick += Input.get_vector(InputActions.MOVE_LEFT, InputActions.MOVE_RIGHT, InputActions.MOVE_BACK, InputActions.MOVE_FORWARD)
	stick = stick.limit_length(1.0) * deg_to_rad(STICK_SPEED_DEG * SettingsService.get_float("gameplay/camera_sensitivity")) * delta
	var mouse: Vector2 = _mouse_delta * deg_to_rad(MOUSE_DEG_PER_PIXEL * SettingsService.get_float("gameplay/mouse_sensitivity"))
	_mouse_delta = Vector2.ZERO
	var invert_x: float = -1.0 if SettingsService.get_bool("gameplay/camera_invert_x") else 1.0
	var invert_y: float = -1.0 if SettingsService.get_bool("gameplay/camera_invert_y") else 1.0
	# Stick up is positive, mouse up is negative: both look up.
	look.add(-(stick.x + mouse.x) * invert_x, (stick.y - mouse.y) * invert_y)


func _place() -> void:
	if def == null:
		return
	if _follow.is_inside_tree():
		_follow.progress = motion.distance
	_head.rotation = Vector3(look.pitch, look.view_yaw(), 0.0)


# A wall between the eye and the object; a hit on the object's own body (inside
# its sphere) does not count.
func _blocked(from: Vector3, object: RailObjectDef) -> bool:
	if not is_inside_tree():
		return false
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, object.position, WORLD_MASK)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return false
	var at: Vector3 = hit["position"]
	return at.distance_to(object.position) > object.radius


func _activate(object: RailObjectDef) -> void:
	if object.is_choice():
		for i: int in _options.size():
			if _options[i].option_id == object.option_id:
				choice_selected.emit(i)
				return
		return
	if object.line_key != "":
		hud.show_note(object.line_key, NOTE_SECONDS)
	if object.is_collectible():
		_found[object.collectible_id] = true
		hotspot_found.emit(object.collectible_id)
	else:
		_examined[object.object_id] = true
	object_activated.emit(object.object_id)


func _show_reticle() -> void:
	var on: bool = gaze.is_on_target()
	# A hidden collectible has no name until it is found.
	var name_key: String = gaze.target.label_key if on and not gaze.target.is_collectible() else ""
	hud.set_reticle(gaze.fraction(), on, name_key)


func _set_up_answers() -> void:
	var heading: float = RailMotion.heading_at(def.path, motion.distance, look.base_yaw) + _face_to
	var missing: PackedInt32Array = PackedInt32Array()
	_answers = []
	for i: int in _options.size():
		var object: RailObjectDef = def.choice_object(_choice_id, _options[i].option_id)
		if object != null:
			var near: bool = eye().distance_to(object.position) <= object.max_distance
			if not near or not look.reaches(eye(), object.position, object.radius, heading) or _blocked(eye(), object):
				object = null
		if object == null:
			missing.append(i)
		_answers.append(object)
	for k: int in missing.size():
		_answers[missing[k]] = _spot(missing[k], k, missing.size(), heading)


# A spot ahead and below the resting view; several stand side by side.
func _spot(index: int, place: int, count: int, heading: float) -> RailObjectDef:
	var side: float = deg_to_rad(SPOT_SPREAD_DEG) * (float(count - 1) * 0.5 - float(place))
	side = clampf(side, -look.yaw_limit, look.yaw_limit)
	var down: float = minf(deg_to_rad(SPOT_PITCH_DEG), look.pitch_down)
	var spot: RailObjectDef = RailObjectDef.new()
	spot.object_id = StringName("spot_%d" % index)
	spot.choice_id = _choice_id
	spot.option_id = _options[index].option_id
	spot.position = eye() + Basis.from_euler(Vector3(-down, heading + side, 0.0)) * Vector3.FORWARD * SPOT_DISTANCE
	spot.radius = SPOT_RADIUS
	spot.dwell = SPOT_DWELL
	return spot


func _place_markers() -> void:
	if not camera.is_inside_tree():
		return
	for i: int in _answers.size():
		var object: RailObjectDef = _answers[i]
		var spot: bool = is_spot(i)
		var above: Vector3 = object.position if spot else object.position + Vector3.UP * (object.radius + 0.1)
		hud.set_marker(i, _options[i].text_key, camera.unproject_position(above), camera.is_position_behind(above), spot)
	hud.settle_markers()


# The first keyboard or mouse binding and the first gamepad binding.
func _binding_names(action: StringName) -> String:
	var keys: String = ""
	var pad: String = ""
	if InputMap.has_action(action):
		for event: InputEvent in InputMap.action_get_events(action):
			var text: String = InputNames.binding_text(InputActions.event_to_dict(event), tr)
			if event is InputEventJoypadButton or event is InputEventJoypadMotion:
				if pad == "":
					pad = text
			elif keys == "":
				keys = text
	if keys != "" and pad != "":
		return "%s / %s" % [keys, pad]
	return keys + pad


func _on_setting_changed(key: String, _value: Variant) -> void:
	if key.begins_with("captions/"):
		hud.refresh()
	elif key == "display/fov" and camera != null:
		camera.fov = SettingsService.get_float("display/fov")
	elif key == "controls/remaps" and _hint_action != &"":
		show_input_hint(_hint_action)
