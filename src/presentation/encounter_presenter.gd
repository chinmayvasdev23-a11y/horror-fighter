class_name EncounterPresenter
extends Node3D
# Stages an Encounter in a scene (S3.8): behind a loading screen it draws
# every boss body and arena mesh once (PipelinePrewarm), starts the encounter
# with scene bodies (placeholder mannequins) for its actors, and binds the HUD
# with the encounter's shared-bar groups. It only presents: the rules are
# Encounter's, and EncounterNode steps it.
#
# The scene gives the CombatWorld, the player's CombatActor (a child of its
# body, already in the tree) and, optionally, the arena's root node (without
# one, ArenaDefinition.scene is instanced). One presenter stages one fight:
# free it and make a new one for a retry.
#
# Arena swaps (S3.9, D-18): the ArenaStage shows the arena of the boss's
# phase. A change in place switches swap groups at once. A streamed swap
# preloads its scenes when the encounter asks, then either waits the transit
# sequence (CUTSCENE) or puts the player in the traversal scene until they
# reach its Exit marker (TRAVERSAL), and arrives behind the loading screen.
# A scene that will not load leaves the fight where it was.
#
# Arena devices (S3.15b): a DeviceStage places the arena's ArenaDevice nodes in
# the fight (again after every swap), registers the player's brain as the
# device user, shows states and effects and drives the HUD's device prompt.
#
# Sequences: the story layer, above this one, plays intros and phase
# transitions. Until it does (auto_finish_sequences), the presenter waits each
# sequence's nominal duration and tells the encounter it has ended.

signal loaded
signal load_failed(errors: PackedStringArray)
# A streamed swap began: the story layer plays swap.transit_sequence and, with
# auto_finish_sequences off, calls finish_arena_sequence().
signal arena_transit_started(swap: ArenaSwapSpec)
# The fight goes on, in `scene_path` or (after a failed load) where it was.
signal arena_arrived(scene_path: String)
signal arena_load_failed(scene_path: String)

const LAYER_WORLD: int = 1
const LAYER_PLAYER: int = 2
const LAYER_BOSS: int = 3
const COVER_LAYER: int = 100
const LOADING_KEY: String = "ENCOUNTER_LOADING"
# How near (horizontally, in metres) the player gets to a traversal's Exit.
const EXIT_RADIUS: float = 2.0
# Longest wait, after a transit is ready to move on, for a scene to load.
const ARENA_LOAD_TIMEOUT: float = 30.0

# Set before load_encounter().
var scaling: ScalingConfig = null
var boss_index: int = 0
var run_seed: int = 0
var attempt: int = 0
var auto_finish_sequences: bool = true
# The camera whose far plane the arena sets; null = the viewport's current one.
var arena_camera: Camera3D = null
# boss_id -> Color for that boss's body, where the maker's own colour should
# not show (the placeholder roster, S5.10).
var tints: Dictionary = {}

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
var arena_stage: ArenaStage = null
var device_stage: DeviceStage = null
# The streamed swap under way, or null.
var transit: ArenaSwapSpec = null

