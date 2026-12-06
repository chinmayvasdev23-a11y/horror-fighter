extends TestCase
# Arena devices core (S3.15): the state machine, reveal rules, combined
# requirements, holds and their interruption, breakables, the step that
# answers a DeviceIntent, the snapshot, and the wiring into Encounter and
# PlayerBrain.

const TICK: float = 1.0 / 60.0

var sim: CombatSimulation
var player: SimFighter
var intent: DeviceIntent
var changes: Array[String] = []
var ended: Array[int] = []
var shown: Array[StringName] = []


func before_each() -> void:
	changes = []
	ended = []
	shown = []
	sim = CombatSimulation.new()
	var c: Combatant = Combatant.new(&"player", PlaceholderMoves.player_stats(), 0)
	player = SimFighter.new(&"player", 0, c)
	player.hurt_defs = PlaceholderMoves.player_hurt_capsules()
	sim.add(player)
	intent = DeviceIntent.new()


func after_each() -> void:
	sim = null
	player = null


# --- Builders ---------------------------------------------------------------------

func dev(id: StringName, kind: ArenaDeviceDef.Kind, device_states: Array = ["idle", "used"], hold: float = 0.0) -> ArenaDeviceDef:
	var d: ArenaDeviceDef = ArenaDeviceDef.new()
	d.device_id = id
	d.kind = kind
	d.states = PackedStringArray(device_states)
	d.initial_state = StringName(device_states[0])
	d.hold_time = hold
	return d


func effect(on_state: StringName, kind: DeviceEffectDef.Kind, target: StringName = &"", phase: int = -1, amount: float = 0.0) -> DeviceEffectDef:
	var e: DeviceEffectDef = DeviceEffectDef.new()
	e.on_state = on_state
	e.kind = kind
	e.target = target
	e.phase_index = phase
	e.amount = amount
	return e


func sword() -> ArenaDeviceDef:
	var d: ArenaDeviceDef = dev(&"sword", ArenaDeviceDef.Kind.PULL_HOLD, ["stuck", "loose", "pulled"], 1.0)
	d.contestable = true
	return d


func track(devices: ArenaDevices) -> void:
	devices.state_changed.connect(_on_changed)
	devices.use_ended.connect(_on_ended)
	devices.revealed.connect(_on_revealed)


func _on_changed(id: StringName, state: StringName) -> void:
	changes.append("%s:%s" % [id, state])


func _on_ended(_id: StringName, _user: StringName, why: ArenaDevices.EndReason) -> void:
	ended.append(why)


func _on_revealed(id: StringName) -> void:
	shown.append(id)


func steps(devices: ArenaDevices, ticks: int, holding: bool = true) -> void:
	for i: int in ticks:
		player.scaled_dt = TICK
		intent.hold = holding
		devices.step(sim)


# --- State machine ---------------------------------------------------------------

func test_switch_toggles_and_pull_stops_at_its_last_state() -> void:
	var lever: ArenaDeviceDef = dev(&"lever", ArenaDeviceDef.Kind.SWITCH, ["off", "on"])
	var pull: ArenaDeviceDef = sword()
	pull.hold_time = 0.0
	var devices: ArenaDevices = ArenaDevices.new([lever, pull])
	track(devices)
	assert_true(devices.begin_use(&"lever", &"player"))
	assert_eq(devices.state_of(&"lever"), &"on")
	assert_eq(devices.user_of(&"lever"), &"", "an instant use ends at once")
	assert_true(devices.begin_use(&"lever", &"player"))
	assert_eq(devices.state_of(&"lever"), &"off", "a switch wraps round")
	assert_true(devices.begin_use(&"sword", &"player"))
	assert_true(devices.begin_use(&"sword", &"player"))
	assert_eq(devices.state_of(&"sword"), &"pulled")
	assert_false(devices.can_use(&"sword", &"player"), "a pull at its last state is spent")
	assert_false(devices.begin_use(&"sword", &"player"))
	assert_eq(changes, ["lever:on", "lever:off", "sword:loose", "sword:pulled"])
	assert_false(devices.set_state(&"sword", &"bent"), "unknown state")
	assert_false(devices.set_state(&"nope", &"on"), "unknown device")


