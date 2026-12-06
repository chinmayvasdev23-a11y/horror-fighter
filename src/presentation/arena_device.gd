class_name ArenaDevice
extends Node3D
# Where one ArenaDeviceDef stands in an arena scene (S3.15b, D-31). Put it in
# the arena with its origin on the floor and set device_id to a device of the
# encounter's ArenaDefinition; the DeviceStage places it in the fight. It only
# shows: the rules are ArenaDevices'.
#
# With build_placeholder it builds a code-made mesh for the device's kind under
# a "Look" child: a lever, a sword in a stone, chains, a slot, a block of cover
# or a ballista frame, and moves it with the state and the hold progress. Real
# art turns the placeholder off, adds its meshes as children and listens to
# state_shown. All Node3D children are hidden while the device is unrevealed.
#
# A mounted weapon (S3.15d) stands facing its rest direction along -Z. Shots
# leave from muzzle_offset, where the weapon turns; the mounted camera sits at
# eye_offset from there, turning with the aim. The placeholder's bow follows the
# aim (show_aim); real art listens to aim_shown.
#
# A COVER device (S3.15c) is a block of cover_size standing on the origin. The
# node builds a StaticBody3D for it, with or without the placeholder, on the
# world, camera-block and sight-block layers: solid, and in the way of the
# line-of-sight ray, while set_blocking(true). Attacks are stopped in the
# simulation by the capsules of cover_capsules(). Do not scale the node.

# The state shown changed (and once when first shown).
signal state_shown(device_state: StringName)
# A mounted weapon's aim: yaw right and pitch up from rest, in degrees.
signal aim_shown(degrees: Vector2)

const LOOK: String = "Look"
const COVER_BODY: String = "CoverBody"
const LAYER_CAMERA_BLOCK: int = 5
const COVER_LAYERS: int = (1 << (CombatWorld.LAYER_WORLD - 1)) | (1 << (LAYER_CAMERA_BLOCK - 1)) | (1 << (CombatWorld.LAYER_SIGHT_BLOCK - 1))
const SWORD_LIFT: float = 0.5
const LEVER_TILT: float = deg_to_rad(40.0)
const CHAIN_LINKS: int = 8

const COLOR_STONE: Color = Color(0.42, 0.4, 0.38)
const COLOR_IRON: Color = Color(0.55, 0.56, 0.62)
const COLOR_STEEL: Color = Color(0.82, 0.86, 0.95)
const COLOR_WOOD: Color = Color(0.42, 0.26, 0.12)
const COLOR_GRIP: Color = Color(0.85, 0.62, 0.15)
const COLOR_KNOB: Color = Color(0.8, 0.15, 0.1)
const COLOR_PART: Color = Color(0.2, 0.85, 0.75)

@export var device_id: StringName = &""
# How near the player must be to use it, in metres.
@export var reach: float = ArenaDevices.DEFAULT_REACH
# Optional: a Node3D the prompt floats over. Without one the prompt sits in the
# middle of the screen.
@export var prompt_anchor: NodePath = NodePath()
# The capsule an attack can hit, local to this node. Only used while the device
# takes hits (an unbroken breakable, a device hidden until hit).
@export var hit_point_a: Vector3 = Vector3(0.0, 0.3, 0.0)
@export var hit_point_b: Vector3 = Vector3(0.0, 1.4, 0.0)
@export var hit_radius: float = 0.4
# A COVER device's block, standing on the origin: width, height and depth in
# metres. The hit_ values above are not used for cover.
@export var cover_size: Vector3 = Vector3(1.6, 1.2, 0.35)
@export var build_placeholder: bool = true
# Mounted weapons only, local to this node: where shots leave (and the weapon
# pivots), and the camera from there in the aimed frame (+Z is behind).
@export var muzzle_offset: Vector3 = Vector3(0.0, 1.0, 0.0)
@export var eye_offset: Vector3 = Vector3(0.0, 0.45, 1.15)

var def: ArenaDeviceDef = null

# The moving part of the placeholder (lever, sword, chain links, slot part,
# cover block); null when the kind has none or there is no placeholder.
var _moving: Node3D = null
var _shown_state: StringName = &""
var _shown_revealed: bool = true
# Node3D child -> visible as authored.
var _authored: Dictionary = {}
# COVER only. On no layer until set_blocking(true).
var _cover_body: StaticBody3D = null


# Called by the DeviceStage. Safe to call again (a retry on the same arena).
func setup(device: ArenaDeviceDef) -> void:
	if device == null:
		return
	var rebuild: bool = def == null or def.kind != device.kind
	def = device
	if rebuild:
		_shown_state = &""
		if build_placeholder:
			_build_look()
		_build_cover_body()
	for child: Node in get_children():
		var spatial: Node3D = child as Node3D
		if spatial != null and not _authored.has(spatial):
			_authored[spatial] = spatial.visible


