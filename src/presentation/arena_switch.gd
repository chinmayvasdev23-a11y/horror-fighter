class_name ArenaSwitch
extends RefCounted
# Turns parts of an arena scene on and off for an in-place swap (S3.9, D-18):
# architecture, floors, lights, sky and boundary colliders, with no loading.
# A swap group is a Godot node group on nodes of the arena scene. Off means:
#   hidden (Node3D, CanvasItem);
#   not processed (PROCESS_MODE_DISABLED), which also takes collision objects
#   under it out of the physics world: hiding alone leaves a wall solid;
#   a CollisionShape3D in the group is disabled;
#   a WorldEnvironment under it gives up its environment, because it has no
#   `visible` and would keep applying.
# GridMap and CSG collision are not switched: build swappable boundaries from
# StaticBody3D. restore() puts every switched node back as authored.

# Node metadata: what the node was like before the first switch.
const META_AUTHORED: StringName = &"arena_authored"
# Node metadata: set while the node is switched off.
const META_OFF: StringName = &"arena_off"
# WorldEnvironment metadata: its environment while it is off.
const META_HELD_ENVIRONMENT: StringName = &"arena_held_environment"


# Applies group name -> on to `root` and everything under it. A node in
# several groups is off when any of them is off.
static func apply(root: Node, group_states: Dictionary) -> void:
	if root == null:
		return
	_apply_groups(root, group_states)
	sync_environments(root)


# Switches a whole arena (the one a streamed swap leaves behind).
static func set_active(root: Node, on: bool) -> void:
	if root == null:
		return
	_switch(root, on)
	sync_environments(root)


# A device effect's toggle (S3.15b): every node of `group` under `root` is as
# authored, or the opposite when `flipped`. A group authored off (hidden,
# disabled) is switched properly off, so a bridge that is not there yet is not
# solid either. Keep these groups apart from the phase swaps' groups.
static func apply_flip(root: Node, group: StringName, flipped: bool) -> void:
	if root == null or group == &"":
		return
	_flip_group(root, group, flipped)
	sync_environments(root)


# Whether the node was on before anything switched it.
static func authored_on(node: Node) -> bool:
	var before: Dictionary = node.get_meta(META_AUTHORED) if node.has_meta(META_AUTHORED) else _snapshot_of(node)
	var mode: int = before["process_mode"]
	var shown: bool = before.get("visible", true)
	var disabled: bool = before.get("disabled", false)
	return mode != Node.PROCESS_MODE_DISABLED and shown and not disabled


static func is_off(node: Node) -> bool:
	return node.has_meta(META_OFF)


static func restore(root: Node) -> void:
	if root == null:
		return
	_restore_node(root)
	sync_environments(root)


static func environment_of(node: WorldEnvironment) -> Environment:
	if node.has_meta(META_HELD_ENVIRONMENT):
		var held: Environment = node.get_meta(META_HELD_ENVIRONMENT)
		return held
	return node.environment


# Sets a WorldEnvironment's environment whether or not it is switched off.
static func set_environment(node: WorldEnvironment, environment: Environment) -> void:
	if node.has_meta(META_HELD_ENVIRONMENT):
		node.set_meta(META_HELD_ENVIRONMENT, environment)
	else:
		node.environment = environment


# Every WorldEnvironment under `root` holds its environment exactly while it,
# or something above it (up to `root`), is off. Those going off go first, so
# two never apply at once.
static func sync_environments(root: Node) -> void:
	var going_off: Array[WorldEnvironment] = []
	var coming_on: Array[WorldEnvironment] = []
	_collect_environments(root, false, going_off, coming_on)
	for node: WorldEnvironment in going_off:
		if not node.has_meta(META_HELD_ENVIRONMENT) and node.environment != null:
			node.set_meta(META_HELD_ENVIRONMENT, node.environment)
			node.environment = null
	for node: WorldEnvironment in coming_on:
		if node.has_meta(META_HELD_ENVIRONMENT):
			var held: Environment = node.get_meta(META_HELD_ENVIRONMENT)
			node.remove_meta(META_HELD_ENVIRONMENT)
			node.environment = held


static func _collect_environments(node: Node, above_off: bool, going_off: Array[WorldEnvironment], coming_on: Array[WorldEnvironment]) -> void:
	var off: bool = above_off or is_off(node)
	if node is WorldEnvironment:
		if off:
			going_off.append(node as WorldEnvironment)
		else:
			coming_on.append(node as WorldEnvironment)
	for child: Node in node.get_children():
		_collect_environments(child, off, going_off, coming_on)


static func _apply_groups(node: Node, group_states: Dictionary) -> void:
	var listed: bool = false
	var on: bool = true
	for group: Variant in group_states.keys():
		if node.is_in_group(StringName(str(group))):
			listed = true
			var group_on: bool = group_states[group]
			on = on and group_on
	if listed:
		_switch(node, on)
	for child: Node in node.get_children():
		_apply_groups(child, group_states)


static func _flip_group(node: Node, group: StringName, flipped: bool) -> void:
	if node.is_in_group(group):
		_switch(node, authored_on(node) != flipped)
	for child: Node in node.get_children():
		_flip_group(child, group, flipped)


static func _snapshot_of(node: Node) -> Dictionary:
	var out: Dictionary = {"process_mode": node.process_mode}
	if node is Node3D or node is CanvasItem:
		out["visible"] = node.get("visible")
	if node is CollisionShape3D:
		out["disabled"] = (node as CollisionShape3D).disabled
	return out


static func _switch(node: Node, on: bool) -> void:
	if not node.has_meta(META_AUTHORED):
		node.set_meta(META_AUTHORED, _snapshot_of(node))
	var before: Dictionary = node.get_meta(META_AUTHORED)
	if on:
		node.remove_meta(META_OFF)
		var mode: int = before["process_mode"]
		# An arena may be authored with a later phase's parts already off.
		node.process_mode = (Node.PROCESS_MODE_INHERIT if mode == Node.PROCESS_MODE_DISABLED else mode) as Node.ProcessMode
	else:
		node.set_meta(META_OFF, true)
		node.process_mode = Node.PROCESS_MODE_DISABLED
	if before.has("visible"):
		node.set("visible", on)
	if node is CollisionShape3D:
		(node as CollisionShape3D).disabled = not on


static func _restore_node(node: Node) -> void:
	if node.has_meta(META_AUTHORED):
		var before: Dictionary = node.get_meta(META_AUTHORED)
		var mode: int = before["process_mode"]
		node.process_mode = mode as Node.ProcessMode
		if before.has("visible"):
			node.set("visible", before["visible"])
		if before.has("disabled"):
			var disabled: bool = before["disabled"]
			(node as CollisionShape3D).disabled = disabled
		node.remove_meta(META_AUTHORED)
		node.remove_meta(META_OFF)
	for child: Node in node.get_children():
		_restore_node(child)
