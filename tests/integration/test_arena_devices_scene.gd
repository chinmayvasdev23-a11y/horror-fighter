extends TestCase
# Arena devices in the scene (S3.15b): ArenaDevice nodes placed by the
# presenter, the player walking to a sword and drawing it with the HUD prompt,
# chains broken by attacks, reveals and looks, paths and lights toggled by
# effects (also after a retry), and positions dropped by arena swaps. Cover
# (S3.15c): out of the boss's sight, in the way of its attacks, and a pillar
# that breaks; the prompt's default place below the player.

const BELOW: String = "res://tests/fixtures/arena/arena_below.tscn"

var _root: Node3D = null
var _world: CombatWorld = null
var _camera: Camera3D = null
var _arena: Node3D = null
var _player: CombatActor = null
var _brain: PlayerBrain = null
var _presenter: EncounterPresenter = null
var _sequences: Array = []


func before_each() -> void:
	_sequences = []


func after_each() -> void:
	if EventBus.device_sequence_requested.is_connected(_on_sequence):
		EventBus.device_sequence_requested.disconnect(_on_sequence)
	if _root != null:
		_root.get_parent().remove_child(_root)
		_root.queue_free()
		_root = null


func _on_sequence(id: StringName, sequence: CinematicSequence) -> void:
	_sequences.append([id, sequence.sequence_id])


# --- Builders ------------------------------------------------------------------

func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _physics(n: int) -> void:
	for i: int in n:
		await _tree().physics_frame


func _frames(n: int) -> void:
	for i: int in n:
		await _tree().process_frame


func _until(condition: Callable, limit: int = 600) -> bool:
	for i: int in limit:
		if condition.call():
			return true
		await _tree().physics_frame
	return false


func _box(at: Vector3, size: Vector3, group: String = "") -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.position = at
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	if not group.is_empty():
		body.add_to_group(group)
	return body


# A floor and the player. Devices are added to _arena before loading.
func _build() -> void:
	_root = Node3D.new()
	_tree().root.add_child(_root)
	_world = CombatWorld.new()
	_root.add_child(_world)
	_camera = Camera3D.new()
	_root.add_child(_camera)
	_camera.look_at_from_position(Vector3(0.0, 4.0, 8.0), Vector3(0.0, 1.0, 0.0), Vector3.UP)
	_camera.make_current()
	_arena = Node3D.new()
	_root.add_child(_arena)
	_arena.add_child(_box(Vector3(0.0, -0.5, 0.0), Vector3(40.0, 1.0, 40.0)))
	var body: CharacterBody3D = CharacterBody3D.new()
	body.name = "Player"
	body.position = Vector3(0.0, 0.0, 3.0)
	body.collision_layer = 2
	body.collision_mask = 1 | 4
	var shape: CollisionShape3D = CollisionShape3D.new()
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	shape.shape = capsule
	shape.position = Vector3(0.0, 0.9, 0.0)
	body.add_child(shape)
	_root.add_child(body)
	_player = CombatActor.new()
	_player.actor_id = &"player"
	_player.is_player = true
	_player.stats = PlaceholderMoves.player_stats()
	_player.hurt_capsules = PlaceholderMoves.player_hurt_capsules()
	body.add_child(_player)
	_brain = PlayerBrain.new(PlaceholderMoves.player_moveset(), _player.combatant().defense.config)
	_player.fighter.brain = _brain


func _node(id: StringName, at: Vector3, parent: Node = null) -> ArenaDevice:
	var node: ArenaDevice = ArenaDevice.new()
	node.name = String(id)
	node.device_id = id
	node.position = at
	(parent if parent != null else _arena).add_child(node)
	return node


func _def(id: StringName, kind: ArenaDeviceDef.Kind, device_states: Array, hold: float = 0.0) -> ArenaDeviceDef:
	var d: ArenaDeviceDef = ArenaDeviceDef.new()
	d.device_id = id
	d.kind = kind
	d.states = PackedStringArray(device_states)
	d.initial_state = StringName(device_states[0])
	d.hold_time = hold
	return d


