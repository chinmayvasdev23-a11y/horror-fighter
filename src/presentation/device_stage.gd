class_name DeviceStage
extends Node
# The scene side of a fight's arena devices (S3.15b), owned by the
# EncounterPresenter. It only places and shows; ArenaDevices has the rules.
#
#   scene     show_scene() finds the ArenaDevice nodes of the arena in force and
#             gives ArenaDevices their positions, reach and hit volumes. Nodes
#             an arena swap or a path has switched off do not count, and devices
#             that left the scene lose their position.
#   user      the player's PlayerBrain.device is registered as the device user.
#   look      each node shows its state, reveal and hold progress.
#   cover     a COVER node's capsules go to ArenaDevices (they stop attacks and
#             take hits), and its body stops the sight ray while it stands.
#   effects   OPEN_PATH and LIGHTING toggle the node group named by the effect's
#             target; SEQUENCE goes on EventBus for the story layer.
#   prompt    the HUD shows the bound button and the device's name while one is
#             in reach, and the hold progress while one is in use.

var encounter: Encounter = null
var player: CombatActor = null
# Set by the owner once the HUD is bound.
var hud: CombatHud = null

var _root: Node = null
# Every ArenaDevice of the scene with a known device id, switched off or not.
var _all: Array[ArenaDevice] = []
# device_id -> the ArenaDevice placed in the fight.
var _placed: Dictionary = {}
var _intent: DeviceIntent = null


func bind(fight: Encounter, player_actor: CombatActor) -> void:
	encounter = fight
	player = player_actor
	encounter.device_state_changed.connect(_on_state_changed)
	encounter.device_revealed.connect(_on_revealed)
	encounter.device_effect.connect(_on_effect)
	encounter.restored.connect(_on_restored)


# The arena (or the arena after a swap) the fight is on now.
func show_scene(arena_root: Node) -> void:
	_root = arena_root
	_all = []
	if _root != null:
		_collect(_root)
	for node: ArenaDevice in _live():
		node.setup(encounter.devices.def_of(node.device_id))
	_apply_scene_effects()
	_place()
	refresh()


# The node placed in the fight for a device, or null.
func node_of(device_id: StringName) -> ArenaDevice:
	var node: Variant = _placed.get(device_id, null)
	if node == null or not is_instance_valid(node):
		return null
	return node


# Registers the player's brain, when it has one, as the device user.
func sync_user() -> void:
	if encounter == null or not _has_player():
		return
	var brain: PlayerBrain = player.fighter.brain as PlayerBrain
	if brain == null or brain.device == _intent:
		return
	_intent = brain.device
	encounter.add_device_user(player.fighter.id, _intent)


func refresh() -> void:
	if encounter == null:
		return
	var devices: ArenaDevices = encounter.devices
	for node: ArenaDevice in _live():
		var id: StringName = node.device_id
		node.show_device(devices.state_of(id), devices.is_revealed(id), devices.progress(id))
		# Only the node placed in the fight stops sight, like its capsules.
		node.set_blocking(node_of(id) == node and devices.is_blocking(id))


func _physics_process(_delta: float) -> void:
	sync_user()


func _process(_delta: float) -> void:
	refresh()
	_update_prompt()


func _exit_tree() -> void:
	if _intent == null or encounter == null or not _has_player():
		return
	# A reused player brain must not stay at a device of a fight that is gone.
	encounter.devices.remove_user(player.fighter.id)
	_intent.in_reach = &""
	_intent = null


func _has_player() -> bool:
	return player != null and is_instance_valid(player) and player.fighter != null


# The scene's device nodes that still exist (a game script may free one).
func _live() -> Array[ArenaDevice]:
	var out: Array[ArenaDevice] = []
	for i: int in _all.size():
		if is_instance_valid(_all[i]):
			out.append(_all[i])
	return out


func _collect(node: Node) -> void:
	var device: ArenaDevice = node as ArenaDevice
	if device != null:
		if encounter.devices.has_device(device.device_id):
			_all.append(device)
		else:
			push_warning("ArenaDevice %s: the arena has no device '%s'" % [device.name, device.device_id])
	for child: Node in node.get_children():
		_collect(child)