var _cover: CanvasLayer = null
# {"key": StringName, "intro": bool, "left": float}
var _waits: Array[Dictionary] = []
var _sequence_left: float = 0.0
var _load_wait: float = 0.0
var _walk_skipped: bool = false
var _arriving: bool = false
var _paused_before_arrival: bool = false
var _player_before_transit: Transform3D = Transform3D.IDENTITY
# Boss bodies put away during a traversal: {"actor", "layer", "visible",
# "external"}.
var _parked: Array[Dictionary] = []
# A climbable boss was spawned (S3.F3).
var _has_climbable: bool = false
# Surface crawling (S3.F3e): actor_key -> SurfaceCrawlerDriver, the
# AnimationDriver of every spawned boss, and whether a crawler has left the
# floor since it started.
var _crawlers: Dictionary = {}
var _anim_drivers: Dictionary = {}
var _crawl_left_floor: Dictionary = {}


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
	encounter.actor_spawned.connect(_on_actor_spawned)
	encounter.intro_started.connect(_on_intro_started)
	encounter.phase_transition_started.connect(_on_transition_started)
	encounter.restored.connect(_on_restored)
	encounter.performs_arena_swaps = true
	encounter.arena_preload_wanted.connect(_on_arena_preload_wanted)
	encounter.arena_swap_started.connect(_on_arena_swap_started)
	encounter.arena_swap_finished.connect(_on_arena_swap_finished)
	encounter_node = EncounterNode.new()
	encounter_node.name = "EncounterNode"
	add_child(encounter_node)
	encounter_node.bind(encounter, world)
	var errors: PackedStringArray = encounter.check(player.fighter)
	if errors.is_empty():
		errors = await _stage_arena(fight, bosses, arena_root, snapshot)
	if errors.is_empty():
		# Before the prewarm, so the device meshes are drawn behind the cover.
		_stage_devices()
		await _prewarm(fight, bosses, arena_stage.current())
		errors = encounter.start(player.fighter, snapshot)
	if errors.is_empty():
		arena_stage.apply_camera(arena_camera if arena_camera != null else get_viewport().get_camera_3d())
		_bind_hud(fight, bosses)
		device_stage.hud = hud
		device_stage.sync_user()
		_stage_climbing()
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


# Collision radius of a boss body (BossDefinition.body_radius_for, shared with
# the bodiless simulation since S3.F3c).
static func body_radius_for(height: float) -> float:
	return BossDefinition.body_radius_for(height)


# Freed in the middle of an arrival: the world must not stay paused.
func _exit_tree() -> void:
	if _arriving and is_instance_valid(world):
		world.paused = _paused_before_arrival


# The story layer has played the transit sequence (auto_finish_sequences off).
func finish_arena_sequence() -> void:
	_sequence_left = 0.0


func _physics_process(delta: float) -> void:
	if world == null or world.paused:
		return
	_drive_crawlers()
	if transit != null and not _arriving:
		_drive_transit(delta)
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
	if tints.has(boss.boss_id):
		var tint: Color = tints[boss.boss_id]
		MannequinFactory.recolor(mannequin, tint)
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
	# A boss that walks a root path is placed by its track, not by physics.
	combat.external_motion = walks_a_path(boss)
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
	_anim_drivers[actor.actor_key] = rig_parts["driver"]
	return combat.fighter


# True when the boss's idle track has a root path (S3.F3): its body then
# follows the track (CombatActor.external_motion) instead of physics.
static func walks_a_path(boss: BossDefinition) -> bool:
	if boss.idle_track == &"":
		return false
	for t: MotionTrackDef in boss.motion_tracks:
		if t != null and t.track_id == boss.idle_track:
			return t.root_path != null and t.root_path.point_count >= 2
	return false


# --- Climbing (S3.F3) ---------------------------------------------------------

# After the encounter gave the fighter its brain: a climbable boss joins the
# world's climbing with it, so it hears the player climb and sends its
# SHAKE_OFF windows.
func _on_actor_spawned(key: StringName, _fighter: SimFighter) -> void:
	var combat: CombatActor = actors.get(key, null)
	var boss: BossDefinition = encounter.boss_of(key) if combat != null else null
	if boss != null and boss.crawl_path != &"":
		_stage_crawler(key, combat, boss)
	if boss == null or not boss.is_climbable() or boss.climb_zones.is_empty():
		return
	world.add_climbable(combat)
	_has_climbable = true
	if not is_loading:
		_stage_climbing()


# The player climbs the climbable bosses (registered in _spawn_body) with the
# PlayerBrain's ClimbIntent, and the camera tilts with the climbed zone.
func _stage_climbing() -> void:
	if not _has_climbable:
		return
	var brain: PlayerBrain = player.fighter.brain as PlayerBrain
	if brain == null:
		return
	if world.climbing.climb_state(player.actor_id) == null:
		world.add_climber(player, brain.climb)
	if not world.climbing.attached.is_connected(_on_climb_attached):
		world.climbing.attached.connect(_on_climb_attached)
		world.climbing.detached.connect(_on_climb_detached)