func test_shared_states_and_effects_fire_on_entering_a_state() -> void:
	var shared: Dictionary = {}
	var gate: ArenaDeviceDef = dev(&"gate", ArenaDeviceDef.Kind.SWITCH, ["shut", "open"])
	gate.effects = [effect(&"open", DeviceEffectDef.Kind.SET_FLAG, &"gate_opened"), effect(&"open", DeviceEffectDef.Kind.OPEN_PATH, &"north")]
	var devices: ArenaDevices = ArenaDevices.new([gate], shared)
	assert_eq(shared[&"gate"], &"shut", "the encounter's dictionary is the one filled")
	var fired: Array = []
	devices.effect_fired.connect(func(id: StringName, e: DeviceEffectDef) -> void: fired.append([id, e.kind]))
	assert_true(devices.set_state(&"gate", &"open"))
	assert_eq(shared[&"gate"], &"open")
	assert_true(devices.flags.has(&"gate_opened"))
	assert_eq(fired, [[&"gate", DeviceEffectDef.Kind.SET_FLAG], [&"gate", DeviceEffectDef.Kind.OPEN_PATH]])
	assert_true(devices.set_state(&"gate", &"open"), "already there")
	assert_eq(fired.size(), 2, "no effect fires twice for the same state")


# --- Reveal ----------------------------------------------------------------------

func test_reveal_rules() -> void:
	var by_action: ArenaDeviceDef = dev(&"rune", ArenaDeviceDef.Kind.SWITCH)
	by_action.hidden = true
	by_action.reveal = ArenaDeviceDef.Reveal.ACTION
	by_action.reveal_key = &"lantern"
	var by_hit: ArenaDeviceDef = dev(&"wall", ArenaDeviceDef.Kind.BREAKABLE, ["whole", "broken"])
	by_hit.max_hp = 50.0
	by_hit.hidden = true
	by_hit.reveal = ArenaDeviceDef.Reveal.HIT
	var by_flag: ArenaDeviceDef = dev(&"altar", ArenaDeviceDef.Kind.SWITCH)
	by_flag.hidden = true
	by_flag.reveal = ArenaDeviceDef.Reveal.STORY_FLAG
	by_flag.reveal_key = &"read_tablet"
	var by_item: ArenaDeviceDef = dev(&"slot", ArenaDeviceDef.Kind.COMBINE_SLOT, ["empty", "filled"])
	by_item.hidden = true
	by_item.reveal = ArenaDeviceDef.Reveal.ITEM
	by_item.reveal_key = &"gear"
	var by_effect: ArenaDeviceDef = dev(&"hatch", ArenaDeviceDef.Kind.SWITCH)
	by_effect.hidden = true
	by_effect.reveal = ArenaDeviceDef.Reveal.ACTION
	by_effect.reveal_key = &"never"
	var opener: ArenaDeviceDef = dev(&"crank", ArenaDeviceDef.Kind.SWITCH)
	opener.effects = [effect(&"used", DeviceEffectDef.Kind.REVEAL_DEVICE, &"hatch")]
	var devices: ArenaDevices = ArenaDevices.new([by_action, by_hit, by_flag, by_item, by_effect, opener])
	track(devices)
	for id: StringName in [&"rune", &"wall", &"altar", &"slot", &"hatch"]:
		assert_false(devices.is_revealed(id), "%s starts hidden" % id)
		assert_false(devices.can_use(id, &"player"), "%s cannot be used hidden" % id)
	assert_true(devices.is_revealed(&"crank"))
	devices.notify_action(&"torch")
	assert_false(devices.is_revealed(&"rune"), "another action key")
	devices.notify_action(&"lantern")
	assert_true(devices.is_revealed(&"rune"))
	assert_false(devices.damage(&"wall", 100.0), "a hidden breakable takes no damage")
	devices.notify_hit(&"wall", 20.0)
	assert_true(devices.is_revealed(&"wall"))
	assert_almost(devices.hp(&"wall"), 30.0, 0.001, "the revealing hit also damages it")
	devices.set_flag(&"read_tablet")
	assert_true(devices.is_revealed(&"altar"))
	devices.add_item(&"gear")
	assert_true(devices.is_revealed(&"slot"))
	devices.begin_use(&"crank", &"player")
	assert_true(devices.is_revealed(&"hatch"), "a REVEAL_DEVICE effect")
	assert_eq(shown, [&"rune", &"wall", &"altar", &"slot", &"hatch"], "each reveal is told once")


