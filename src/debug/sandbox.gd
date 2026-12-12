extends Node3D
# Combat sandbox (build plan P1.17, S2.11): a lit arena, the player and a
# training dummy built from placeholder data, the camera rig, and debug views.
# Everything is built in code so it runs without art. Controls: see the hint
# on screen; F5 resets both fighters.
# Version 2: F2 swaps the dummy's body through every body type (D-34), sized
# to its scale tier; a many-armed dummy swings its extra arms on their own.
# F3 sends a long-limbed dummy crawling along the alcove path, up the back
# wall and across its ceiling, ending in a drop attack (S2.10).
# At start every body is drawn once behind a black screen, so the graphics
# driver compiles its pipelines then instead of hitching on the first F2.
# Specials (S3.7d): a SpecialDirector and SpecialPresentation run the player's
# special and the dummy's, the last move of its cycle. A giant or colossal
# dummy has no special, and the player's lands on it as the in-arena burst.

const PLAYER_START: Vector3 = Vector3(0.0, 0.0, 4.0)
const DUMMY_START: Vector3 = Vector3(0.0, 0.0, 0.0)
const LAYER_WORLD: int = 1
const LAYER_PLAYER: int = 2
const LAYER_BOSS: int = 3
const LAYER_CAMERA_BLOCK: int = 5
const LAYER_SIGHT_BLOCK: int = 7
const ALCOVE_Z: float = -12.0
const ALCOVE_HEIGHT: float = 5.0
const ALCOVE_DEPTH: float = 6.0
# The F2 cycle: body type and serpent segments (0 = legs).
const BODY_CYCLE := [
	[BossDefinition.BodyType.LONG_LIMBED, 2.2, 0],
	[BossDefinition.BodyType.HUMANOID, 2.4, 0],
	[BossDefinition.BodyType.FLOATING_ROBED, 2.4, 0],
	[BossDefinition.BodyType.MANY_ARMED, 3.0, 0],
	[BossDefinition.BodyType.GIANT, 9.0, 0],
	[BossDefinition.BodyType.COLOSSUS, 30.0, 0],
	[BossDefinition.BodyType.COLOSSUS, 30.0, 14],
]
# F4 opens the playable placeholder fights (S3.F4).
const FIGHT_SELECT_SCENE: String = "res://scenes/sandbox/fight_select.tscn"
# F6 opens the placeholder run (S5.10).
const RUN_DEMO_SCENE: String = "res://scenes/sandbox/run_demo.tscn"
const DUMMY_COLOR: Color = Color(0.45, 0.08, 0.1)

@export var dummy_first_delay: float = 1.0
@export var show_hint: bool = true

var world: CombatWorld
var player_body: CharacterBody3D
var dummy_body: CharacterBody3D
var player_actor: CombatActor
var dummy_actor: CombatActor
var rig: CameraRig
var haptics: HapticsDirector
# F10 opens the settings menu (S4.10); it pauses the game while open.
var settings_menu: SettingsMenu
var hud: CombatHud
var dummy_material: StandardMaterial3D
var crawl_path: Path3D
var crawler: SurfaceCrawlerDriver
var body_index: int = 0
var dummy_rig: Dictionary = {}
var specials: SpecialDirector
var special_view: SpecialPresentation
var dummy_special: SpecialDefinition = PlaceholderMoves.dummy_special()

var _arm_timer: float = 0.0
var _arm_next: int = 0
var _body_label: Label


