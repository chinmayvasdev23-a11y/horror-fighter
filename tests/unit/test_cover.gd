extends TestCase
# Arena cover (S3.15c): attacks stop at a standing cover and take hits on it,
# pass over or beside it, and a breakable pillar stops blocking once broken.
# The player stands at the origin facing -Z, the boss 2 m ahead facing back.

const TICK: float = 1.0 / 60.0
const WALL: Vector3 = Vector3(3.0, 1.4, 0.3)
const PILLAR: Vector3 = Vector3(0.8, 3.0, 0.8)

var sim: CombatSimulation
var player: SimFighter
var boss: SimFighter
var hits: Array = []
var results: Array[HitResult] = []
# sim.cover_check holds no reference, so the test does (as the encounter does).
var _kept: ArenaDevices = null


func before_each() -> void:
	hits = []
	results = []
	sim = CombatSimulation.new()
	var c: Combatant = Combatant.new(&"player", PlaceholderMoves.player_stats(), 0)
	player = SimFighter.new(&"player", 0, c)
	player.hurt_defs = PlaceholderMoves.player_hurt_capsules()
	sim.add(player)
	var b: Combatant = Combatant.new(&"boss", PlaceholderMoves.dummy_stats(), 1)
	boss = SimFighter.new(&"boss", 1, b)
	boss.hurt_defs = PlaceholderMoves.dummy_hurt_capsules()
	boss.set_position(Vector3(0.0, 0.0, -2.0))
	boss.face(Vector3.BACK)
	sim.add(boss)


func after_each() -> void:
	sim = null
	player = null
	boss = null
	_kept = null


func _cover(device_states: Array = ["whole"], max_hp: float = 0.0) -> ArenaDeviceDef:
	var d: ArenaDeviceDef = ArenaDeviceDef.new()
	d.device_id = &"cover"
	d.kind = ArenaDeviceDef.Kind.COVER
	d.states = PackedStringArray(device_states)
	d.initial_state = StringName(device_states[0])
	d.max_hp = max_hp
	return d


# The cover standing at `at`, wired into the sim, with the player as user.
func _place(def: ArenaDeviceDef, size: Vector3, at: Vector3 = Vector3(0.0, 0.0, -1.0)) -> ArenaDevices:
	var devices: ArenaDevices = ArenaDevices.new([def])
	devices.add_user(&"player", DeviceIntent.new())
	devices.hit_landed.connect(_on_hit)
	var capsules: Array = []
	for segment: Array in ArenaDevice.cover_segments(size):
		var bottom: Vector3 = segment[0]
		var top: Vector3 = segment[1]
		var radius: float = segment[2]
		capsules.append(WorldCapsule.new(null, at + bottom, at + top, radius))
	devices.set_cover_volume(&"cover", capsules)
	sim.cover_check = devices.cover_clear
	_kept = devices
	return devices


func _on_hit(_id: StringName, attacker: StringName, amount: float, _point: Vector3) -> void:
	hits.append([attacker, amount])


# One action, start to end; the results of hits on fighters are kept.
func _attack(by: SimFighter, action: ActionDefinition, devices: ArenaDevices = null) -> void:
	assert_true(by.combatant.start_action(action))
	for i: int in 150:
		results.append_array(sim.step(TICK))
		if devices != null:
			devices.step(sim)
		if not by.combatant.executor.is_running():
			break


func _hits_on(id: StringName) -> int:
	var count: int = 0
	for r: HitResult in results:
		if r.defender_id == id:
			count += 1
	return count


