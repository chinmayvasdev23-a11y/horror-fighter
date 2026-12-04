class_name DebugDraw
extends MeshInstance3D
# Wireframes for every fighter in the combat world, toggled with F3
# (debug_hit_volumes): hurt capsules green, live attack volumes red, and a
# yellow ring at the feet of a fighter whose telegraph is open.

const SEGMENTS: int = 12
const HURT_COLOR: Color = Color(0.3, 1.0, 0.4)
const HIT_COLOR: Color = Color(1.0, 0.25, 0.2)
const TELEGRAPH_COLOR: Color = Color(1.0, 0.9, 0.2)

var enabled: bool = false

var _lines: ImmediateMesh = ImmediateMesh.new()
var _count: int = 0


func _ready() -> void:
	mesh = _lines
	top_level = true
	global_transform = Transform3D.IDENTITY
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.no_depth_test = true
	material_override = mat


func _process(_delta: float) -> void:
	if Input.is_action_just_pressed(InputActions.DEBUG_HIT_VOLUMES):
		enabled = not enabled
	_lines.clear_surfaces()
	if not enabled:
		return
	var world: CombatWorld = CombatWorld.find(self)
	if world == null:
		return
	_count = 0
	_lines.surface_begin(Mesh.PRIMITIVE_LINES)
	for actor: CombatActor in world.actors:
		_draw_fighter(actor.fighter)
	if _count == 0:
		_line(Vector3.ZERO, Vector3.ZERO, HURT_COLOR)
	_lines.surface_end()


func _draw_fighter(f: SimFighter) -> void:
	for c: WorldCapsule in f.hurt_target().capsules:
		_capsule(c.a, c.b, c.radius, HURT_COLOR)
	var ex: ActionExecutor = f.combatant.executor
	if not ex.is_running():
		return
	var action: ActionDefinition = ex.action
	if action.telegraph != null and ex.time < action.first_active_time() and ex.time >= action.first_active_time() - action.telegraph.lead_time:
		_ring(f.position() + Vector3(0.0, 0.05, 0.0), Vector3.UP, 0.9, TELEGRAPH_COLOR)
	for w: ActiveWindow in action.active_windows:
		if w == null or not w.contains(ex.time):
			continue
		var u: float = (ex.time - w.start) / maxf(w.length(), 0.0001)
		for s: SweptVolume in action.sweeps_for_group(w.hit_group):
			if s.mode == SweptVolume.Mode.SHOCKWAVE:
				_ring(f.position() + Vector3(0.0, 0.1, 0.0), Vector3.UP, SweepEvaluator.shockwave_radius(s, u), HIT_COLOR)
			elif s.mode == SweptVolume.Mode.SOCKETS:
				if f.socket_lookup.is_valid():
					var a: Vector3 = f.socket_lookup.call(s.socket_a, 1.0)
					var b: Vector3 = f.socket_lookup.call(s.socket_b, 1.0)
					_capsule(a, b, s.radius, HIT_COLOR)
			else:
				var cap: PackedVector3Array = SweepEvaluator.world_capsule(s, u, f.xform)
				_capsule(cap[0], cap[1], s.radius, HIT_COLOR)


func _line(a: Vector3, b: Vector3, color: Color) -> void:
	_lines.surface_set_color(color)
	_lines.surface_add_vertex(a)
	_lines.surface_set_color(color)
	_lines.surface_add_vertex(b)
	_count += 2


func _ring(center: Vector3, normal: Vector3, radius: float, color: Color) -> void:
	var n: Vector3 = normal.normalized() if normal.length_squared() > 0.000001 else Vector3.UP
	var tangent: Vector3 = n.cross(Vector3.RIGHT)
	if tangent.length_squared() < 0.0001:
		tangent = n.cross(Vector3.FORWARD)
	tangent = tangent.normalized()
	var bitangent: Vector3 = n.cross(tangent).normalized()
	var previous: Vector3 = center + tangent * radius
	for i: int in range(1, SEGMENTS + 1):
		var angle: float = TAU * float(i) / float(SEGMENTS)
		var point: Vector3 = center + (tangent * cos(angle) + bitangent * sin(angle)) * radius
		_line(previous, point, color)
		previous = point


func _capsule(a: Vector3, b: Vector3, radius: float, color: Color) -> void:
	var axis: Vector3 = b - a
	var n: Vector3 = axis.normalized() if axis.length_squared() > 0.000001 else Vector3.UP
	_ring(a, n, radius, color)
	_ring(b, n, radius, color)
	var side: Vector3 = n.cross(Vector3.UP)
	if side.length_squared() < 0.0001:
		side = n.cross(Vector3.RIGHT)
	side = side.normalized() * radius
	var other: Vector3 = n.cross(side).normalized() * radius
	for offset: Vector3 in [side, -side, other, -other]:
		_line(a + offset, b + offset, color)
	_line(a - n * radius, b + n * radius, color)