# --- Requirements ------------------------------------------------------------------

func test_combined_device_needs_devices_in_state_and_items() -> void:
	var left: ArenaDeviceDef = dev(&"left", ArenaDeviceDef.Kind.SWITCH, ["off", "on"])
	var right: ArenaDeviceDef = dev(&"right", ArenaDeviceDef.Kind.PULL_HOLD, ["up", "half", "down"], 0.5)
	var slot: ArenaDeviceDef = dev(&"slot", ArenaDeviceDef.Kind.COMBINE_SLOT, ["empty", "filled"])
	slot.requires_devices = PackedStringArray(["left:on", "right"])
	slot.requires_items = PackedStringArray(["gear"])
	var devices: ArenaDevices = ArenaDevices.new([left, right, slot])
	assert_eq(devices.missing_requirements(&"slot"), PackedStringArray(["left:on", "right:down", "gear"]), "a bare id needs the last state")
	assert_false(devices.begin_use(&"slot", &"player"))
	devices.set_state(&"left", &"on")
	devices.set_state(&"right", &"down")
	assert_eq(devices.missing_requirements(&"slot"), PackedStringArray(["gear"]))
	assert_false(devices.can_use(&"slot", &"player"))
	devices.add_item(&"gear")
	assert_true(devices.requirements_met(&"slot"))
	assert_true(devices.begin_use(&"slot", &"player"))
	assert_eq(devices.state_of(&"slot"), &"filled")
	assert_true(devices.items.has(&"gear"), "items are not used up")


# --- Holds and interruption --------------------------------------------------------

func test_hold_fills_on_the_users_clock_and_completes() -> void:
	var devices: ArenaDevices = ArenaDevices.new([sword()])
	devices.set_position(&"sword", Vector3(0.0, 0.0, -1.0))
	track(devices)
	intent.press = true
	devices.add_user(&"player", intent)
	steps(devices, 1)
	assert_eq(intent.using, &"sword", "interact in reach starts the use")
	assert_eq(devices.user_of(&"sword"), &"player")
	steps(devices, 30)
	assert_between(devices.progress(&"sword"), 0.49, 0.52)
	assert_between(intent.progress, 0.49, 0.52)
	steps(devices, 30)
	assert_eq(devices.state_of(&"sword"), &"loose", "a full hold moves one state on")
	assert_eq(intent.using, &"", "and ends the use")
	assert_eq(ended, [ArenaDevices.EndReason.COMPLETED])


func test_interruptible_hold_is_lost_to_a_hit_and_a_release() -> void:
	var devices: ArenaDevices = ArenaDevices.new([sword()])
	devices.set_position(&"sword", Vector3(0.0, 0.0, -1.0))
	track(devices)
	devices.add_user(&"player", intent)
	intent.press = true
	steps(devices, 31)
	assert_gt(devices.progress(&"sword"), 0.45)
	player.combatant.stun_remaining = 0.4
	steps(devices, 1)
	assert_eq(devices.user_of(&"sword"), &"", "a stun on the user ends the use")
	assert_eq(devices.progress(&"sword"), 0.0, "and the sword sinks back")
	assert_eq(devices.state_of(&"sword"), &"stuck")
	assert_eq(ended, [ArenaDevices.EndReason.INTERRUPTED])
	player.combatant.stun_remaining = 0.0
	intent.press = true
	steps(devices, 1)
	assert_eq(intent.using, &"sword", "it can be grabbed again")
	steps(devices, 10, false)
	assert_eq(intent.using, &"")
	assert_eq(ended.back(), ArenaDevices.EndReason.RELEASED)
	assert_eq(devices.progress(&"sword"), 0.0)