func _effect(on_state: StringName, kind: DeviceEffectDef.Kind, target: StringName) -> DeviceEffectDef:
	var e: DeviceEffectDef = DeviceEffectDef.new()
	e.on_state = on_state
	e.kind = kind
	e.target = target
	return e


func _sword(hold: float = 0.5) -> ArenaDeviceDef:
	var d: ArenaDeviceDef = _def(&"sword", ArenaDeviceDef.Kind.PULL_HOLD, ["stuck", "drawn"], hold)
	d.display_name_key = "DEVICE_SWORD"
	return d


func _lever() -> ArenaDeviceDef:
	var d: ArenaDeviceDef = _def(&"lever", ArenaDeviceDef.Kind.SWITCH, ["off", "on"])
	d.display_name_key = "DEVICE_LEVER"
	return d


func _boss(swap: ArenaSwapSpec = null) -> BossDefinition:
	var d: BossDefinition = BossDefinition.new()
	d.boss_id = &"keeper"
	d.display_name_key = "BOSS_TRAINING_DUMMY"
	d.height = 2.4
	d.scale_tier = BossDefinition.ScaleTier.S
	d.stats = PlaceholderMoves.dummy_stats()
	d.hurt_capsules = PlaceholderMoves.dummy_hurt_capsules()
	var phases: Array[BossPhaseDefinition] = []
	for i: int in (2 if swap != null else 1):
		var p: BossPhaseDefinition = BossPhaseDefinition.new()
		p.phase_index = i
		p.entry_hp_pct = 1.0 if i == 0 else 0.5
		var entry: BossMoveEntry = BossMoveEntry.new()
		entry.action = PlaceholderMoves.dummy_sweep()
		entry.max_distance = 3.0
		p.move_pool = [entry]
		phases.append(p)
	if swap != null:
		phases[1].arena_transition = swap
	d.phases = phases
	return d


func _fight(defs: Array[ArenaDeviceDef]) -> EncounterDefinition:
	var arena: ArenaDefinition = ArenaDefinition.new()
	arena.arena_id = &"device_hall"
	arena.devices = defs
	var actor: EncounterActorDef = EncounterActorDef.new()
	actor.actor_key = &"keeper"
	actor.boss_id = &"keeper"
	actor.spawn_offset = Vector3(0.0, 0.0, -14.0)
	var d: EncounterDefinition = EncounterDefinition.new()
	d.encounter_id = &"scene_devices"
	d.arena = arena
	d.actors = [actor]
	return d


# Loads the fight with the keeper standing still, far behind the devices.
func _load(defs: Array[ArenaDeviceDef], swap: ArenaSwapSpec = null, snapshot: EncounterSnapshot = null) -> void:
	_presenter = EncounterPresenter.new()
	_root.add_child(_presenter)
	var errors: PackedStringArray = await _presenter.load_encounter(_fight(defs), {&"keeper": _boss(swap)}, _world, _player, _arena, snapshot)
	assert_empty(errors)
	_player.combatant().health.set_max(100000.0, true)
	_presenter.encounter.brain_of(&"keeper").held = true


func _hud() -> Dictionary:
	return _presenter.hud.snapshot()


func _devices() -> ArenaDevices:
	return _presenter.encounter.devices


# Interact pressed and kept down until released.
func _grab() -> void:
	_brain.intent.press(InputActions.INTERACT)


func _let_go() -> void:
	_brain.intent.hold(InputActions.INTERACT, false)


func _swing() -> void:
	_brain.intent.press(InputActions.ATTACK_LIGHT)
	await _physics(2)
	_brain.intent.hold(InputActions.ATTACK_LIGHT, false)
	await _until(func() -> bool: return not _player.combatant().executor.is_running(), 120)


# --- Tests ----------------------------------------------------------------------

