class_name ArenaStage
extends Node3D
# The arena scenes of one fight (S3.9, D-18). `home` is the fight's own arena
# (the caller's node, or one instanced from ArenaDefinition.scene). A streamed
# swap adds its scene as a child of the stage and switches the one before off;
# a traversal does the same for the walk between them. show_plan() brings the
# stage to an ArenaPlan: scene, swap groups and render distances.
#
# Leaving the tree puts `home` back as it was authored and takes the other
# scenes with it, so a retry starts from a clean arena.
#
# Arena scenes mark places with Marker3D (or any Node3D) children by name:
# PlayerSpawn and BossAnchor in an arena entered by a streamed swap, and
# PlayerSpawn and Exit in a traversal.

const PLAYER_SPAWN: String = "PlayerSpawn"
const BOSS_ANCHOR: String = "BossAnchor"
const EXIT: String = "Exit"

var home: Node = null
var streamer: ArenaStreamer = ArenaStreamer.new()
# ArenaRenderSettings.resolve(); empty = leave the arena's own values.
var render_values: Dictionary = {}

# The streamed arena in force and its path, or null and empty.
var streamed: Node = null
var streamed_path: String = ""
var traversal: Node = null

var _camera: Camera3D = null
var _camera_far: float = 0.0


func setup(home_arena: Node, values: Dictionary) -> void:
	home = home_arena
	render_values = values
	if home != null:
		ArenaRenderSettings.apply(home, render_values)


# The scene the fight is on now; null when there is none.
func current() -> Node:
	if traversal != null:
		return traversal
	return streamed if streamed != null else home


# False when the plan's scene is not loaded: request it from `streamer`.
func show_plan(plan: ArenaPlan) -> bool:
	if plan.scene_path != streamed_path:
		if not plan.scene_path.is_empty() and not streamer.is_ready(plan.scene_path):
			return false
		var next: Node = null
		if not plan.scene_path.is_empty():
			next = streamer.packed(plan.scene_path).instantiate()
		_leave_current()
		_drop(streamed)
		streamed = next
		streamed_path = plan.scene_path
		if streamed != null:
			_add_scene(streamed)
		else:
			ArenaSwitch.set_active(home, true)
	else:
		leave_traversal()
	ArenaSwitch.apply(current(), plan.group_states)
	return true


# Switches the arena off and the walk on. False when it is not loaded.
func enter_traversal(path: String) -> bool:
	if not streamer.is_ready(path):
		return false
	_leave_current()
	traversal = streamer.packed(path).instantiate()
	_add_scene(traversal)
	return true


# Back from the walk without having arrived anywhere.
func leave_traversal() -> void:
	if traversal == null:
		return
	_leave_current()
	ArenaSwitch.set_active(streamed if streamed != null else home, true)


# The world transform of a named marker of the current scene, or null.
func marker(marker_name: String) -> Variant:
	var scene_root: Node = current()
	if scene_root == null:
		return null
	var found: Node3D = scene_root.find_child(marker_name, true, false) as Node3D
	if found == null:
		return null
	return found.global_transform


# Sets the far plane of the camera the fight is seen through.
func apply_camera(camera: Camera3D) -> void:
	_restore_camera()
	if camera == null or not render_values.has(ArenaRenderSettings.FAR_PLANE):
		return
	_camera = camera
	_camera_far = camera.far
	var far: float = render_values[ArenaRenderSettings.FAR_PLANE]
	camera.far = far


func _process(_delta: float) -> void:
	streamer.poll()


func _exit_tree() -> void:
	streamer.drain()
	_restore_camera()
	if home != null and is_instance_valid(home):
		ArenaSwitch.restore(home)
		ArenaRenderSettings.restore(home)


# Switches off the scene in force; a traversal is dropped altogether.
func _leave_current() -> void:
	if traversal != null:
		_drop(traversal)
		traversal = null
		return
	ArenaSwitch.set_active(current(), false)


func _drop(scene_root: Node) -> void:
	if scene_root == null:
		return
	remove_child(scene_root)
	scene_root.queue_free()


func _add_scene(scene_root: Node) -> void:
	add_child(scene_root)
	var spatial: Node3D = scene_root as Node3D
	if spatial != null:
		var at: Node3D = home as Node3D
		spatial.global_transform = at.global_transform if at != null else Transform3D.IDENTITY
		spatial.reset_physics_interpolation()
	ArenaRenderSettings.apply(scene_root, render_values)
	ArenaSwitch.sync_environments(scene_root)


func _restore_camera() -> void:
	if _camera != null and is_instance_valid(_camera):
		_camera.far = _camera_far
	_camera = null