# Shows the device's state, reveal and hold progress (0..1).
func show_device(device_state: StringName, revealed: bool, progress: float) -> void:
	if def == null:
		return
	if revealed != _shown_revealed:
		_shown_revealed = revealed
		for key: Variant in _authored.keys():
			if not is_instance_valid(key):
				continue
			var child: Node3D = key
			var authored: bool = _authored[key]
			child.visible = authored and revealed
	_pose(device_state, progress)
	if device_state != _shown_state:
		_shown_state = device_state
		state_shown.emit(device_state)


func is_shown() -> bool:
	return _shown_revealed


# A mounted weapon's muzzle at rest, in world space.
func muzzle_transform() -> Transform3D:
	var at: Transform3D = global_transform.orthonormalized()
	return Transform3D(at.basis, global_transform * muzzle_offset)


func show_aim(degrees: Vector2) -> void:
	if def == null or def.kind != ArenaDeviceDef.Kind.MOUNTED_WEAPON:
		return
	if _moving != null:
		_moving.basis = MountedWeapons.aim_basis(Basis.IDENTITY, degrees)
	aim_shown.emit(degrees)


# Whether a COVER's body is solid and stops rays. Nothing for other kinds.
func set_blocking(on: bool) -> void:
	if _cover_body != null:
		_cover_body.collision_layer = COVER_LAYERS if on else 0


# A COVER's body, or null.
func cover_body() -> StaticBody3D:
	return _cover_body


# The upright capsules that fill a block of `size` standing on the origin, as
# [bottom, top, radius] in local space: as thick as the block's thinner side, in
# a row along the wider one, close enough to leave no gap.
static func cover_segments(size: Vector3) -> Array[Array]:
	var out: Array[Array] = []
	var thickness: float = minf(size.x, size.z)
	var width: float = maxf(size.x, size.z)
	if thickness <= 0.0 or size.y <= 0.0:
		return out
	var radius: float = thickness * 0.5
	var span: float = width - thickness
	var count: int = 1 if span <= 0.001 else int(ceil(span / radius - 0.001)) + 1
	var along: Vector3 = Vector3.RIGHT if size.x >= size.z else Vector3.BACK
	var top: float = maxf(size.y - radius, 0.0)
	for i: int in count:
		var offset: float = 0.0 if count == 1 else lerpf(-span * 0.5, span * 0.5, float(i) / float(count - 1))
		var foot: Vector3 = along * offset
		out.append([foot, foot + Vector3.UP * top, radius])
	return out


# The COVER's capsules in world space, where the node stands now.
func cover_capsules() -> Array[WorldCapsule]:
	var out: Array[WorldCapsule] = []
	var at: Transform3D = global_transform
	for segment: Array in cover_segments(cover_size):
		var bottom: Vector3 = segment[0]
		var top: Vector3 = segment[1]
		var radius: float = segment[2]
		out.append(WorldCapsule.new(null, at * bottom, at * top, radius))
	return out


# The placeholder's moving part, for tests and captures.
func moving_part() -> Node3D:
	return _moving


# How far along its states the device looks: 0 at the first, 1 at the last,
# with a running hold part of the way to the next one.
static func travel(device: ArenaDeviceDef, device_state: StringName, progress: float) -> float:
	var count: int = device.states.size()
	if count < 2:
		return 0.0
	var index: int = maxi(device.states.find(String(device_state)), 0)
	var at: float = float(index) / float(count - 1)
	if device.hold_time <= 0.0 or progress <= 0.0:
		return at
	if index + 1 < count:
		return lerpf(at, float(index + 1) / float(count - 1), clampf(progress, 0.0, 1.0))
	if device.kind == ArenaDeviceDef.Kind.SWITCH:
		return lerpf(at, 0.0, clampf(progress, 0.0, 1.0))
	return at


func _pose(device_state: StringName, progress: float) -> void:
	if _moving == null:
		return
	var count: int = def.states.size()
	var last: bool = count >= 2 and String(device_state) == def.states[count - 1]
	match def.kind:
		ArenaDeviceDef.Kind.SWITCH:
			_moving.rotation.z = lerpf(LEVER_TILT, -LEVER_TILT, travel(def, device_state, progress))
		ArenaDeviceDef.Kind.PULL_HOLD:
			_moving.position.y = 0.5 + SWORD_LIFT * travel(def, device_state, progress)
		ArenaDeviceDef.Kind.BREAKABLE, ArenaDeviceDef.Kind.COVER:
			_moving.visible = not last
		ArenaDeviceDef.Kind.COMBINE_SLOT:
			_moving.visible = def.states.find(String(device_state)) > 0
		_:
			pass