func test_walk_to_the_sword_and_draw_it_with_the_prompt() -> void:
	_build()
	var lever: ArenaDevice = _node(&"lever", Vector3(6.0, 0.0, 3.0))
	var sword: ArenaDevice = _node(&"sword", Vector3(0.0, 0.0, -2.0))
	await _load([_lever(), _sword()])
	await _physics(3)
	await _frames(2)
	assert_vec_almost(_devices().positions[&"sword"], sword.global_position, 0.001)
	assert_vec_almost(_devices().positions[&"lever"], lever.global_position, 0.001)
	assert_eq(_brain.device.in_reach, &"", "5 m away")
	assert_false(_hud()["prompt_visible"])
	var rest: float = sword.moving_part().position.y

	# Walk forward to the sword.
	_brain.intent.move = Vector2(0.0, 1.0)
	var arrived: bool = await _until(func() -> bool: return _brain.device.in_reach == &"sword")
	_brain.intent.move = Vector2.ZERO
	assert_true(arrived, "walked into reach")
	await _physics(3)
	await _frames(2)
	var snap: Dictionary = _hud()
	assert_true(snap["prompt_visible"])
	assert_eq(snap["prompt_caption"], "Draw the sword")
	assert_eq(snap["prompt_key"], "E")
	assert_almost(snap["prompt_progress"], 0.0, 0.001)

	# Hold interact: the bar fills and the sword rises, then it is drawn.
	_grab()
	await _physics(16)
	await _frames(2)
	assert_eq(_brain.device.using, &"sword")
	assert_between(_hud()["prompt_progress"], 0.2, 0.9)
	assert_gt(sword.moving_part().position.y, rest + 0.1, "rising with the hold")
	var drawn: bool = await _until(func() -> bool: return _devices().state_of(&"sword") == &"drawn", 90)
	assert_true(drawn)
	_let_go()
	await _physics(2)
	await _frames(2)
	assert_almost(sword.moving_part().position.y, rest + ArenaDevice.SWORD_LIFT, 0.001)
	assert_false(_hud()["prompt_visible"], "spent: no more prompt")


func test_an_instant_lever_has_no_bar_and_a_timed_prompt_comes_first() -> void:
	_build()
	var lever: ArenaDevice = _node(&"lever", Vector3(0.0, 0.0, 2.0))
	var anchor: Node3D = Node3D.new()
	anchor.name = "Anchor"
	anchor.position = Vector3(0.0, 1.8, 0.0)
	lever.add_child(anchor)
	lever.prompt_anchor = NodePath("Anchor")
	await _load([_lever()])
	await _physics(3)
	await _frames(2)
	assert_true(_hud()["prompt_visible"])
	assert_eq(_hud()["prompt_progress"], -1.0)
	var panel: Control = _presenter.hud.find_child("PromptPanel", true, false) as Control
	var over: Vector2 = _camera.unproject_position(anchor.global_position)
	assert_lt((panel.position + panel.size * 0.5).distance_to(over), 2.0, "floats over the anchor")

	var tilt: float = lever.moving_part().rotation.z
	_grab()
	await _physics(3)
	_let_go()
	await _frames(2)
	assert_eq(_devices().state_of(&"lever"), &"on")
	assert_almost(lever.moving_part().rotation.z, -tilt, 0.001, "thrown over")

	# A special's timed prompt is not overwritten by the device's.
	_presenter.hud.show_prompt(InputActions.GUARD, 0.4, "SPECIAL_PLACEHOLDER")
	await _frames(2)
	assert_eq(_hud()["prompt_caption"], "Special")
	await _physics(40)
	await _frames(3)
	assert_eq(_hud()["prompt_caption"], "Throw the lever", "back once the timed one is over")


