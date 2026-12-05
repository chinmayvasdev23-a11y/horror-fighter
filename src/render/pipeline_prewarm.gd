class_name PipelinePrewarm
extends Node3D
# Draws meshes once, from a camera of its own that frames all of them, so the
# graphics driver builds their pipelines while a loading screen covers the
# view instead of hitching when a body first appears (S3.8). Godot 4.4+
# precompiles most pipelines when a mesh enters the tree; drawing it once also
# covers the ones only known at draw time. An opaque 2D cover on top is fine:
# the 3D view is still rendered under it.
# https://docs.godotengine.org/en/4.7/tutorials/performance/pipeline_compilations.html

const FRAMES: int = 4
const MARGIN: float = 1.2

# How many meshes the last draw_once() drew.
var drawn: int = 0


func _init() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


# Draws every GeometryInstance3D under `roots` (nodes already in the tree) and
# under `extras` (nodes not in the tree yet: warm copies, freed afterwards).
# Hidden nodes are shown for these frames, then hidden again. The camera that
# was current is current again afterwards. Call while this node is in the tree.
func draw_once(roots: Array[Node], extras: Array[Node3D], frames: int = FRAMES) -> void:
	var meshes: Array[GeometryInstance3D] = []
	for root: Node in roots:
		_collect(root, meshes)
	for extra: Node3D in extras:
		add_child(extra)
		_collect(extra, meshes)
	drawn = meshes.size()
	var hidden: Array[Node3D] = []
	for mesh: GeometryInstance3D in meshes:
		var node: Node = mesh
		while node is Node3D:
			var spatial: Node3D = node
			if not spatial.visible:
				spatial.visible = true
				hidden.append(spatial)
			node = node.get_parent()
	var previous: Camera3D = get_viewport().get_camera_3d()
	var camera: Camera3D = null
	if not meshes.is_empty():
		camera = _framing_camera(bounds_of(meshes))
	for i: int in frames:
		await get_tree().process_frame
	for node: Node3D in hidden:
		if is_instance_valid(node):
			node.visible = false
	if camera != null:
		camera.clear_current(false)
		remove_child(camera)
		camera.queue_free()
		if previous != null and is_instance_valid(previous):
			previous.make_current()
	for extra: Node3D in extras:
		remove_child(extra)
		extra.queue_free()


# The box around every mesh, in world space.
static func bounds_of(meshes: Array[GeometryInstance3D]) -> AABB:
	var out: AABB = AABB()
	var first: bool = true
	for mesh: GeometryInstance3D in meshes:
		var box: AABB = mesh.global_transform * mesh.get_aabb()
		out = box if first else out.merge(box)
		first = false
	return out


func _framing_camera(bounds: AABB) -> Camera3D:
	var camera: Camera3D = Camera3D.new()
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(camera)
	var radius: float = maxf(bounds.size.length() * 0.5, 1.0)
	var distance: float = radius / sin(deg_to_rad(camera.fov) * 0.5) * MARGIN
	var center: Vector3 = bounds.get_center()
	camera.far = maxf((distance + radius) * 2.0, camera.far)
	camera.look_at_from_position(center + Vector3(0.0, 0.35, 1.0).normalized() * distance, center, Vector3.UP)
	camera.make_current()
	return camera


func _collect(node: Node, out: Array[GeometryInstance3D]) -> void:
	if node is GeometryInstance3D:
		out.append(node as GeometryInstance3D)
	for child: Node in node.get_children():
		_collect(child, out)