func _build_look() -> void:
	var old: Node = get_node_or_null(LOOK)
	if old != null:
		_authored.erase(old)
		remove_child(old)
		old.queue_free()
	_moving = null
	var look: Node3D = Node3D.new()
	look.name = LOOK
	add_child(look)
	match def.kind:
		ArenaDeviceDef.Kind.SWITCH:
			_box(look, Vector3(0.0, 0.15, 0.0), Vector3(0.6, 0.3, 0.5), COLOR_STONE)
			_moving = _pivot(look, Vector3(0.0, 0.3, 0.0))
			_box(_moving, Vector3(0.0, 0.4, 0.0), Vector3(0.09, 0.8, 0.09), COLOR_IRON)
			_box(_moving, Vector3(0.0, 0.85, 0.0), Vector3(0.18, 0.18, 0.18), COLOR_KNOB)
		ArenaDeviceDef.Kind.PULL_HOLD:
			_box(look, Vector3(0.0, 0.25, 0.0), Vector3(0.9, 0.5, 0.7), COLOR_STONE)
			_moving = _pivot(look, Vector3(0.0, 0.5, 0.0))
			_box(_moving, Vector3(0.0, 0.15, 0.0), Vector3(0.12, 0.9, 0.04), COLOR_STEEL)
			_box(_moving, Vector3(0.0, 0.63, 0.0), Vector3(0.46, 0.08, 0.1), COLOR_GRIP)
			_box(_moving, Vector3(0.0, 0.81, 0.0), Vector3(0.08, 0.3, 0.08), COLOR_WOOD)
			_box(_moving, Vector3(0.0, 1.0, 0.0), Vector3(0.14, 0.09, 0.14), COLOR_GRIP)
		ArenaDeviceDef.Kind.BREAKABLE:
			_box(look, Vector3(0.0, 0.08, 0.0), Vector3(0.45, 0.16, 0.45), COLOR_STONE)
			_box(look, Vector3(0.0, 1.9, 0.0), Vector3(0.7, 0.16, 0.3), COLOR_STONE)
			_moving = _pivot(look, Vector3.ZERO)
			for i: int in CHAIN_LINKS:
				_link(_moving, Vector3(0.0, 0.28 + 0.21 * i, 0.0), i % 2 == 1)
		ArenaDeviceDef.Kind.COVER:
			_moving = _pivot(look, Vector3.ZERO)
			_box(_moving, Vector3(0.0, cover_size.y * 0.5, 0.0), cover_size, COLOR_STONE)
		ArenaDeviceDef.Kind.COMBINE_SLOT:
			_box(look, Vector3(0.0, 0.4, 0.0), Vector3(0.45, 0.8, 0.45), COLOR_STONE)
			_box(look, Vector3(0.0, 0.84, 0.0), Vector3(0.6, 0.08, 0.6), COLOR_IRON)
			_moving = _pivot(look, Vector3(0.0, 0.88, 0.0))
			_box(_moving, Vector3(0.0, 0.14, 0.0), Vector3(0.24, 0.28, 0.24), COLOR_PART)
		ArenaDeviceDef.Kind.MOUNTED_WEAPON:
			_box(look, Vector3(0.0, 0.35, 0.0), Vector3(0.5, 0.7, 0.5), COLOR_WOOD)
			# The bow turns about the muzzle point, the bolt lying along it.
			_moving = _pivot(look, muzzle_offset)
			_box(_moving, Vector3(0.0, -0.14, -0.2), Vector3(0.22, 0.2, 1.5), COLOR_WOOD)
			_box(_moving, Vector3(0.0, -0.07, -0.75), Vector3(1.5, 0.08, 0.1), COLOR_IRON)
			_box(_moving, Vector3(0.0, 0.0, -0.3), Vector3(0.05, 0.05, 1.4), COLOR_STEEL)
	_authored[look] = true
	look.visible = _shown_revealed


func _build_cover_body() -> void:
	if _cover_body != null:
		_authored.erase(_cover_body)
		remove_child(_cover_body)
		_cover_body.queue_free()
		_cover_body = null
	if def.kind != ArenaDeviceDef.Kind.COVER:
		return
	_cover_body = StaticBody3D.new()
	_cover_body.name = COVER_BODY
	_cover_body.collision_layer = 0
	_cover_body.collision_mask = 0
	var box: BoxShape3D = BoxShape3D.new()
	box.size = cover_size
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.shape = box
	shape.position = Vector3(0.0, cover_size.y * 0.5, 0.0)
	_cover_body.add_child(shape)
	add_child(_cover_body)


func _pivot(parent: Node3D, at: Vector3) -> Node3D:
	var node: Node3D = Node3D.new()
	node.position = at
	parent.add_child(node)
	return node


func _box(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> void:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	_mesh(parent, at, mesh, color)


func _link(parent: Node3D, at: Vector3, turned: bool) -> void:
	var mesh: TorusMesh = TorusMesh.new()
	mesh.inner_radius = 0.08
	mesh.outer_radius = 0.14
	var link: MeshInstance3D = _mesh(parent, at, mesh, COLOR_IRON)
	# A torus lies flat: stand it up, every other one turned a quarter.
	link.rotation = Vector3(PI * 0.5, PI * 0.5 if turned else 0.0, 0.0)


func _mesh(parent: Node3D, at: Vector3, mesh: PrimitiveMesh, color: Color) -> MeshInstance3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material = material
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = at
	parent.add_child(instance)
	return instance