func test_the_prompt_without_an_anchor_sits_below_the_player() -> void:
	_build()
	_node(&"lever", Vector3(0.0, 0.0, 2.0))
	await _load([_lever()])
	await _physics(3)
	await _frames(2)
	assert_true(_hud()["prompt_visible"])
	_assert_prompt_low()
	# And after a timed prompt took it over.
	_presenter.hud.show_prompt(InputActions.GUARD, 0.2, "SPECIAL_PLACEHOLDER")
	await _frames(2)
	_assert_prompt_low()


func _assert_prompt_low() -> void:
	var panel: Control = _presenter.hud.find_child("PromptPanel", true, false) as Control
	var screen: Vector2 = panel.get_viewport_rect().size
	var centre: Vector2 = panel.position + panel.size * 0.5
	assert_almost(centre.x, screen.x * 0.5, 2.0)
	assert_almost(centre.y, screen.y * CombatHud.PROMPT_HEIGHT, 2.0)
	assert_true(panel.position.y + panel.size.y <= screen.y, "all of it on screen")


# --- Cover ----------------------------------------------------------------------

func _cover_def(device_states: Array, max_hp: float = 0.0) -> ArenaDeviceDef:
	var d: ArenaDeviceDef = _def(&"pillar", ArenaDeviceDef.Kind.COVER, device_states)
	d.max_hp = max_hp
	return d


# A pillar between the player (z 3) and the keeper, brought up to z 0.2 and
# turned to face the player.
func _load_cover(def: ArenaDeviceDef) -> ArenaDevice:
	_build()
	var node: ArenaDevice = ArenaDevice.new()
	node.device_id = &"pillar"
	node.position = Vector3(0.0, 0.0, 1.6)
	node.cover_size = Vector3(0.8, 3.0, 0.8)
	_arena.add_child(node)
	await _load([def])
	_world.actor_by_id(&"keeper").teleport(Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.0, 0.2)))
	await _physics(3)
	return node


func _keeper_sees_player() -> bool:
	var keeper: SimFighter = _presenter.encounter.fighter(&"keeper")
	return _presenter.encounter.brain_of(&"keeper").fairness.can_see(keeper, _player.fighter, _world.sim.los_check)


# The player's HP lost to one sweep of the keeper's.
func _keeper_sweeps() -> float:
	var health: HealthPool = _player.combatant().health
	var before: float = health.hp
	var keeper: Combatant = _presenter.encounter.fighter(&"keeper").combatant
	assert_true(keeper.start_action(PlaceholderMoves.dummy_sweep()))
	await _until(func() -> bool: return not keeper.executor.is_running(), 240)
	return before - health.hp


func test_cover_hides_the_player_and_stops_the_boss_until_it_is_down() -> void:
	var pillar: ArenaDevice = await _load_cover(_cover_def(["up", "down"]))
	assert_eq(pillar.cover_body().collision_layer, ArenaDevice.COVER_LAYERS)
	assert_false(_keeper_sees_player(), "behind the pillar")
	var lost: float = await _keeper_sweeps()
	assert_almost(lost, 0.0, 0.001, "the sweep stops at the pillar")

	_presenter.encounter.set_device_state(&"pillar", &"down")
	assert_eq(pillar.cover_body().collision_layer, 0)
	await _physics(2)
	assert_true(_keeper_sees_player())
	lost = await _keeper_sweeps()
	assert_gt(lost, 0.0, "nothing in the way")


func test_the_players_attacks_break_a_pillar_and_a_retry_keeps_it_broken() -> void:
	var pillar: ArenaDevice = await _load_cover(_cover_def(["whole", "broken"], 16.0))
	assert_false(_keeper_sees_player())
	await _swing()
	assert_almost(_devices().hp(&"pillar"), 8.0, 0.001)
	await _swing()
	await _frames(2)
	assert_eq(_devices().state_of(&"pillar"), &"broken")
	assert_eq(pillar.cover_body().collision_layer, 0)
	assert_false(pillar.moving_part().visible)
	assert_true(_keeper_sees_player())

	var snapshot: EncounterSnapshot = _presenter.encounter.take_snapshot()
	_root.remove_child(_presenter)
	_presenter.queue_free()
	await _frames(2)
	await _load([_cover_def(["whole", "broken"], 16.0)], null, snapshot)
	await _physics(3)
	assert_false(_devices().is_blocking(&"pillar"))
	assert_eq(pillar.cover_body().collision_layer, 0)


