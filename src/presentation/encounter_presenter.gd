class_name EncounterPresenter
extends Node3D
# Stages an Encounter in a scene (S3.8): behind a loading screen it draws
# every boss body and arena mesh once (PipelinePrewarm), starts the encounter
# with scene bodies (placeholder mannequins) for its actors, and binds the HUD
# with the encounter's shared-bar groups. It only presents: the rules are
# Encounter's, and EncounterNode steps it.
#
# The scene gives the CombatWorld, the player's CombatActor (a child of its
# body, already in the tree) and, optionally, the arena's root node. One
# presenter stages one fight: free it and make a new one for a retry.
#
# Sequences: the story layer, above this one, plays intros and phase
# transitions. Until it does (auto_finish_sequences), the presenter waits each
# sequence's nominal duration and tells the encounter it has ended.

signal loaded
signal load_failed(errors: PackedStringArray)

const LAYER_WORLD: int = 1
const LAYER_PLAYER: int = 2
const LAYER_BOSS: int = 3
const COVER_LAYER: int = 100
const LOADING_KEY: String = "ENCOUNTER_LOADING"

# Set before load_encounter().
var scaling: ScalingConfig = null
var boss_index: int = 0
var run_seed: int = 0
var attempt: int = 0
var auto_finish_sequences: bool = true

var encounter: Encounter = null
var encounter_node: EncounterNode = null
var hud: CombatHud = null
var world: CombatWorld = null
var player: CombatActor = null
# actor_key -> CombatActor of the spawned bosses.
var actors: Dictionary = {}
# Meshes drawn behind the loading screen.
var prewarmed: int = 0
var is_loading: bool = false

var _cover: CanvasLayer = null
# {"key": StringName, "intro": bool, "left": float}
var _waits: Array[Dictionary] = []


# Loads and starts the fight. `snapshot` resumes or retries from a checkpoint.
# Returns the problems that stopped it, empty when it started. The world is
# paused while loading.
func load_encounter(fight: EncounterDefinition, bosses: Dictionary, combat_world: CombatWorld, player_actor: CombatActor, arena_root: Node = null, snapshot: EncounterSnapshot = null) -> PackedStringArray:
	if encounter != null or is_loading or fight == null or combat_world == null or player_actor == null or player_actor.fighter == null:
		var missing: PackedStringArray = PackedStringArray(["load_encounter needs an unused presenter, an encounter, a CombatWorld and the player's actor"])
		load_failed.emit(missing)
		return missing
	world = combat_world
	player = player_actor
	is_loading = true
	var was_paused: bool = world.paused
	world.paused = true
	_show_cover()
	# Actors register with a deferred call: let the player's happen.
	await get_tree().process_frame
	encounter = Encounter.new(fight, bosses, world.sim, scaling, boss_index, run_seed, attempt)
	encounter.spawner = _spawn_body
	encounter.intro_started.connect(_on_intro_started)
	encounter.phase_transition_started.connect(_on_transition_started)
	encounter.restored.connect(_on_restored)
	encounter_node = EncounterNode.new()
	encounter_node.name = "EncounterNode"
	add_child(encounter_node)
	encounter_node.bind(encounter, world)
	var errors: PackedStringArray = encounter.check(player.fighter)
	if errors.is_empty():
		await _prewarm(fight, bosses, arena_root)
		errors = encounter.start(player.fighter, snapshot)
	if errors.is_empty():
		_bind_hud(fight, bosses)
	else:
		load_failed.emit(errors)
	world.paused = was_paused
	_hide_cover()
	is_loading = false
	if errors.is_empty():
		loaded.emit()
	return errors


# Every action a boss can perform, once each: for its body's clip library.
static func actions_of(boss: BossDefinition) -> Array[ActionDefinition]:
	var out: Array[ActionDefinition] = []
	var seen: Dictionary = {}
	for phase: BossPhaseDefinition in boss.phases:
		if phase == null:
			continue
		for entry: BossMoveEntry in phase.move_pool:
			if entry == null:
				continue
			_add_action(out, seen, entry.action)
			for rule: BranchRule in entry.branches:
				if rule != null:
					_add_action(out, seen, rule.next_action)
	for group: ArmGroupDef in boss.arm_groups:
		if group != null:
			for move: ActionDefinition in group.moves:
				_add_action(out, seen, move)
	for track: MotionTrackDef in boss.motion_tracks:
		if track != null:
			for window: MotionWindowDef in track.windows:
				if window != null:
					_add_action(out, seen, window.action)
	for special: SpecialDefinition in boss.specials:
		if special != null:
			_add_action(out, seen, special.opener)
	return out


# Collision radius of a boss body. Giants and colossi are slimmer than their
# scale, so the player can reach their legs (as in the sandbox).
static func body_radius_for(height: float) -> float:
	var k: float = height / 2.2
	var tier: BossDefinition.ScaleTier = BossDefinition.tier_for_height(height)
	if tier == BossDefinition.ScaleTier.L or tier == BossDefinition.ScaleTier.XL:
		return minf(0.55 * k, 0.12 * height)
	return 0.55 * k


func _physics_process(delta: float) -> void:
	if world == null or world.paused or _waits.is_empty():
		return
	for i: int in range(_waits.size() - 1, -1, -1):
		var wait: Dictionary = _waits[i]
		var left: float = wait["left"]
		left -= delta
		wait["left"] = left
		if left > 0.0:
			continue
		_waits.remove_at(i)
		if bool(wait["intro"]):
			encounter.finish_intro()
		else:
			var key: StringName = wait["key"]
			encounter.finish_transition(key)


