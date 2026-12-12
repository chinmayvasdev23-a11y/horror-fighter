extends Node3D
# The 3D scene inside the placeholder comic's live panel (S5.6): a mannequin
# under a hard side light, seen by its own camera, slowly turning its body. It
# moves in _process(), so it opts out of physics interpolation.

const TURN_SPEED: float = 0.5
const TURN_SWING: float = 0.6

var _figure: Node3D = null
var _time: float = 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var environment: Environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.07, 0.02, 0.03)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.35, 0.3, 0.4)
	var world: WorldEnvironment = WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	var light: DirectionalLight3D = DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-30.0, 65.0, 0.0)
	light.light_energy = 1.6
	light.light_color = Color(1.0, 0.82, 0.62)
	add_child(light)
	_figure = MannequinFactory.humanoid()
	add_child(_figure)
	var camera: Camera3D = Camera3D.new()
	camera.fov = 40.0
	add_child(camera)
	# Aimed to one side of the figure, which leaves room for its balloon.
	camera.look_at_from_position(Vector3(0.8, 1.35, -3.4), Vector3(0.38, 1.05, 0.0), Vector3.UP)
	camera.make_current()


func _process(delta: float) -> void:
	_time += delta
	_figure.rotation.y = sin(_time * TURN_SPEED) * TURN_SWING