func _ready() -> void:
	_build_environment()
	_build_arena()
	world = CombatWorld.new()
	world.name = "CombatWorld"
	add_child(world)
	player_body = _build_fighter_body("Player", PLAYER_START, Vector3(0.0, 0.0, -1.0), 0.35, 1.8, Color(0.85, 0.82, 0.76), LAYER_PLAYER, [LAYER_WORLD, LAYER_BOSS])
	(player_body.get_node("Visual") as MeshInstance3D).visible = false
	(player_body.get_node("Facing") as Node3D).visible = false
	var player_rig: Dictionary = MannequinSetup.attach(player_body, MannequinFactory.player(), ProceduralClips.default_actions(), false)
	player_actor = _attach_actor(player_body, &"player", 0, true, PlaceholderMoves.player_stats(), PlaceholderMoves.player_hurt_capsules())
	_start_animation(player_actor, player_rig)
	player_actor.socket_offsets = {&"torso": Vector3(0.0, 1.2, 0.0)}
	var player_brain: PlayerBrain = PlayerBrain.new(PlaceholderMoves.player_moveset(), player_actor.combatant().defense.config)
	player_actor.fighter.brain = player_brain
	spawn_dummy(0)
	_build_crawl_path()
	_prewarm_bodies()
	rig = CameraRig.new()
	rig.name = "CameraRig"
	rig.target_path = player_body.get_path()
	add_child(rig)
	hud = CombatHud.new()
	hud.name = "CombatHud"
	add_child(hud)
	hud.bind(world, &"player", &"dummy", "BOSS_TRAINING_DUMMY")
	_build_specials()
	var driver: PlayerInputDriver = PlayerInputDriver.new()
	driver.name = "PlayerInputDriver"
	driver.actor_path = player_actor.get_path()
	driver.camera_rig_path = rig.get_path()
	add_child(driver)
	var draw: DebugDraw = DebugDraw.new()
	draw.name = "DebugDraw"
	add_child(draw)
	var overlay: DebugOverlay = DebugOverlay.new()
	overlay.name = "DebugOverlay"
	add_child(overlay)
	crawler = SurfaceCrawlerDriver.new()
	crawler.name = "SurfaceCrawler"
	add_child(crawler)
	haptics = HapticsDirector.new()
	haptics.name = "Haptics"
	add_child(haptics)
	haptics.bind_health(player_actor.combatant().health)
	settings_menu = SettingsMenu.new()
	settings_menu.name = "SettingsMenu"
	add_child(settings_menu)
	crawler.landed.connect(_on_crawler_landed)
	crawler.finished.connect(_on_crawler_finished)
	if show_hint:
		_build_hint()
	world.hit_resolved.connect(_on_hit)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventKey and (event as InputEventKey).pressed:
		var key: InputEventKey = event
		if key.physical_keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif key.physical_keycode == KEY_F5:
			reset_fighters()
		elif key.physical_keycode == KEY_F2:
			spawn_dummy((body_index + 1) % BODY_CYCLE.size())
		elif key.physical_keycode == KEY_F3:
			start_crawl()
		elif key.physical_keycode == KEY_F4:
			get_tree().change_scene_to_file.call_deferred(FIGHT_SELECT_SCENE)
		elif key.physical_keycode == KEY_F6:
			get_tree().change_scene_to_file.call_deferred(RUN_DEMO_SCENE)
		elif key.physical_keycode == KEY_F10:
			settings_menu.toggle()


func _process(delta: float) -> void:
	_tint_dummy()
	_swing_extra_arms(delta)


# Replaces the dummy with body BODY_CYCLE[index]. The old body leaves the
# tree at once, so its actor unregisters before the new one registers.
func spawn_dummy(index: int) -> void:
	# A lock holds the old dummy: end it before the body goes.
	if specials != null:
		specials.runner.abort(&"respawn")
	if crawler != null and crawler.running:
		crawler.stop()
	if dummy_body != null and is_instance_valid(dummy_body):
		remove_child(dummy_body)
		dummy_body.queue_free()
	body_index = index
	var entry: Array = BODY_CYCLE[index]
	var body_type: BossDefinition.BodyType = int(entry[0]) as BossDefinition.BodyType
	var height: float = entry[1]
	var segments: int = entry[2]
	var k: float = height / 2.2
	var tier: BossDefinition.ScaleTier = BossDefinition.tier_for_height(height)
	var big: bool = tier == BossDefinition.ScaleTier.L or tier == BossDefinition.ScaleTier.XL
	# Giants and colossi get a slimmer collision capsule than their scale, so
	# the player can reach their legs.
	var radius: float = minf(0.55 * k, 0.12 * height) if big else 0.55 * k
	dummy_body = _build_fighter_body("Dummy", DUMMY_START, Vector3(0.0, 0.0, 1.0), radius, height, DUMMY_COLOR, LAYER_BOSS, [LAYER_WORLD, LAYER_PLAYER])
	dummy_material = (dummy_body.get_node("Visual") as MeshInstance3D).material_override as StandardMaterial3D
	(dummy_body.get_node("Visual") as MeshInstance3D).visible = false
	(dummy_body.get_node("Facing") as Node3D).visible = false
	var mannequin: Node3D = MannequinFactory.colossus(height, segments) if segments > 0 else MannequinFactory.for_body(body_type, height)
	var moves: Array[ActionDefinition] = PlaceholderMoves.dummy_moves()
	if not big:
		moves.append(dummy_special.opener)
	dummy_rig = MannequinSetup.attach(dummy_body, mannequin, moves, true, tier)
	var dummy_skeleton: Skeleton3D = dummy_rig["skeleton"]
	_apply_material(dummy_skeleton, dummy_material)
	var stats: CombatantStats = PlaceholderMoves.dummy_stats()
	if big:
		stats.mass_class = CombatantStats.MassClass.GIANT
	dummy_actor = _attach_actor(dummy_body, &"dummy", 1, false, stats, _scaled_capsules(PlaceholderMoves.dummy_hurt_capsules(), k))
	MannequinSetup.setup_drivers(dummy_actor, dummy_rig)
	dummy_actor.body_radius = minf(0.6 * k, 0.12 * height) if big else 0.6 * k
	dummy_actor.giant = big
	dummy_actor.scale_tier = tier
	dummy_actor.socket_offsets = {&"torso": Vector3(0.0, 1.3, 0.0) * k, &"head": Vector3(0.0, 2.2, 0.0) * k}
	var torso: LockOnSocket = LockOnSocket.new()
	torso.socket = &"torso"
	var head: LockOnSocket = LockOnSocket.new()
	head.socket = &"head"
	head.weight = 0.8
	var sockets: Array[LockOnSocket] = [torso, head]
	dummy_actor.lock_on_sockets = sockets
	dummy_actor.fighter.brain = ScriptedBrain.new(moves, dummy_first_delay)
	var excluded: Array[RID] = [dummy_body.get_rid()]
	var giant: Dictionary = dummy_rig["giant"]
	if giant.get("leg_ik") != null:
		var leg_ik: GiantLegIKModifier = giant["leg_ik"]
		leg_ik.excluded_bodies = excluded
	if dummy_rig["limb_ik"] != null:
		var limb_ik: SurfaceLimbIKModifier = dummy_rig["limb_ik"]
		limb_ik.excluded_bodies = excluded
	_arm_timer = 1.5
	if _body_label != null:
		_body_label.text = _body_text()