func test_hidden_cover_is_not_solid_until_revealed() -> void:
	var def: ArenaDeviceDef = _cover_def(["up", "down"])
	def.hidden = true
	def.reveal = ArenaDeviceDef.Reveal.STORY_FLAG
	def.reveal_key = &"raised"
	var pillar: ArenaDevice = await _load_cover(def)
	assert_eq(pillar.cover_body().collision_layer, 0)
	assert_true(_keeper_sees_player())
	_devices().set_flag(&"raised")
	await _physics(2)
	assert_eq(pillar.cover_body().collision_layer, ArenaDevice.COVER_LAYERS)
	assert_false(_keeper_sees_player())


func test_attacks_break_the_chains_and_a_hidden_device_shows_when_hit() -> void:
	_build()
	var chains: ArenaDevice = _node(&"chains", Vector3(0.0, 0.0, 1.8))
	var cache: ArenaDevice = _node(&"cache", Vector3(8.0, 0.0, 1.8))
	var taut: ArenaDeviceDef = _def(&"chains", ArenaDeviceDef.Kind.BREAKABLE, ["taut", "snapped"])
	taut.max_hp = 16.0
	var hidden: ArenaDeviceDef = _def(&"cache", ArenaDeviceDef.Kind.SWITCH, ["shut", "open"])
	hidden.hidden = true
	hidden.reveal = ArenaDeviceDef.Reveal.HIT
	await _load([taut, hidden])
	await _physics(3)
	assert_true(chains.moving_part().is_visible_in_tree())
	assert_false(cache.is_shown())
	assert_false(cache.moving_part().is_visible_in_tree(), "unrevealed: not drawn")
	assert_true(_devices().has_hit_volume(&"cache"))

	await _swing()
	assert_almost(_devices().hp(&"chains"), 8.0, 0.001)
	await _swing()
	await _frames(2)
	assert_eq(_devices().state_of(&"chains"), &"snapped")
	assert_false(chains.moving_part().visible, "the links are gone")

	_player.teleport(Transform3D(Basis.IDENTITY, Vector3(8.0, 0.0, 3.0)))
	await _physics(3)
	await _swing()
	await _frames(2)
	assert_true(_devices().is_revealed(&"cache"))
	assert_true(cache.moving_part().is_visible_in_tree())


func test_effects_toggle_paths_and_lights_and_a_retry_shows_them_again() -> void:
	_build()
	_node(&"lever", Vector3(0.0, 0.0, 2.0))
	var door: StaticBody3D = _box(Vector3(10.0, 1.5, 0.0), Vector3(1.0, 3.0, 4.0), "door")
	_arena.add_child(door)
	# Authored hidden: a bridge that is not there yet.
	var bridge: StaticBody3D = _box(Vector3(-10.0, 1.5, 0.0), Vector3(1.0, 3.0, 4.0), "bridge")
	bridge.visible = false
	_arena.add_child(bridge)
	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.add_to_group("lamps")
	_arena.add_child(lamp)
	var lever: ArenaDeviceDef = _lever()
	var sequence: CinematicSequence = CinematicSequence.new()
	sequence.sequence_id = &"gate_opens"
	var show: DeviceEffectDef = _effect(&"on", DeviceEffectDef.Kind.SEQUENCE, &"")
	show.sequence = sequence
	lever.effects = [
		_effect(&"on", DeviceEffectDef.Kind.OPEN_PATH, &"door"),
		_effect(&"on", DeviceEffectDef.Kind.OPEN_PATH, &"bridge"),
		_effect(&"on", DeviceEffectDef.Kind.LIGHTING, &"lamps"),
		show,
	]
	EventBus.device_sequence_requested.connect(_on_sequence)
	await _load([lever])
	await _physics(3)
	assert_true(_blocked(10.0))
	assert_false(_blocked(-10.0), "an unbuilt bridge is not solid")
	assert_true(lamp.visible)

	_grab()
	await _physics(3)
	_let_go()
	await _physics(2)
	assert_false(door.visible)
	assert_false(_blocked(10.0), "the way is open")
	assert_true(bridge.visible)
	assert_true(_blocked(-10.0))
	assert_false(lamp.visible)
	assert_eq(_sequences, [[&"lever", &"gate_opens"]])

	# A retry from a snapshot in a fresh presenter: effects do not fire again,
	# but the groups are as they were left.
	var snapshot: EncounterSnapshot = _presenter.encounter.take_snapshot()
	_root.remove_child(_presenter)
	_presenter.queue_free()
	await _frames(2)
	assert_true(door.visible, "the arena is as authored again")
	assert_eq(_brain.device.in_reach, &"", "the brain lets go of the old fight")
	await _load([lever], null, snapshot)
	await _physics(3)
	assert_false(door.visible)
	assert_true(bridge.visible)
	assert_false(lamp.visible)
	assert_eq(_sequences.size(), 1)