func test_the_capsules_fill_the_block_without_a_gap() -> void:
	var wall: Array[Array] = ArenaDevice.cover_segments(WALL)
	var radius: float = wall[0][2]
	assert_almost(radius, 0.15, 0.0001, "as thick as the thin side")
	var first: Vector3 = wall[0][0]
	var last: Vector3 = wall[wall.size() - 1][0]
	assert_almost(first.x, -1.35, 0.0001)
	assert_almost(last.x, 1.35, 0.0001)
	for i: int in range(1, wall.size()):
		var a: Vector3 = wall[i - 1][0]
		var b: Vector3 = wall[i][0]
		assert_true(b.x - a.x <= radius + 0.0001, "neighbours overlap")
	var top: Vector3 = wall[0][1]
	assert_almost(top.y + radius, WALL.y, 0.0001)
	var deep: Array[Array] = ArenaDevice.cover_segments(Vector3(0.4, 1.0, 2.0))
	var end: Vector3 = deep[0][0]
	assert_almost(end.z, -0.8, 0.0001, "a row along the longer side")
	assert_eq(ArenaDevice.cover_segments(PILLAR).size(), 1)
	assert_empty(ArenaDevice.cover_segments(Vector3(1.0, 0.0, 1.0)))


func test_a_sweep_through_cover_does_not_hit_the_player() -> void:
	_attack(boss, PlaceholderMoves.dummy_sweep())
	assert_eq(_hits_on(&"player"), 1, "without cover it lands")
	results = []
	_place(_cover(), WALL)
	var before: float = player.combatant.health.hp
	_attack(boss, PlaceholderMoves.dummy_sweep())
	assert_eq(_hits_on(&"player"), 0)
	assert_almost(player.combatant.health.hp, before, 0.001)


func test_cover_works_both_ways() -> void:
	_place(_cover(), WALL)
	_attack(player, PlaceholderMoves.player_light(0))
	assert_eq(_hits_on(&"boss"), 0)


func test_a_shockwave_stops_at_cover() -> void:
	_attack(boss, PlaceholderMoves.dummy_shockwave())
	assert_eq(_hits_on(&"player"), 1, "without cover the ring reaches")
	results = []
	_place(_cover(), WALL)
	_attack(boss, PlaceholderMoves.dummy_shockwave())
	assert_eq(_hits_on(&"player"), 0)


func test_a_swing_over_or_past_cover_lands() -> void:
	_place(_cover(), Vector3(3.0, 0.6, 0.3))
	_attack(boss, PlaceholderMoves.dummy_sweep())
	assert_eq(_hits_on(&"player"), 1, "chest high over a low wall")
	results = []
	_place(_cover(), WALL, Vector3(3.0, 0.0, -1.0))
	_attack(boss, PlaceholderMoves.dummy_sweep())
	assert_eq(_hits_on(&"player"), 1, "the wall is off to the side")


func test_a_wall_behind_the_attacker_does_not_stop_a_thrust() -> void:
	boss.set_position(Vector3(0.0, 0.0, -1.2))
	_place(_cover(), WALL, Vector3(0.0, 0.0, -1.6))
	var thrust: ActionDefinition = PlaceholderMoves.dummy_sweep()
	var sweep: SweptVolume = SweptVolume.new()
	sweep.mode = SweptVolume.Mode.THRUST
	sweep.start_offset = Vector3(0.0, 1.1, -0.4)
	sweep.end_offset = Vector3(0.0, 1.1, -1.0)
	# The tail stays 0.6 m or more behind the attacker, beyond the wall.
	sweep.blade_length = 1.6
	sweep.radius = 0.25
	thrust.sweeps = [sweep]
	_attack(boss, thrust)
	assert_eq(_hits_on(&"player"), 1)


func test_a_cover_without_hp_takes_no_hits() -> void:
	var devices: ArenaDevices = _place(_cover(["up", "down"]), PILLAR)
	assert_false(devices.takes_hits(&"cover"))
	_attack(player, PlaceholderMoves.player_light(0), devices)
	_attack(boss, PlaceholderMoves.dummy_sweep(), devices)
	assert_empty(hits)
	assert_true(devices.is_blocking(&"cover"))
	devices.set_state(&"cover", &"down")
	assert_false(devices.is_blocking(&"cover"), "lowered by a script: no longer in the way")
	results = []
	_attack(boss, PlaceholderMoves.dummy_sweep(), devices)
	assert_eq(_hits_on(&"player"), 1)