func start_crawl() -> bool:
	# Only the long-limbed body crawls (D-34).
	var mannequin: Node3D = dummy_body.get_node("Mannequin") as Node3D
	if MannequinFactory.body_type_of(mannequin) != BossDefinition.BodyType.LONG_LIMBED or crawler.running:
		return false
	crawler.bind(dummy_body, dummy_actor, crawl_path, dummy_rig["driver"] as AnimationDriver)
	crawler.collision_mask = _bits([LAYER_WORLD])
	(dummy_actor.fighter.brain as ScriptedBrain).paused = true
	dummy_actor.combatant().executor.stop(&"crawl")
	return crawler.start(0.0)


func _on_crawler_finished() -> void:
	# The path ends on the ceiling: let go onto the floor below.
	if not crawler.request_drop():
		_end_crawl()


func _on_crawler_landed() -> void:
	_end_crawl()


func _end_crawl() -> void:
	if dummy_actor != null and is_instance_valid(dummy_actor) and dummy_actor.fighter.brain is ScriptedBrain:
		(dummy_actor.fighter.brain as ScriptedBrain).paused = false


func _swing_extra_arms(delta: float) -> void:
	# A many-armed dummy swings one extra arm at a time on its own (S2.3).
	if dummy_actor == null or not is_instance_valid(dummy_actor) or dummy_actor.fighter == null:
		return
	if not dummy_rig.has("arm_drivers"):
		return
	var groups: Array[AnimationDriver] = dummy_rig["arm_drivers"]
	if groups.is_empty():
		return
	_arm_timer -= delta
	if _arm_timer > 0.0:
		return
	_arm_timer = 1.6
	var driver: AnimationDriver = groups[_arm_next % groups.size()]
	_arm_next += 1
	dummy_actor.combatant().start_arm_action(driver.arm_group, PlaceholderMoves.dummy_sweep())


func _scaled_capsules(defs: Array[HurtCapsuleDef], k: float) -> Array[HurtCapsuleDef]:
	var out: Array[HurtCapsuleDef] = []
	for d: HurtCapsuleDef in defs:
		var copy: HurtCapsuleDef = d.duplicate() as HurtCapsuleDef
		copy.point_a = d.point_a * k
		copy.point_b = d.point_b * k
		copy.radius = d.radius * minf(k, 4.0)
		out.append(copy)
	return out


