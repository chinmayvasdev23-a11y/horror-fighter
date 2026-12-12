class_name PlaceholderRail
extends RefCounted
# A code-built first-person path scene (S5.7): a short corridor with a
# portrait to examine, a doll hidden behind a chair, and two doors that answer
# a choice (a third answer has nothing to look at, so it gets a spot). Story
# text and art are placeholders until the content work.

const SCENE_ID: StringName = &"placeholder_corridor"
const CHOICE: StringName = &"rail_door"
const DOLL: StringName = &"collectible_corridor_doll"
const FLAG_PORTRAIT: StringName = &"saw_portrait"

const PORTRAIT_AT: Vector3 = Vector3(-1.45, 1.65, -3.9)
const DOLL_AT: Vector3 = Vector3(1.22, 0.24, -6.2)
const LEFT_DOOR_AT: Vector3 = Vector3(-0.78, 1.25, -11.93)
const RIGHT_DOOR_AT: Vector3 = Vector3(0.78, 1.25, -11.93)
const PORTRAIT_STOP: float = 3.0
const DOORS_STOP: float = 8.4

const HALF_WIDTH: float = 1.5
const HEIGHT: float = 3.0
const NEAR_Z: float = 1.5
const FAR_Z: float = -12.0


static func definition() -> RailSceneDef:
	var scene: RailSceneDef = RailSceneDef.new()
	scene.scene_id = SCENE_ID
	var path: Curve3D = Curve3D.new()
	path.add_point(Vector3(0.0, 0.0, 0.0))
	path.add_point(Vector3(0.0, 0.0, -10.0))
	scene.path = path
	var marks: Array[RailMarkDef] = [_mark(&"portrait", PORTRAIT_STOP, 40.0), _mark(&"doors", DOORS_STOP, 0.0)]
	scene.marks = marks

	var portrait: RailObjectDef = _object(&"portrait", PORTRAIT_AT, 0.45, 1.0)
	portrait.label_key = "RAIL_PORTRAIT"
	portrait.line_key = "RAIL_PORTRAIT_NOTE"
	portrait.set_flag = FLAG_PORTRAIT
	var doll: RailObjectDef = _object(&"doll", DOLL_AT, 0.25, 0.8)
	doll.collectible_id = DOLL
	doll.line_key = "RAIL_DOLL_FOUND"
	var left: RailObjectDef = _object(&"left_door", LEFT_DOOR_AT, 0.55, 1.5)
	left.label_key = "RAIL_LEFT_DOOR"
	left.choice_id = CHOICE
	left.option_id = &"left"
	var right: RailObjectDef = _object(&"right_door", RIGHT_DOOR_AT, 0.55, 1.5)
	right.label_key = "RAIL_RIGHT_DOOR"
	right.choice_id = CHOICE
	right.option_id = &"right"
	var objects: Array[RailObjectDef] = [portrait, doll, left, right]
	scene.objects = objects
	scene.sequence = _sequence()
	return scene


static func _sequence() -> CinematicSequence:
	var sequence: CinematicSequence = CinematicSequence.new()
	sequence.sequence_id = SCENE_ID
	var choice: ChoiceStep = ChoiceStep.new()
	choice.choice_id = CHOICE
	choice.prompt_key = "RAIL_WHICH_DOOR"
	var options: Array[ChoiceOption] = [
		_option(&"left", "RAIL_OPEN_LEFT"),
		_option(&"right", "RAIL_OPEN_RIGHT"),
		_option(&"wait", "RAIL_WAIT"),
	]
	choice.options = options
	var shake: CameraShakeStep = CameraShakeStep.new()
	shake.strength = 0.6
	shake.duration = 0.5
	var steps: Array[SequenceStep] = [
		_travel(&"portrait"),
		_line("RAIL_LINE_PORTRAIT"),
		_travel(&"doors"),
		_line("RAIL_LINE_DOORS"),
		choice,
		_line("RAIL_LINE_LEFT", &"left"),
		_end(),
		shake,
		_line("RAIL_LINE_RIGHT"),
		_end(),
		_line("RAIL_LINE_WAIT", &"wait"),
	]
	shake.label = &"right"
	sequence.steps = steps
	return sequence


static func _mark(id: StringName, distance: float, face: float) -> RailMarkDef:
	var mark: RailMarkDef = RailMarkDef.new()
	mark.mark_id = id
	mark.distance = distance
	mark.face_yaw_deg = face
	return mark


static func _object(id: StringName, at: Vector3, radius: float, dwell: float) -> RailObjectDef:
	var object: RailObjectDef = RailObjectDef.new()
	object.object_id = id
	object.position = at
	object.radius = radius
	object.dwell = dwell
	return object


static func _travel(mark: StringName) -> TravelStep:
	var step: TravelStep = TravelStep.new()
	step.mark = mark
	return step


static func _line(text_key: String, label: StringName = &"") -> LineStep:
	var step: LineStep = LineStep.new()
	step.speaker_key = "RAIL_NARRATOR"
	step.text_key = text_key
	step.label = label
	return step


static func _end() -> JumpStep:
	var step: JumpStep = JumpStep.new()
	step.target = JumpStep.END
	return step


static func _option(id: StringName, text_key: String) -> ChoiceOption:
	var option: ChoiceOption = ChoiceOption.new()
	option.option_id = id
	option.text_key = text_key
	option.target = id
	return option


