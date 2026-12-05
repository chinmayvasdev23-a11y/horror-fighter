extends TestCase
# Devices and the user's attacks (S3.15b): which devices take hits, one hit per
# swing through the real sweeps, positions that leave the scene, and the groups
# OPEN_PATH and LIGHTING toggle, with their save.

const TICK: float = 1.0 / 60.0

var sim: CombatSimulation
var player: SimFighter
var intent: DeviceIntent
var hits: Array = []


func before_each() -> void:
	hits = []
	sim = CombatSimulation.new()
	var c: Combatant = Combatant.new(&"player", PlaceholderMoves.player_stats(), 0)
	player = SimFighter.new(&"player", 0, c)
	player.hurt_defs = PlaceholderMoves.player_hurt_capsules()
	sim.add(player)
	intent = DeviceIntent.new()


func after_each() -> void:
	sim = null
	player = null


func _dev(id: StringName, kind: ArenaDeviceDef.Kind, device_states: Array, max_hp: float = 0.0) -> ArenaDeviceDef:
	var d: ArenaDeviceDef = ArenaDeviceDef.new()
	d.device_id = id
	d.kind = kind
	d.states = PackedStringArray(device_states)
	d.initial_state = StringName(device_states[0])
	d.max_hp = max_hp
	return d


# Devices with the player as user; each hit is recorded.
func _devices(defs: Array) -> ArenaDevices:
	var devices: ArenaDevices = ArenaDevices.new(defs)
	devices.add_user(&"player", intent)
	devices.hit_landed.connect(_on_hit)
	return devices


func _on_hit(id: StringName, attacker: StringName, amount: float, _point: Vector3) -> void:
	hits.append([id, attacker, amount])


# A post 1.2 m in front of the player (forward is -Z).
func _place(devices: ArenaDevices, id: StringName, z: float = -1.2) -> void:
	devices.set_position(id, Vector3(0.0, 0.0, z))
	devices.set_hit_volume(id, Vector3(0.0, 0.3, z), Vector3(0.0, 1.4, z), 0.4)


# One light attack, start to end.
func _swing(devices: ArenaDevices) -> void:
	assert_true(player.combatant.start_action(PlaceholderMoves.player_light(0)))
	for i: int in 40:
		sim.step(TICK)
		devices.step(sim)


func test_a_swing_hits_a_breakable_once_until_it_breaks() -> void:
	var devices: ArenaDevices = _devices([_dev(&"chains", ArenaDeviceDef.Kind.BREAKABLE, ["taut", "snapped"], 20.0)])
	_place(devices, &"chains")
	assert_true(devices.takes_hits(&"chains"))
	_swing(devices)
	assert_eq(hits, [[&"chains", &"player", 8.0]], "one hit per swing, with the attack's HP damage")
	assert_almost(devices.hp(&"chains"), 12.0, 0.001)
	assert_almost(player.combatant.meter.value, 0.0, 0.001, "a device gives no meter")
	_swing(devices)
	_swing(devices)
	assert_eq(devices.state_of(&"chains"), &"snapped")
	assert_false(devices.takes_hits(&"chains"), "broken")
	_swing(devices)
	assert_eq(hits.size(), 3, "a broken device is not hit again")


func test_a_swing_out_of_range_or_after_removal_misses() -> void:
	var devices: ArenaDevices = _devices([_dev(&"chains", ArenaDeviceDef.Kind.BREAKABLE, ["taut", "snapped"], 20.0)])
	_place(devices, &"chains", -5.0)
	_swing(devices)
	_place(devices, &"chains", 1.2)
	_swing(devices)
	assert_empty(hits, "too far, then behind")
	_place(devices, &"chains")
	devices.clear_position(&"chains")
	assert_false(devices.has_hit_volume(&"chains"))
	assert_false(devices.positions.has(&"chains"))
	_swing(devices)
	assert_empty(hits)