func _camera_rig() -> CameraRig:
	return get_tree().get_first_node_in_group(CameraRig.GROUP) as CameraRig


func _on_climb_attached(climber_id: StringName, _owner_id: StringName, _zone_id: StringName) -> void:
	var rig: CameraRig = _camera_rig()
	if climber_id == player.actor_id and rig != null:
		rig.set_climb_frame(_climb_up, _climb_face)


func _on_climb_detached(climber_id: StringName, _owner_id: StringName, _reason: ClimbCoordinator.DetachReason) -> void:
	var rig: CameraRig = _camera_rig()
	if climber_id == player.actor_id and rig != null:
		rig.clear_climb_frame()


func _climb_up() -> Vector3:
	return world.climbing.climbed_zone_world(player.actor_id).basis.y


# The climber faces into the zone's +Z face (S3.F3b: the rig turns behind them).
func _climb_face() -> Vector3:
	return -world.climbing.climbed_zone_world(player.actor_id).basis.z


# --- Surface crawling (S3.F3e) ----------------------------------------------

# A boss with a crawl_path crawls the arena's Path3D of that name from the
# point nearest its spawn: across the floor, up a wall, over the ceiling. Its
# brain sees the body as clinging (SimFighter.clinging) while the crawler
# places it, so only vs_overhead moves come up; a let-go effect drops it, and
# back on a floor (landed, or the path's way down) it walks and fights.
func _stage_crawler(key: StringName, combat: CombatActor, boss: BossDefinition) -> void:
	var root: Node = arena_stage.current() if arena_stage != null else null
	var path: Path3D = root.find_child(String(boss.crawl_path), true, false) as Path3D if root != null else null
	if path == null or path.curve == null or path.curve.get_baked_length() <= 0.0:
		push_warning("boss %s has crawl_path %s, but the arena has no such Path3D" % [boss.boss_id, boss.crawl_path])
		return
	var driver: SurfaceCrawlerDriver = SurfaceCrawlerDriver.new()
	driver.name = "Crawler_%s" % key
	driver.speed = boss.walk_speed
	driver.collision_mask = 1 << (LAYER_WORLD - 1)
	add_child(driver)
	var anim: AnimationDriver = _anim_drivers.get(key, null)
	driver.bind(combat.body, combat, path, anim)
	var from: float = path.curve.get_closest_offset(path.to_local(combat.body.global_position))
	if not driver.start(from):
		driver.queue_free()
		return
	combat.teleport(driver.crawler.transform())
	_crawlers[key] = driver
	_crawl_left_floor[key] = false
	combat.combatant().action_effect.connect(_on_crawler_effect.bind(key))


func crawler_of(key: StringName) -> SurfaceCrawlerDriver:
	return _crawlers.get(key, null)


func _on_crawler_effect(effect_id: StringName, key: StringName) -> void:
	var driver: SurfaceCrawlerDriver = _crawlers.get(key, null)
	if effect_id == BossDefinition.EFFECT_LET_GO and driver != null:
		driver.request_drop()


# Before the world steps: who holds a surface, and who is back on a floor.
func _drive_crawlers() -> void:
	for key: StringName in _crawlers:
		var driver: SurfaceCrawlerDriver = _crawlers[key]
		var combat: CombatActor = actors.get(key, null)
		if combat == null or not is_instance_valid(combat) or combat.fighter == null:
			continue
		if driver.running and not driver.is_dropping():
			var on_floor: bool = driver.crawler.surface() == SurfaceCrawler.Surface.FLOOR
			if not on_floor:
				_crawl_left_floor[key] = true
			if combat.combatant().is_dead():
				# A dead crawler falls; on the floor it just stops.
				if not driver.request_drop():
					driver.stop()
			elif on_floor and bool(_crawl_left_floor[key]):
				driver.stop()
		# It holds still while it attacks, so a move comes from where it
		# was chosen and the drop falls where its telegraph showed.
		var boss: BossDefinition = encounter.boss_of(key)
		driver.speed = 0.0 if combat.combatant().executor.is_running() else boss.walk_speed
		combat.fighter.clinging = driver.running and not driver.is_dropping()