func test_uninterruptible_hold_pauses_on_a_hit_and_keeps_progress() -> void:
	var d: ArenaDeviceDef = sword()
	d.interruptible = false
	var devices: ArenaDevices = ArenaDevices.new([d])
	devices.set_position(&"sword", Vector3(0.0, 0.0, -1.0))
	devices.add_user(&"player", intent)
	intent.press = true
	steps(devices, 31)
	var before: float = devices.progress(&"sword")
	player.combatant.stun_remaining = 0.5
	steps(devices, 10)
	assert_eq(devices.user_of(&"sword"), &"player", "still on the device")
	assert_almost(devices.progress(&"sword"), before, 0.0001, "paused while stunned")
	player.combatant.stun_remaining = 0.0
	steps(devices, 5, false)
	assert_eq(devices.user_of(&"sword"), &"")
	assert_almost(devices.progress(&"sword"), before, 0.0001, "letting go keeps the progress")
	intent.press = true
	steps(devices, 31)
	assert_eq(devices.state_of(&"sword"), &"loose", "the rest of the hold finishes it")


func test_reach_one_user_per_device_and_out_of_reach() -> void:
	var devices: ArenaDevices = ArenaDevices.new([sword()])
	track(devices)
	devices.add_user(&"player", intent)
	intent.press = true
	steps(devices, 1)
	assert_eq(intent.using, &"", "a device with no position cannot be reached")
	devices.set_position(&"sword", Vector3(0.0, 0.0, -3.0), 1.5)
	steps(devices, 1)
	assert_eq(intent.in_reach, &"")
	player.set_position(Vector3(0.0, 0.0, -2.0))
	steps(devices, 1)
	assert_eq(intent.in_reach, &"sword", "reported before interact is pressed")
	assert_true(devices.begin_use(&"sword", &"other"))
	assert_eq(devices.user_of(&"sword"), &"other")
	intent.press = true
	steps(devices, 1)
	assert_eq(intent.using, &"", "someone else holds it")
	assert_eq(intent.in_reach, &"")
	devices.interrupt(&"sword")
	intent.press = true
	steps(devices, 1)
	assert_eq(intent.using, &"sword")
	player.set_position(Vector3(0.0, 0.0, 2.0))
	steps(devices, 1)
	assert_eq(intent.using, &"")
	assert_eq(ended.back(), ArenaDevices.EndReason.OUT_OF_REACH)


func test_breakable_breaks_at_zero_hp_and_cannot_be_used() -> void:
	var chains: ArenaDeviceDef = dev(&"chains", ArenaDeviceDef.Kind.BREAKABLE, ["taut", "snapped"])
	chains.max_hp = 100.0
	chains.effects = [effect(&"snapped", DeviceEffectDef.Kind.SET_FLAG, &"free")]
	var devices: ArenaDevices = ArenaDevices.new([chains])
	assert_false(devices.can_use(&"chains", &"player"))
	assert_false(devices.damage(&"chains", 60.0))
	assert_true(devices.damage(&"chains", 60.0))
	assert_eq(devices.state_of(&"chains"), &"snapped")
	assert_true(devices.flags.has(&"free"))
	assert_false(devices.damage(&"chains", 10.0), "broken once")