func test_a_wall_between_stops_a_sweep_that_checks_sight() -> void:
	var devices: ArenaDevices = _devices([_dev(&"chains", ArenaDeviceDef.Kind.BREAKABLE, ["taut", "snapped"], 20.0)])
	_place(devices, &"chains")
	var swing: ActionDefinition = PlaceholderMoves.player_light(0)
	for sweep: SweptVolume in swing.sweeps:
		sweep.check_line_of_sight = true
	sim.los_check = func(_from: Vector3, _to: Vector3) -> bool: return false
	assert_true(player.combatant.start_action(swing))
	for i: int in 40:
		sim.step(TICK)
		devices.step(sim)
	assert_empty(hits)
	sim.los_check = Callable()


func test_only_devices_that_need_hits_take_them() -> void:
	var lever: ArenaDeviceDef = _dev(&"lever", ArenaDeviceDef.Kind.SWITCH, ["off", "on"])
	var wall: ArenaDeviceDef = _dev(&"wall", ArenaDeviceDef.Kind.SWITCH, ["off", "on"])
	wall.hidden = true
	wall.reveal = ArenaDeviceDef.Reveal.HIT
	var devices: ArenaDevices = _devices([lever, wall])
	_place(devices, &"lever", -1.0)
	_place(devices, &"wall")
	assert_false(devices.takes_hits(&"lever"))
	assert_true(devices.takes_hits(&"wall"), "hidden until hit")
	_swing(devices)
	assert_eq(hits, [[&"wall", &"player", 8.0]])
	assert_true(devices.is_revealed(&"wall"))
	assert_false(devices.takes_hits(&"wall"), "revealed, it is an ordinary switch")


func test_clearing_a_position_ends_the_use_and_the_offer() -> void:
	var devices: ArenaDevices = _devices([_dev(&"lever", ArenaDeviceDef.Kind.SWITCH, ["off", "on"])])
	devices.set_position(&"lever", Vector3(0.0, 0.0, -1.0))
	devices.step(sim)
	assert_eq(intent.in_reach, &"lever")
	devices.clear_position(&"lever")
	assert_eq(intent.in_reach, &"", "at once, not only at the next step")
	assert_true(devices.begin_use(&"lever", &"someone"))
	devices.def_of(&"lever").hold_time = 1.0
	assert_true(devices.begin_use(&"lever", &"player"))
	devices.clear_position(&"lever")
	assert_eq(devices.user_of(&"lever"), &"")
	devices.step(sim)
	assert_eq(intent.in_reach, &"", "a device with no position is not offered")


func test_path_and_light_effects_toggle_and_are_saved() -> void:
	var lever: ArenaDeviceDef = _dev(&"lever", ArenaDeviceDef.Kind.SWITCH, ["off", "on"])
	var effects: Array[DeviceEffectDef] = []
	for entry: Array in [[&"on", DeviceEffectDef.Kind.OPEN_PATH, &"door"], [&"on", DeviceEffectDef.Kind.LIGHTING, &"lamps"], [&"off", DeviceEffectDef.Kind.LIGHTING, &"lamps"]]:
		var e: DeviceEffectDef = DeviceEffectDef.new()
		e.on_state = entry[0]
		e.kind = entry[1]
		e.target = entry[2]
		effects.append(e)
	lever.effects = effects
	var a: ArenaDevices = ArenaDevices.new([lever])
	assert_false(a.is_flipped(&"door"))
	a.set_state(&"lever", &"on")
	assert_true(a.is_flipped(&"door"))
	assert_true(a.is_flipped(&"lamps"))
	a.set_state(&"lever", &"off")
	assert_true(a.is_flipped(&"door"), "no effect on off: the door stays")
	assert_false(a.is_flipped(&"lamps"), "listed on both states: back again")
	var json: Variant = JSON.parse_string(JSON.stringify(a.save_state()))
	var data: Dictionary = json
	var b: ArenaDevices = ArenaDevices.new([lever])
	b.load_state(data)
	assert_true(b.is_flipped(&"door"))
	assert_false(b.is_flipped(&"lamps"))
	data.erase("flipped")
	b.load_state(data)
	assert_false(b.is_flipped(&"door"), "an older snapshot loads without it")