# --- Arena swaps (S3.9) -------------------------------------------------------

# Brings the stage to the arena the fight starts in (a later phase's, when a
# snapshot resumes there). Returns what stopped it.
func _stage_arena(fight: EncounterDefinition, bosses: Dictionary, arena_root: Node, snapshot: EncounterSnapshot) -> PackedStringArray:
	arena_stage = ArenaStage.new()
	arena_stage.name = "ArenaStage"
	add_child(arena_stage)
	var home: Node = arena_root
	var definition: ArenaDefinition = fight.arena
	if home == null and definition != null and not definition.scene.is_empty():
		if not ResourceLoader.exists(definition.scene, "PackedScene"):
			return PackedStringArray(["arena scene %s does not exist" % definition.scene])
		home = (load(definition.scene) as PackedScene).instantiate()
		arena_stage.add_child(home)
	var tier: BossDefinition.ScaleTier = ArenaRenderSettings.largest_tier(fight, bosses)
	arena_stage.setup(home, ArenaRenderSettings.resolve(definition, tier))
	var plan: ArenaPlan = encounter.arena_plan(snapshot)
	if not plan.scene_path.is_empty() and arena_stage.streamer.request(plan.scene_path):
		while not arena_stage.streamer.is_ready(plan.scene_path) and not arena_stage.streamer.has_failed(plan.scene_path):
			await get_tree().process_frame
	if not arena_stage.show_plan(plan):
		return PackedStringArray(["arena scene %s could not be loaded" % plan.scene_path])
	var anchor: Variant = arena_stage.marker(ArenaStage.BOSS_ANCHOR)
	if anchor != null:
		encounter.anchor = anchor
	return PackedStringArray()


func _stage_devices() -> void:
	device_stage = DeviceStage.new()
	device_stage.name = "DeviceStage"
	add_child(device_stage)
	device_stage.bind(encounter, player)
	device_stage.show_scene(arena_stage.current())


func _on_arena_preload_wanted(swap: ArenaSwapSpec) -> void:
	arena_stage.streamer.request(swap.target_scene)
	if swap.transit == ArenaSwapSpec.Transit.TRAVERSAL:
		arena_stage.streamer.request(swap.traversal_scene)


func _on_arena_swap_started(_from_index: int, _to_index: int, streamed: ArenaSwapSpec) -> void:
	if streamed == null:
		if not arena_stage.show_plan(encounter.arena_plan()):
			push_warning("arena swap in place skipped: its arena was never loaded")
			return
		device_stage.show_scene(arena_stage.current())
		return
	transit = streamed
	_load_wait = 0.0
	_walk_skipped = false
	_sequence_left = streamed.transit_sequence.nominal_duration if streamed.transit_sequence != null else 0.0
	if not auto_finish_sequences:
		_sequence_left = maxf(_sequence_left, 0.001)
	_player_before_transit = player.fighter.xform
	world.climbing.drop(player.fighter.id)
	# A trigger can bring the phase before HP asked for the preload.
	_on_arena_preload_wanted(streamed)
	arena_transit_started.emit(streamed)


func _drive_transit(delta: float) -> void:
	if transit.transit == ArenaSwapSpec.Transit.CUTSCENE:
		if auto_finish_sequences:
			_sequence_left -= delta
		if _sequence_left <= 0.0:
			_arrive_when_loaded(delta)
		return
	if arena_stage.traversal == null and not _walk_skipped:
		_start_walk(delta)
		return
	if not _walk_skipped:
		var exit: Variant = arena_stage.marker(ArenaStage.EXIT)
		if exit != null:
			var gate: Transform3D = exit
			var away: Vector3 = gate.origin - player.fighter.position()
			away.y = 0.0
			if away.length() > EXIT_RADIUS:
				return
		else:
			push_error("traversal %s has no Exit marker" % transit.traversal_scene)
			_walk_skipped = true
	_arrive_when_loaded(delta)