func test_mounted_weapon_is_mounted_until_let_go() -> void:
	var ballista: ArenaDeviceDef = dev(&"ballista", ArenaDeviceDef.Kind.MOUNTED_WEAPON, ["ready", "spent"])
	ballista.weapon = MountedWeaponDef.new()
	var devices: ArenaDevices = ArenaDevices.new([ballista])
	devices.set_position(&"ballista", Vector3.ZERO)
	devices.add_user(&"player", intent)
	intent.press = true
	steps(devices, 120)
	assert_eq(intent.using, &"ballista")
	assert_eq(intent.progress, 1.0)
	assert_eq(devices.state_of(&"ballista"), &"ready", "mounting changes no state")
	assert_eq(devices.ammo(&"ballista"), 3)
	steps(devices, 1, false)
	assert_eq(intent.using, &"ballista", "interact need not be held (S3.15d)")
	intent.press = true
	steps(devices, 1)
	assert_eq(intent.using, &"", "a second press leaves it")


# --- Snapshot ------------------------------------------------------------------------

func test_save_and_load_state_round_trip_through_json() -> void:
	var hidden: ArenaDeviceDef = dev(&"rune", ArenaDeviceDef.Kind.SWITCH)
	hidden.hidden = true
	hidden.reveal = ArenaDeviceDef.Reveal.ACTION
	var wall: ArenaDeviceDef = dev(&"wall", ArenaDeviceDef.Kind.BREAKABLE, ["whole", "broken"])
	wall.max_hp = 80.0
	var stubborn: ArenaDeviceDef = sword()
	stubborn.interruptible = false
	var defs: Array = [hidden, wall, stubborn]
	var a: ArenaDevices = ArenaDevices.new(defs)
	a.notify_action(&"anything")
	a.damage(&"wall", 30.0)
	a.begin_use(&"sword", &"player")
	a.advance(&"sword", 0.4)
	a.interrupt(&"sword")
	a.add_item(&"gear")
	a.set_flag(&"met_witch")
	var json: Variant = JSON.parse_string(JSON.stringify(a.save_state()))
	var data: Dictionary = json
	var b: ArenaDevices = ArenaDevices.new(defs)
	b.load_state(data)
	assert_true(b.is_revealed(&"rune"))
	assert_almost(b.hp(&"wall"), 50.0, 0.001)
	assert_almost(b.progress(&"sword"), 0.4, 0.001, "kept progress of a non-interruptible hold")
	assert_true(b.items.has(&"gear"))
	assert_true(b.flags.has(&"met_witch"))
	assert_eq(b.user_of(&"sword"), &"")


# --- Encounter and player ------------------------------------------------------------

func boss_def(id: StringName) -> BossDefinition:
	var d: BossDefinition = BossDefinition.new()
	d.boss_id = id
	d.height = 2.4
	d.scale_tier = BossDefinition.ScaleTier.S
	d.stats = PlaceholderMoves.dummy_stats()
	d.hurt_capsules = PlaceholderMoves.dummy_hurt_capsules()
	var part: BodyPartDef = BodyPartDef.new()
	part.part_id = &"arm"
	part.max_hp = 100.0
	d.parts = [part]
	var phases: Array[BossPhaseDefinition] = []
	for i: int in 2:
		var p: BossPhaseDefinition = BossPhaseDefinition.new()
		p.phase_index = i
		p.entry_hp_pct = 1.0 if i == 0 else 0.01
		var e: BossMoveEntry = BossMoveEntry.new()
		e.action = PlaceholderMoves.dummy_sweep()
		p.move_pool = [e]
		phases.append(p)
	d.phases = phases
	return d


func device_fight(arena: ArenaDefinition) -> Encounter:
	var a: EncounterActorDef = EncounterActorDef.new()
	a.actor_key = &"lord"
	a.boss_id = &"lord"
	a.spawn_offset = Vector3(0.0, 0.0, -8.0)
	var d: EncounterDefinition = EncounterDefinition.new()
	d.encounter_id = &"device_fight"
	var list: Array[EncounterActorDef] = [a]
	d.actors = list
	d.arena = arena
	var fight: Encounter = Encounter.new(d, {&"lord": boss_def(&"lord")}, sim)
	assert_empty(fight.start(player))
	return fight