func _body_text() -> String:
	var entry: Array = BODY_CYCLE[body_index]
	var type_index: int = entry[0]
	var type_name: String = BossDefinition.BodyType.keys()[type_index]
	var height: float = entry[1]
	var segments: int = entry[2]
	var tier: String = BossDefinition.ScaleTier.keys()[BossDefinition.tier_for_height(height)]
	var extra: String = " serpent" if segments > 0 else ""
	var crawl: String = ", F3 crawl" if type_index == BossDefinition.BodyType.LONG_LIMBED else ""
	return "Dummy: %s%s, %.1f m, tier %s (F2 next body%s)" % [type_name, extra, height, tier, crawl]


# The player's special and the dummy's, on screen (S3.7d).
func _build_specials() -> void:
	specials = SpecialDirector.new()
	specials.name = "SpecialDirector"
	add_child(specials)
	specials.bind(world)
	special_view = SpecialPresentation.new()
	special_view.name = "SpecialPresentation"
	add_child(special_view)
	special_view.bind(specials, rig, hud)
	special_view.register_player(player_actor)
	# One registration covers every respawned dummy: they share the id.
	specials.register_special(&"dummy", dummy_special)


func reset_fighters() -> void:
	if specials != null:
		specials.runner.abort(&"reset")
	for actor: CombatActor in [player_actor, dummy_actor]:
		var c: Combatant = actor.combatant()
		c.executor.stop(&"reset")
		c.health.hp = c.health.max_hp
		c.health.regain = 0.0
		c.stamina.fill()
		c.posture.reset()
		c.meter.reset()
		c.stun_remaining = 0.0
		c.buffer.end_stun()
		c.heal_charges = c.stats.heal_charges
	if crawler != null and crawler.running:
		crawler.stop()
		_end_crawl()
	player_actor.teleport(Transform3D(Basis.looking_at(Vector3(0.0, 0.0, -1.0)), PLAYER_START))
	dummy_actor.teleport(Transform3D(Basis.looking_at(Vector3(0.0, 0.0, 1.0)), DUMMY_START))


func _on_hit(r: HitResult) -> void:
	# Feel: camera trauma when the player is involved (D-16).
	if r.attacker_id != &"player" and r.defender_id != &"player":
		return
	var reaction: HitFeel.Reaction = r.reaction as HitFeel.Reaction
	if r.blocked():
		reaction = HitFeel.Reaction.LIGHT
	if r.landed() or r.blocked():
		rig.add_trauma(HitFeel.trauma_for(reaction) * (1.0 if r.defender_id == &"player" else 0.5))
	if r.outcome == HitResult.Outcome.KILLED:
		rig.punch_fov(6.0)


func _tint_dummy() -> void:
	# Stand-in for animation: the dummy glows while its telegraph is open and
	# flashes while its attack is live, so deflect timing can be practised.
	if dummy_actor == null or dummy_material == null:
		return
	var base: Color = Color(0.45, 0.08, 0.1)
	var ex: ActionExecutor = dummy_actor.combatant().executor
	var color: Color = base
	if ex.is_running():
		var action: ActionDefinition = ex.action
		var first: float = action.first_active_time()
		if action.telegraph != null and ex.time < first and ex.time >= first - action.telegraph.lead_time:
			var k: float = clampf(1.0 - (first - ex.time) / maxf(action.telegraph.lead_time, 0.01), 0.0, 1.0)
			var warn: Color = Color(1.0, 0.85, 0.2) if action.telegraph.danger != TelegraphCue.Danger.PERILOUS else Color(1.0, 0.1, 0.05)
			color = base.lerp(warn, k)
		elif ex.state.phase == ActionState.Phase.ACTIVE:
			color = Color(1.0, 1.0, 1.0)
	if dummy_actor.combatant().posture.is_broken:
		color = Color(0.3, 0.5, 1.0)
	dummy_material.albedo_color = color


func _build_environment() -> void:
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.02, 0.03)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.3, 0.38)
	env.ambient_light_energy = 0.7
	env.fog_enabled = true
	env.fog_light_color = Color(0.05, 0.05, 0.07)
	env.fog_density = 0.035
	var we: WorldEnvironment = WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.name = "Moon"
	sun.rotation_degrees = Vector3(-55.0, 35.0, 0.0)
	sun.light_energy = 0.55
	sun.light_color = Color(0.7, 0.75, 1.0)
	sun.shadow_enabled = true
	add_child(sun)
	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.name = "Lamp"
	lamp.position = Vector3(2.5, 3.0, -1.5)
	lamp.light_color = Color(1.0, 0.45, 0.3)
	lamp.light_energy = 2.0
	lamp.omni_range = 9.0
	add_child(lamp)