static func _add_action(out: Array[ActionDefinition], seen: Dictionary, action: ActionDefinition) -> void:
	if action == null or seen.has(action.action_id):
		return
	seen[action.action_id] = true
	out.append(action)


# The Encounter's spawner: a body, a mannequin and a registered CombatActor.
func _spawn_body(actor: EncounterActorDef, boss: BossDefinition, where: Transform3D) -> SimFighter:
	var radius: float = body_radius_for(boss.height)
	var body: CharacterBody3D = CharacterBody3D.new()
	body.name = String(actor.actor_key)
	body.collision_layer = 1 << (LAYER_BOSS - 1)
	body.collision_mask = (1 << (LAYER_WORLD - 1)) | (1 << (LAYER_PLAYER - 1))
	body.floor_snap_length = 0.3
	var shape: CollisionShape3D = CollisionShape3D.new()
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.radius = radius
	capsule.height = maxf(boss.height, radius * 2.0)
	shape.shape = capsule
	shape.position = Vector3(0.0, capsule.height * 0.5, 0.0)
	body.add_child(shape)
	add_child(body)
	body.global_transform = where
	body.reset_physics_interpolation()
	var mannequin: Node3D = MannequinFactory.for_body(boss.body_type, boss.height)
	var rig_parts: Dictionary = MannequinSetup.attach(body, mannequin, actions_of(boss), true, boss.scale_tier)
	var combat: CombatActor = CombatActor.new()
	combat.name = "CombatActor"
	combat.actor_id = actor.actor_key
	combat.team = Encounter.TEAM_BOSS
	combat.stats = boss.stats
	combat.hurt_capsules = boss.hurt_capsules
	combat.lock_on_sockets = boss.lock_on_sockets
	combat.parts = boss.parts
	combat.climb_zones = boss.climb_zones
	combat.scale_tier = boss.scale_tier
	combat.giant = boss.scale_tier == BossDefinition.ScaleTier.L or boss.scale_tier == BossDefinition.ScaleTier.XL
	combat.body_radius = radius
	combat.socket_offsets = {&"torso": Vector3(0.0, boss.height * 0.6, 0.0)}
	combat.skeleton_path = NodePath("../Mannequin/Skeleton")
	body.add_child(combat)
	MannequinSetup.setup_drivers(combat, rig_parts)
	var excluded: Array[RID] = [body.get_rid()]
	var giant: Dictionary = rig_parts["giant"]
	if giant.get("leg_ik") != null:
		var leg_ik: GiantLegIKModifier = giant["leg_ik"]
		leg_ik.excluded_bodies = excluded
	if rig_parts["limb_ik"] != null:
		var limb_ik: SurfaceLimbIKModifier = rig_parts["limb_ik"]
		limb_ik.excluded_bodies = excluded
	# Now, not deferred: the encounter needs the fighter in the simulation.
	combat.join(world)
	actors[actor.actor_key] = combat
	return combat.fighter


# One warm copy of every boss body, arrived or not, and the arena's meshes.
func _prewarm(fight: EncounterDefinition, bosses: Dictionary, arena_root: Node) -> void:
	var extras: Array[Node3D] = []
	var x: float = 0.0
	for id: String in fight.boss_ids():
		var boss: BossDefinition = bosses[StringName(id)]
		var warm: Node3D = MannequinFactory.for_body(boss.body_type, boss.height)
		warm.position = Vector3(x, 0.0, 0.0)
		x += maxf(boss.height, 2.0)
		extras.append(warm)
	var roots: Array[Node] = []
	if arena_root != null:
		roots.append(arena_root)
	var prewarm: PipelinePrewarm = PipelinePrewarm.new()
	add_child(prewarm)
	await prewarm.draw_once(roots, extras)
	prewarmed = prewarm.drawn
	prewarm.queue_free()


func _bind_hud(fight: EncounterDefinition, bosses: Dictionary) -> void:
	if hud == null:
		hud = CombatHud.new()
		hud.name = "CombatHud"
		add_child(hud)
	var rows: Dictionary = Encounter.hud_rows(fight, bosses)
	var ids: Array[StringName] = rows["ids"]
	var name_keys: PackedStringArray = rows["name_keys"]
	var shared_bars: PackedStringArray = rows["shared_bars"]
	hud.bind_bosses(world, player.actor_id, ids, name_keys, shared_bars)


func _show_cover() -> void:
	_hide_cover()
	_cover = CanvasLayer.new()
	_cover.name = "LoadingScreen"
	_cover.layer = COVER_LAYER
	var black: ColorRect = ColorRect.new()
	black.color = Color.BLACK
	_cover.add_child(black)
	var label: Label = Label.new()
	label.text = tr(LOADING_KEY)
	_cover.add_child(label)
	add_child(_cover)
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 24)


func _hide_cover() -> void:
	if _cover != null:
		remove_child(_cover)
		_cover.queue_free()
		_cover = null


func _on_intro_started(actor_key: StringName, sequence: CinematicSequence) -> void:
	if auto_finish_sequences:
		_waits.append({"key": actor_key, "intro": true, "left": sequence.nominal_duration})


func _on_transition_started(actor_key: StringName, _phase_index: int, sequence: CinematicSequence) -> void:
	if auto_finish_sequences:
		_waits.append({"key": actor_key, "intro": false, "left": sequence.nominal_duration})


# A checkpoint put the fighters elsewhere: move the bodies after them.
func _on_restored(_snapshot: EncounterSnapshot) -> void:
	player.teleport(player.fighter.xform)
	for key: Variant in actors.keys():
		var combat: CombatActor = actors[key]
		combat.teleport(combat.fighter.xform)