func _start_walk(delta: float) -> void:
	var path: String = transit.traversal_scene
	if arena_stage.enter_traversal(path):
		_load_wait = 0.0
		_park_bosses()
		var spawn: Variant = arena_stage.marker(ArenaStage.PLAYER_SPAWN)
		if spawn != null:
			var at: Transform3D = spawn
			player.teleport(at)
		return
	_load_wait += delta
	if arena_stage.streamer.has_failed(path) or _load_wait >= ARENA_LOAD_TIMEOUT:
		push_error("traversal %s could not be loaded" % path)
		arena_load_failed.emit(path)
		_walk_skipped = true
		_load_wait = 0.0


func _arrive_when_loaded(delta: float) -> void:
	var path: String = transit.target_scene
	if not arena_stage.streamer.is_ready(path) and not arena_stage.streamer.has_failed(path):
		_load_wait += delta
		if _load_wait < ARENA_LOAD_TIMEOUT:
			return
	_arrive()


# Behind the loading screen: the new scene, its meshes drawn once, and
# everyone in their places.
func _arrive() -> void:
	_arriving = true
	var path: String = transit.target_scene
	_paused_before_arrival = world.paused
	world.paused = true
	_show_cover()
	var player_at: Transform3D = _player_before_transit
	var anchor: Transform3D = encounter.anchor
	if arena_stage.show_plan(encounter.arena_plan()):
		var spawn: Variant = arena_stage.marker(ArenaStage.PLAYER_SPAWN)
		if spawn != null:
			player_at = spawn
		var centre: Variant = arena_stage.marker(ArenaStage.BOSS_ANCHOR)
		if centre != null:
			anchor = centre
		# The new arena's devices replace the old ones before they are drawn.
		device_stage.show_scene(arena_stage.current())
		var roots: Array[Node] = [arena_stage.current()]
		var none: Array[Node3D] = []
		await _draw_once(roots, none)
	else:
		push_error("arena scene %s could not be loaded; the fight stays where it is" % path)
		arena_load_failed.emit(path)
		arena_stage.leave_traversal()
		device_stage.show_scene(arena_stage.current())
	_unpark_bosses()
	encounter.finish_arena_swap(player_at, anchor)
	_hide_cover()
	world.paused = _paused_before_arrival
	transit = null
	_arriving = false
	arena_arrived.emit(arena_stage.streamed_path)


# The encounter moved everyone: bodies follow. Without _arrive() (its own
# timeout ran out) the transit is given up.
func _on_arena_swap_finished() -> void:
	if transit != null and not _arriving:
		transit = null
		arena_stage.leave_traversal()
		device_stage.show_scene(arena_stage.current())
		_unpark_bosses()
	_move_bodies()


# Hidden, out of the physics and not falling while the player walks.
func _park_bosses() -> void:
	for key: Variant in actors.keys():
		var combat: CombatActor = actors[key]
		var body: CollisionObject3D = combat.body as CollisionObject3D
		if body == null:
			continue
		_parked.append({"actor": combat, "layer": body.collision_layer, "visible": body.visible, "external": combat.external_motion})
		body.visible = false
		body.collision_layer = 0
		combat.external_motion = true


func _unpark_bosses() -> void:
	for entry: Dictionary in _parked:
		var combat: CombatActor = entry["actor"]
		var body: CollisionObject3D = combat.body as CollisionObject3D
		var layer: int = entry["layer"]
		body.collision_layer = layer
		body.visible = entry["visible"]
		combat.external_motion = entry["external"]
	_parked.clear()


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
	await _draw_once(roots, extras)


func _draw_once(roots: Array[Node], extras: Array[Node3D]) -> void:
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
	_move_bodies()


func _move_bodies() -> void:
	player.teleport(player.fighter.xform)
	for key: Variant in actors.keys():
		var combat: CombatActor = actors[key]
		combat.teleport(combat.fighter.xform)