func _build_arena() -> void:
	_static_box("Floor", Vector3(0.0, -0.5, 0.0), Vector3(40.0, 1.0, 40.0), Color(0.12, 0.11, 0.1))
	var pillar_spots: Array[Vector3] = [Vector3(7.0, 2.0, 5.0), Vector3(-7.0, 2.0, 5.0), Vector3(7.0, 2.0, -6.0), Vector3(-7.0, 2.0, -6.0)]
	for i: int in pillar_spots.size():
		_static_box("Pillar%d" % i, pillar_spots[i], Vector3(1.2, 4.0, 1.2), Color(0.2, 0.19, 0.18))
	# Crawl alcove (S2.10): a back wall and a ceiling slab over the north end.
	var wall_color: Color = Color(0.16, 0.15, 0.17)
	_static_box("AlcoveWall", Vector3(0.0, ALCOVE_HEIGHT * 0.5, ALCOVE_Z - 0.5), Vector3(8.0, ALCOVE_HEIGHT, 1.0), wall_color)
	_static_box("AlcoveCeiling", Vector3(0.0, ALCOVE_HEIGHT + 0.5, ALCOVE_Z + ALCOVE_DEPTH * 0.5 - 0.5), Vector3(8.0, 1.0, ALCOVE_DEPTH + 1.0), wall_color)
	_static_box("AlcoveSideL", Vector3(-4.5, ALCOVE_HEIGHT * 0.5, ALCOVE_Z + ALCOVE_DEPTH * 0.5 - 0.5), Vector3(1.0, ALCOVE_HEIGHT, ALCOVE_DEPTH + 1.0), wall_color)
	_static_box("AlcoveSideR", Vector3(4.5, ALCOVE_HEIGHT * 0.5, ALCOVE_Z + ALCOVE_DEPTH * 0.5 - 0.5), Vector3(1.0, ALCOVE_HEIGHT, ALCOVE_DEPTH + 1.0), wall_color)
	var alcove_light: OmniLight3D = OmniLight3D.new()
	alcove_light.name = "AlcoveLight"
	alcove_light.position = Vector3(2.5, ALCOVE_HEIGHT - 1.0, ALCOVE_Z + 3.0)
	alcove_light.light_color = Color(0.6, 0.7, 1.0)
	alcove_light.light_energy = 1.6
	alcove_light.omni_range = 9.0
	add_child(alcove_light)


# The crawl path: across the floor to the alcove, up its back wall, along the
# ceiling. Tilts make the path's up the surface normal on every leg.
# Draws one of every body type in front of the camera for a few frames under
# a black overlay, then removes them. Real encounters will do the same while
# loading (S3.8).
func _prewarm_bodies() -> void:
	var holder: Node3D = Node3D.new()
	holder.name = "Prewarm"
	add_child(holder)
	var x: float = -12.0
	for entry: Array in BODY_CYCLE:
		var body_type: BossDefinition.BodyType = int(entry[0]) as BossDefinition.BodyType
		var height: float = entry[1]
		var segments: int = entry[2]
		var warm_rig: Node3D = MannequinFactory.colossus(height, segments) if segments > 0 else MannequinFactory.for_body(body_type, height)
		holder.add_child(warm_rig)
		warm_rig.position = Vector3(x, 0.0, -20.0)
		_apply_material(MannequinFactory.skeleton_of(warm_rig), dummy_material)
		x += 4.0
	var cover: CanvasLayer = CanvasLayer.new()
	cover.layer = 100
	var black: ColorRect = ColorRect.new()
	black.color = Color.BLACK
	cover.add_child(black)
	add_child(cover)
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for i: int in 4:
		await get_tree().process_frame
	holder.queue_free()
	cover.queue_free()


func _build_crawl_path() -> void:
	crawl_path = Path3D.new()
	crawl_path.name = "CrawlPath"
	var curve: Curve3D = Curve3D.new()
	curve.up_vector_enabled = true
	var z_wall: float = ALCOVE_Z
	var points: Array[Vector3] = [
		Vector3(0.0, 0.0, -1.0),
		Vector3(0.0, 0.0, z_wall + 0.6),
		Vector3(0.0, 0.6, z_wall),
		Vector3(0.0, ALCOVE_HEIGHT - 0.6, z_wall),
		Vector3(0.0, ALCOVE_HEIGHT, z_wall + 0.6),
		Vector3(0.0, ALCOVE_HEIGHT, z_wall + ALCOVE_DEPTH - 1.5),
	]
	for p: Vector3 in points:
		curve.add_point(p)
	crawl_path.curve = curve
	add_child(crawl_path)