func test_a_breakable_pillar_stops_blocking_once_broken() -> void:
	var devices: ArenaDevices = _place(_cover(["whole", "broken"], 20.0), PILLAR)
	assert_true(devices.takes_hits(&"cover"))
	_attack(player, PlaceholderMoves.player_light(0), devices)
	assert_eq(hits, [[&"player", 8.0]], "one hit per swing")
	assert_almost(devices.hp(&"cover"), 12.0, 0.001)
	assert_eq(_hits_on(&"boss"), 0)
	assert_true(devices.is_blocking(&"cover"))
	# The boss is no device user, but its swings break cover too.
	player.set_position(Vector3.ZERO)
	_attack(boss, PlaceholderMoves.dummy_sweep(), devices)
	assert_eq(hits, [[&"player", 8.0], [&"boss", 12.0]])
	assert_eq(devices.state_of(&"cover"), &"broken")
	assert_false(devices.is_blocking(&"cover"))
	assert_false(devices.takes_hits(&"cover"))
	results = []
	_attack(boss, PlaceholderMoves.dummy_sweep(), devices)
	assert_eq(_hits_on(&"player"), 1, "nothing left in the way")
	assert_eq(hits.size(), 2, "rubble takes no hits")


func test_only_the_users_hit_other_devices() -> void:
	var chains: ArenaDeviceDef = ArenaDeviceDef.new()
	chains.device_id = &"chains"
	chains.kind = ArenaDeviceDef.Kind.BREAKABLE
	chains.states = PackedStringArray(["taut", "snapped"])
	chains.initial_state = &"taut"
	chains.max_hp = 20.0
	var devices: ArenaDevices = ArenaDevices.new([chains])
	devices.set_position(&"chains", Vector3(0.0, 0.0, -1.0))
	devices.set_hit_volume(&"chains", Vector3(0.0, 0.3, -1.0), Vector3(0.0, 1.4, -1.0), 0.4)
	_attack(boss, PlaceholderMoves.dummy_sweep(), devices)
	assert_almost(devices.hp(&"chains"), 20.0, 0.001)


func test_cover_stands_only_while_revealed_and_placed() -> void:
	var def: ArenaDeviceDef = _cover(["whole", "broken"], 20.0)
	def.hidden = true
	def.reveal = ArenaDeviceDef.Reveal.STORY_FLAG
	def.reveal_key = &"raised"
	var devices: ArenaDevices = _place(def, WALL)
	var from: Vector3 = Vector3(0.0, 1.0, 0.0)
	var to: Vector3 = Vector3(0.0, 1.0, -2.0)
	assert_true(devices.cover_clear(from, to), "not there yet")
	devices.set_flag(&"raised")
	assert_false(devices.cover_clear(from, to))
	assert_true(devices.cover_clear(from, to, StringName(ArenaDevices.HIT_PREFIX + "cover")), "never in its own way")
	assert_true(devices.has_hit_volume(&"cover"))
	devices.clear_position(&"cover")
	assert_false(devices.has_hit_volume(&"cover"))
	assert_true(devices.cover_clear(from, to), "gone with the scene")


func test_a_broken_pillar_stays_broken_after_a_save() -> void:
	var def: ArenaDeviceDef = _cover(["whole", "broken"], 20.0)
	var devices: ArenaDevices = ArenaDevices.new([def])
	devices.damage(&"cover", 8.0)
	var json: Variant = JSON.parse_string(JSON.stringify(devices.save_state()))
	var data: Dictionary = json
	var restored: ArenaDevices = ArenaDevices.new([def], {&"cover": &"whole"})
	restored.load_state(data)
	assert_almost(restored.hp(&"cover"), 12.0, 0.001)
	assert_true(restored.damage(&"cover", 12.0))
	var broken: ArenaDevices = ArenaDevices.new([def], {&"cover": &"broken"})
	assert_false(broken.is_blocking(&"cover"))


func test_a_breakable_cover_needs_a_state_to_break_to() -> void:
	assert_empty(_cover().validate())
	assert_empty(_cover(["whole", "broken"], 20.0).validate())
	assert_false(_cover(["whole"], 20.0).validate().is_empty())
	assert_false(_cover(["whole", "broken"], -1.0).validate().is_empty())