# The corridor around the path: walls, floor and ceiling (on the world layer,
# so they hide things from the gaze), the things to look at, and dim light.
static func build_world(parent: Node3D) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "Corridor"
	parent.add_child(root)
	var environment: WorldEnvironment = WorldEnvironment.new()
	var air: Environment = Environment.new()
	air.background_mode = Environment.BG_COLOR
	air.background_color = Color(0.02, 0.018, 0.025)
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color(0.45, 0.42, 0.55)
	air.ambient_light_energy = 0.5
	environment.environment = air
	root.add_child(environment)

	var length: float = NEAR_Z - FAR_Z
	var middle: float = (NEAR_Z + FAR_Z) * 0.5
	var wall: Color = Color(0.2, 0.17, 0.2)
	_box(root, Vector3(0.0, -0.1, middle), Vector3(HALF_WIDTH * 2.0, 0.2, length), Color(0.12, 0.09, 0.08), true)
	_box(root, Vector3(0.0, HEIGHT + 0.1, middle), Vector3(HALF_WIDTH * 2.0, 0.2, length), Color(0.08, 0.07, 0.09), true)
	for side: float in [-1.0, 1.0]:
		_box(root, Vector3(side * (HALF_WIDTH + 0.1), HEIGHT * 0.5, middle), Vector3(0.2, HEIGHT, length), wall, true)
	_box(root, Vector3(0.0, HEIGHT * 0.5, FAR_Z - 0.1), Vector3(HALF_WIDTH * 2.0, HEIGHT, 0.2), wall, true)
	# Skirting strips mark the distance walked.
	for i: int in 7:
		for side: float in [-1.0, 1.0]:
			_box(root, Vector3(side * 1.46, HEIGHT * 0.5, -1.0 - 1.6 * float(i)), Vector3(0.08, HEIGHT, 0.12), Color(0.1, 0.07, 0.07), false)

	# The portrait: a frame, a canvas and a pale face.
	_box(root, PORTRAIT_AT + Vector3(-0.03, 0.0, 0.0), Vector3(0.05, 0.95, 0.72), Color(0.45, 0.3, 0.12), false)
	_box(root, PORTRAIT_AT, Vector3(0.05, 0.82, 0.6), Color(0.07, 0.06, 0.09), false)
	_box(root, PORTRAIT_AT + Vector3(0.03, 0.08, 0.0), Vector3(0.03, 0.36, 0.24), Color(0.8, 0.75, 0.68), false)
	for eye: float in [-0.055, 0.055]:
		_box(root, PORTRAIT_AT + Vector3(0.05, 0.13, eye), Vector3(0.01, 0.035, 0.035), Color(0.02, 0.02, 0.02), false)

	# A chair against the right wall, and the doll behind it.
	_box(root, Vector3(1.15, 0.45, -5.55), Vector3(0.5, 0.08, 0.5), Color(0.24, 0.15, 0.09), false)
	_box(root, Vector3(1.38, 0.8, -5.55), Vector3(0.06, 0.65, 0.5), Color(0.24, 0.15, 0.09), false)
	for leg_x: float in [0.93, 1.36]:
		for leg_z: float in [-5.34, -5.76]:
			_box(root, Vector3(leg_x, 0.22, leg_z), Vector3(0.05, 0.44, 0.05), Color(0.2, 0.12, 0.07), false)
	_box(root, DOLL_AT + Vector3(0.0, -0.06, 0.0), Vector3(0.16, 0.24, 0.14), Color(0.55, 0.12, 0.12), false)
	_box(root, DOLL_AT + Vector3(0.0, 0.14, 0.0), Vector3(0.16, 0.16, 0.16), Color(0.88, 0.82, 0.74), false)

	# The two doors, with their frames and handles.
	for at: Vector3 in [LEFT_DOOR_AT, RIGHT_DOOR_AT]:
		_box(root, Vector3(at.x, 1.15, FAR_Z + 0.02), Vector3(1.08, 2.36, 0.06), Color(0.08, 0.05, 0.04), false)
		_box(root, Vector3(at.x, 1.11, FAR_Z + 0.06), Vector3(0.92, 2.22, 0.04), Color(0.42, 0.25, 0.12), false)
		_box(root, Vector3(at.x - signf(at.x) * 0.3, 1.05, FAR_Z + 0.11), Vector3(0.08, 0.08, 0.05), Color(0.8, 0.7, 0.35), false)

	_light(root, Vector3(0.0, 2.6, -0.5), Color(1.0, 0.85, 0.66), 1.4, 6.0)
	_light(root, Vector3(-0.6, 2.3, -3.4), Color(1.0, 0.8, 0.55), 1.2, 4.5)
	_light(root, Vector3(0.3, 2.4, -7.0), Color(0.7, 0.75, 1.0), 0.9, 5.0)
	_light(root, Vector3(0.0, 2.6, -10.6), Color(1.0, 0.6, 0.45), 1.5, 5.0)
	return root


static func _box(parent: Node3D, at: Vector3, size: Vector3, color: Color, solid: bool) -> void:
	var mesh: MeshInstance3D = MeshInstance3D.new()
	var box: BoxMesh = BoxMesh.new()
	box.size = size
	mesh.mesh = box
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material_override = material
	mesh.position = at
	parent.add_child(mesh)
	if not solid:
		return
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = RailView.WORLD_MASK
	body.collision_mask = 0
	var shape: CollisionShape3D = CollisionShape3D.new()
	var volume: BoxShape3D = BoxShape3D.new()
	volume.size = size
	shape.shape = volume
	body.add_child(shape)
	mesh.add_child(body)


static func _light(parent: Node3D, at: Vector3, color: Color, energy: float, reach: float) -> void:
	var light: OmniLight3D = OmniLight3D.new()
	light.position = at
	light.light_color = color
	light.light_energy = energy
	light.omni_range = reach
	parent.add_child(light)