func _switched_off(node: Node) -> bool:
	var at: Node = node
	while at != null:
		if ArenaSwitch.is_off(at) or at.process_mode == Node.PROCESS_MODE_DISABLED:
			return true
		if at == _root:
			break
		at = at.get_parent()
	return false


func _place() -> void:
	var present: Dictionary = {}
	for node: ArenaDevice in _live():
		if _switched_off(node):
			continue
		if present.has(node.device_id):
			push_warning("device '%s' has two ArenaDevice nodes; the first counts" % node.device_id)
			continue
		present[node.device_id] = node
	for key: Variant in _placed.keys():
		if not present.has(key):
			encounter.devices.clear_position(StringName(key))
	for key: Variant in present.keys():
		var id: StringName = StringName(key)
		var node: ArenaDevice = present[key]
		var at: Transform3D = node.global_transform
		encounter.devices.set_position(id, at.origin, node.reach)
		if encounter.devices.def_of(id).kind == ArenaDeviceDef.Kind.COVER:
			# Cover is hit on the capsules that fill its block.
			encounter.devices.set_cover_volume(id, node.cover_capsules())
		else:
			encounter.devices.set_hit_volume(id, at * node.hit_point_a, at * node.hit_point_b, node.hit_radius)
	_placed = present


func _apply_scene_effects() -> void:
	if _root == null or not is_instance_valid(_root):
		return
	for id: StringName in encounter.devices.ids():
		for effect: DeviceEffectDef in encounter.devices.def_of(id).effects:
			if effect == null:
				continue
			if effect.kind == DeviceEffectDef.Kind.OPEN_PATH or effect.kind == DeviceEffectDef.Kind.LIGHTING:
				ArenaSwitch.apply_flip(_root, effect.target, encounter.devices.is_flipped(effect.target))


func _on_state_changed(device_id: StringName, device_state: StringName) -> void:
	refresh()
	EventBus.post(&"device_state", {"device": device_id, "state": device_state})


func _on_revealed(device_id: StringName) -> void:
	refresh()
	EventBus.post(&"device_revealed", {"device": device_id})


func _on_effect(device_id: StringName, effect: DeviceEffectDef) -> void:
	match effect.kind:
		DeviceEffectDef.Kind.OPEN_PATH, DeviceEffectDef.Kind.LIGHTING:
			_apply_scene_effects()
			# A path can switch device nodes on or off.
			_place()
		DeviceEffectDef.Kind.SEQUENCE:
			EventBus.device_sequence_requested.emit(device_id, effect.sequence)
		_:
			pass


# A checkpoint set states without firing effects.
func _on_restored(_snapshot: EncounterSnapshot) -> void:
	_apply_scene_effects()
	_place()
	refresh()


func _update_prompt() -> void:
	if hud == null or encounter == null or not _has_player():
		return
	var id: StringName = &""
	if _intent != null and encounter.state == Encounter.State.FIGHT and not encounter.in_transit:
		var c: Combatant = player.fighter.combatant
		if not c.in_cinematic and not c.is_stunned():
			id = _intent.using if _intent.using != &"" else _intent.in_reach
	var def: ArenaDeviceDef = encounter.devices.def_of(id)
	if def == null:
		hud.release_prompt()
		return
	# An instant device has nothing to fill.
	var progress: float = -1.0
	if def.hold_time > 0.0 or def.kind == ArenaDeviceDef.Kind.MOUNTED_WEAPON:
		progress = _intent.progress if _intent.using == id else encounter.devices.progress(id)
	hud.hold_prompt(def.prompt_action, progress, def.display_name_key, _anchor_on_screen(id))


# Where the device's prompt anchor is on screen, or null for the centre.
func _anchor_on_screen(device_id: StringName) -> Variant:
	var node: ArenaDevice = node_of(device_id)
	if node == null or node.prompt_anchor.is_empty():
		return null
	var anchor: Node3D = node.get_node_or_null(node.prompt_anchor) as Node3D
	var camera: Camera3D = get_viewport().get_camera_3d()
	if anchor == null or camera == null or camera.is_position_behind(anchor.global_position):
		return null
	return camera.unproject_position(anchor.global_position)