func test_encounter_applies_effects_reveals_to_bosses_and_snapshots() -> void:
	var s: ArenaDeviceDef = sword()
	s.hold_time = 0.0
	s.effects = [effect(&"pulled", DeviceEffectDef.Kind.START_PHASE, &"", 1), effect(&"loose", DeviceEffectDef.Kind.DAMAGE_PART, &"arm", -1, 40.0)]
	s.owner_boss_id = &"lord"
	var secret: ArenaDeviceDef = dev(&"secret", ArenaDeviceDef.Kind.SWITCH)
	secret.hidden = true
	secret.known_to_boss = false
	secret.reveal = ArenaDeviceDef.Reveal.ACTION
	var arena: ArenaDefinition = ArenaDefinition.new()
	arena.arena_id = &"hall"
	arena.devices = [s, secret]
	var fight: Encounter = device_fight(arena)
	var brain: BossBrain = fight.brain_of(&"lord")
	assert_true(brain.device_positions == fight.devices.positions, "positions are shared with the brain")
	assert_false(brain.fairness.knows_device(&"secret"))
	fight.devices.notify_action(&"look")
	assert_true(brain.fairness.knows_device(&"secret"), "a reveal reaches the boss")
	assert_true(fight.devices.begin_use(&"sword", &"player"))
	assert_almost(fight.fighter(&"lord").combatant.parts.hp(&"arm"), 60.0, 0.001, "DAMAGE_PART on the owner boss")
	var snap: EncounterSnapshot = fight.take_snapshot()
	assert_true(fight.set_device_state(&"sword", &"pulled"))
	assert_eq(fight.device_states[&"sword"], &"pulled")
	fight.step(TICK)
	assert_false(brain.request_phase(1), "START_PHASE already asked the boss for phase 2")
	var restored: EncounterSnapshot = EncounterSnapshot.from_dict(JSON.parse_string(JSON.stringify(snap.to_dict())))
	sim = CombatSimulation.new()
	sim.add(player)
	var again: Encounter = Encounter.new(fight.definition, {&"lord": boss_def(&"lord")}, sim)
	assert_empty(again.start(player, restored))
	assert_eq(again.device_states[&"sword"], &"loose")
	assert_true(again.devices.is_revealed(&"secret"))
	assert_true(again.brain_of(&"lord").fairness.knows_device(&"secret"), "a restored reveal reaches new brains")


func test_player_brain_works_a_device_and_publishes_it() -> void:
	var brain: PlayerBrain = PlayerBrain.new(PlaceholderMoves.player_moveset(), PlaceholderMoves.player_stats().defense_or_default())
	player.brain = brain
	var arena: ArenaDefinition = ArenaDefinition.new()
	arena.arena_id = &"hall"
	arena.devices = [sword()]
	var fight: Encounter = device_fight(arena)
	fight.add_device_user(&"player", brain.device)
	fight.devices.set_position(&"sword", Vector3(0.0, 0.0, -1.0))
	brain.intent.press(InputActions.INTERACT)
	for i: int in 30:
		sim.step(TICK)
		fight.step(TICK)
	assert_eq(brain.using_device_id, &"sword")
	assert_eq(player.combatant.vulnerability_tag, Combatant.VULNERABLE_DEVICE)
	assert_eq(player.velocity, Vector3.ZERO, "the player stands still at the device")
	assert_false(brain.climb.grab, "a device in reach wins over a climb grab")
	for i: int in 40:
		sim.step(TICK)
		fight.step(TICK)
	assert_eq(fight.device_states[&"sword"], &"loose")
	brain.intent.hold(InputActions.INTERACT, false)
	sim.step(TICK)
	fight.step(TICK)
	sim.step(TICK)
	assert_eq(brain.using_device_id, &"")
	assert_ne(player.combatant.vulnerability_tag, Combatant.VULNERABLE_DEVICE)