func test_swaps_place_and_drop_devices() -> void:
	_build()
	_node(&"lever", Vector3(0.0, 0.0, 2.0))
	var later: Node3D = Node3D.new()
	later.add_to_group("rubble")
	_arena.add_child(later)
	_node(&"sword", Vector3(3.0, 0.0, 0.0), later)
	var swap: ArenaSwapSpec = ArenaSwapSpec.new()
	swap.kind = ArenaSwapSpec.Kind.IN_PLACE
	swap.groups_on = PackedStringArray(["rubble"])
	await _load([_lever(), _sword()], swap)
	await _physics(3)
	assert_true(_devices().positions.has(&"lever"))
	assert_false(_devices().positions.has(&"sword"), "its part of the arena is not there yet")
	var c: Combatant = _presenter.encounter.fighter(&"keeper").combatant
	c.health.damage(c.health.max_hp * 0.6)
	_presenter.encounter.brain_of(&"keeper").held = false
	var placed: bool = await _until(func() -> bool: return _devices().positions.has(&"sword"))
	assert_true(placed, "the in-place swap brings it")


func test_a_streamed_swap_drops_the_old_arenas_devices() -> void:
	_build()
	_node(&"lever", Vector3(0.0, 0.0, 2.0))
	var swap: ArenaSwapSpec = ArenaSwapSpec.new()
	swap.kind = ArenaSwapSpec.Kind.STREAMED
	swap.target_scene = BELOW
	swap.transit = ArenaSwapSpec.Transit.CUTSCENE
	await _load([_lever()], swap)
	await _physics(3)
	assert_eq(_brain.device.in_reach, &"lever")
	var arrived: Array = []
	_presenter.arena_arrived.connect(func(path: String) -> void: arrived.append(path))
	var c: Combatant = _presenter.encounter.fighter(&"keeper").combatant
	c.health.damage(c.health.max_hp * 0.6)
	_presenter.encounter.brain_of(&"keeper").held = false
	var done: bool = await _until(func() -> bool: return not arrived.is_empty(), 900)
	assert_true(done)
	await _physics(3)
	await _frames(2)
	assert_empty(_devices().positions, "the scene below has no devices")
	assert_eq(_brain.device.in_reach, &"")
	assert_false(_hud()["prompt_visible"])


# Whether something on the world layer stands between z -6 and 6 at x.
func _blocked(x: float) -> bool:
	var space: PhysicsDirectSpaceState3D = _root.get_world_3d().direct_space_state
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(Vector3(x, 1.0, -6.0), Vector3(x, 1.0, 6.0), 1)
	return not space.intersect_ray(query).is_empty()