func _static_box(box_name: String, at: Vector3, size: Vector3, color: Color) -> StaticBody3D:
	var b: StaticBody3D = StaticBody3D.new()
	b.name = box_name
	b.position = at
	b.collision_layer = _bits([LAYER_WORLD, LAYER_CAMERA_BLOCK, LAYER_SIGHT_BLOCK])
	b.collision_mask = 0
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	shape.shape = box
	b.add_child(shape)
	var mesh_instance: MeshInstance3D = MeshInstance3D.new()
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 1.0
	mesh_instance.material_override = mat
	b.add_child(mesh_instance)
	add_child(b)
	return b


func _build_fighter_body(body_name: String, at: Vector3, facing: Vector3, radius: float, tall: float, color: Color, layer: int, mask_layers: Array) -> CharacterBody3D:
	var body: CharacterBody3D = CharacterBody3D.new()
	body.name = body_name
	body.transform = Transform3D(Basis.looking_at(facing), at)
	body.collision_layer = _bits([layer])
	body.collision_mask = _bits(mask_layers)
	body.floor_snap_length = 0.3
	var shape: CollisionShape3D = CollisionShape3D.new()
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.radius = radius
	capsule.height = tall
	shape.shape = capsule
	shape.position = Vector3(0.0, tall * 0.5, 0.0)
	body.add_child(shape)
	var visual: MeshInstance3D = MeshInstance3D.new()
	visual.name = "Visual"
	var mesh: CapsuleMesh = CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = tall
	mesh.radial_segments = 8
	mesh.rings = 2
	visual.mesh = mesh
	visual.position = Vector3(0.0, tall * 0.5, 0.0)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	visual.material_override = mat
	body.add_child(visual)
	var nose: MeshInstance3D = MeshInstance3D.new()
	nose.name = "Facing"
	var nose_mesh: BoxMesh = BoxMesh.new()
	nose_mesh.size = Vector3(0.18, 0.18, 0.4)
	nose.mesh = nose_mesh
	nose.position = Vector3(0.0, tall * 0.8, -radius)
	body.add_child(nose)
	add_child(body)
	return body


func _start_animation(actor: CombatActor, rig_parts: Dictionary) -> void:
	MannequinSetup.setup_drivers(actor, rig_parts)


func _apply_material(skeleton: Skeleton3D, material: StandardMaterial3D) -> void:
	for child: Node in skeleton.get_children():
		for mesh_node: Node in child.get_children():
			if mesh_node is MeshInstance3D:
				(mesh_node as MeshInstance3D).material_override = material


# The skeleton path is set before the actor enters the tree, so its _ready
# (which resolves the path) already finds the mannequin skeleton.
func _attach_actor(body: CharacterBody3D, id: StringName, team: int, is_player: bool, stats: CombatantStats, capsules: Array[HurtCapsuleDef]) -> CombatActor:
	var actor: CombatActor = CombatActor.new()
	actor.name = "CombatActor"
	actor.actor_id = id
	actor.team = team
	actor.is_player = is_player
	actor.stats = stats
	actor.hurt_capsules = capsules
	if body.has_node("Mannequin/Skeleton"):
		actor.skeleton_path = NodePath("../Mannequin/Skeleton")
	body.add_child(actor)
	return actor


func _build_hint() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.name = "Hint"
	layer.layer = 40
	var label: Label = Label.new()
	label.text = "Click to capture the mouse, Esc to release.\nMove WASD / left stick. Light LMB / RB. Heavy F / RT. Deflect (tap) and guard (hold) RMB / LB.\nDodge Space / B. Heal R / X. Special Q / Y (needs a full meter). Lock on Tab / middle mouse / R3.\nF2 next dummy body. F3 dummy crawls up the alcove wall (long-limbed body). F4 boss fights (M3). F5 reset. F6 placeholder run. F10 settings."
	label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var settings: LabelSettings = LabelSettings.new()
	settings.font_size = 13
	settings.outline_size = 4
	settings.outline_color = Color(0.0, 0.0, 0.0, 0.85)
	label.label_settings = settings
	layer.add_child(label)
	add_child(layer)
	# Bottom-right, clear of the HUD's player panel at bottom-left.
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	_body_label = Label.new()
	_body_label.label_settings = settings
	_body_label.text = _body_text()
	layer.add_child(_body_label)
	_body_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_body_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 12)


static func _bits(layers: Array) -> int:
	var value: int = 0
	for l: int in layers:
		value |= 1 << (l - 1)
	return value
