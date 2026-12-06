extends TestCase
# Mounted weapons (S3.15d): aim limits, ammo and reload on the shooter's clock,
# shots that damage a lock point's part, the aim assist, shots slowed during a
# lock, what stops or passes a shot, leaving the weapon, the snapshot and the
# player brain's aim and fire.

const TICK: float = 1.0 / 60.0
const WEAPON_ID: StringName = &"ballista"

var sim: CombatSimulation
var player: SimFighter
var intent: DeviceIntent
var devices: ArenaDevices
var weapon: MountedWeaponDef
var results: Array[HitResult] = []


func before_each() -> void:
	results = []
	sim = CombatSimulation.new()
	var c: Combatant = Combatant.new(&"player", PlaceholderMoves.player_stats(), 0)
	c.is_player = true
	player = SimFighter.new(&"player", 0, c)
	player.hurt_defs = PlaceholderMoves.player_hurt_capsules()
	player.xform.origin = Vector3(0.0, 0.0, 1.0)
	sim.add(player)
	intent = DeviceIntent.new()
	weapon = MountedWeaponDef.new()
	var def: ArenaDeviceDef = ArenaDeviceDef.new()
	def.device_id = WEAPON_ID
	def.kind = ArenaDeviceDef.Kind.MOUNTED_WEAPON
	def.states = PackedStringArray(["ready", "spent"])
	def.initial_state = &"ready"
	def.weapon = weapon
	assert_empty(def.validate())
	devices = ArenaDevices.new([def])
	devices.set_position(WEAPON_ID, Vector3.ZERO)
	# The muzzle 1 m up, facing -Z.
	devices.weapons.set_mount(WEAPON_ID, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.0, 0.0)))
	devices.add_user(&"player", intent)
	devices.weapons.shot_hit.connect(_on_shot_hit)


func after_each() -> void:
	sim = null
	player = null
	devices = null


func _on_shot_hit(r: HitResult) -> void:
	results.append(r)


# One combat step and device step. `stick` aims; `fire` and `interact` press.
func _tick(stick: Vector2 = Vector2.ZERO, fire: bool = false, interact: bool = false) -> void:
	sim.step(TICK)
	intent.aim = stick
	intent.fire = fire
	intent.press = interact
	devices.step(sim)


func _run(ticks: int, stick: Vector2 = Vector2.ZERO) -> void:
	for i: int in ticks:
		_tick(stick)


func _mount() -> void:
	_tick(Vector2.ZERO, false, true)
	assert_eq(intent.using, WEAPON_ID)


func _capsule(region: StringName, at: Vector3, radius: float, part: StringName = &"", priority: int = 0) -> HurtCapsuleDef:
	var c: HurtCapsuleDef = HurtCapsuleDef.new()
	c.region_id = region
	c.point_a = at
	c.point_b = at
	c.radius = radius
	c.part_id = part
	c.priority = priority
	return c


# A target whose root is at `at`, with these capsules and lock points (local).
func _boss(at: Vector3, capsules: Array, lock_points: Array = []) -> SimFighter:
	var id: StringName = StringName("boss%d" % sim.fighters.size())
	var c: Combatant = Combatant.new(id, PlaceholderMoves.dummy_stats(), 1)
	var part: BodyPartDef = BodyPartDef.new()
	part.part_id = &"core"
	part.max_hp = 200.0
	part.main_damage_share = 0.25
	var parts: Array[BodyPartDef] = [part]
	c.parts.setup(parts)
	c.health.set_max(1000.0, true)
	var f: SimFighter = SimFighter.new(id, 1, c)
	var defs: Array[HurtCapsuleDef] = []
	defs.assign(capsules)
	f.hurt_defs = defs
	f.xform.origin = at
	var points: Array[Vector3] = []
	for p: Vector3 in lock_points:
		points.append(at + p)
	f.aim_points = func() -> Array[Vector3]: return points
	sim.add(f)
	return f


# A body 10 m ahead at muzzle height.
func _target() -> SimFighter:
	return _boss(Vector3(0.0, 0.0, -10.0), [_capsule(&"body", Vector3(0.0, 1.0, 0.0), 0.5)])


# --- Aim ------------------------------------------------------------------------

func test_aim_moves_at_the_aim_speed_within_the_limits() -> void:
	weapon.max_yaw_deg = 30.0
	weapon.max_pitch_deg = 20.0
	weapon.aim_speed_deg = 60.0
	_mount()
	_run(15, Vector2(1.0, 0.0))
	assert_almost(devices.weapons.aim(WEAPON_ID).x, 15.0, 0.001, "a quarter second at 60 deg/s")
	_run(120, Vector2(1.0, 0.0))
	assert_almost(devices.weapons.aim(WEAPON_ID).x, 30.0, 0.001, "clamped to max_yaw_deg")
	var right: Vector3 = -devices.weapons.aim_transform(WEAPON_ID).basis.z
	assert_gt(right.x, 0.4, "stick right turns the shot to the right (+X facing -Z)")
	_run(120, Vector2(-1.0, 0.0))
	assert_almost(devices.weapons.aim(WEAPON_ID).x, -30.0, 0.001)
	_run(120, Vector2(0.0, 1.0))
	assert_almost(devices.weapons.aim(WEAPON_ID).y, 20.0, 0.001, "clamped to max_pitch_deg")
	assert_gt((-devices.weapons.aim_transform(WEAPON_ID).basis.z).y, 0.3, "stick up aims up")
	_run(120, Vector2(0.0, -1.0))
	assert_almost(devices.weapons.aim(WEAPON_ID).y, -20.0, 0.001)


func test_aim_is_measured_from_the_rest_facing() -> void:
	# A weapon standing turned to face +X.
	devices.weapons.set_mount(WEAPON_ID, Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(0.0, 1.0, 0.0)))
	assert_vec_almost(-devices.weapons.aim_transform(WEAPON_ID).basis.z, Vector3(1.0, 0.0, 0.0), 0.001)
	_mount()
	_run(600, Vector2(1.0, 0.0))
	var forward: Vector3 = -devices.weapons.aim_transform(WEAPON_ID).basis.z
	assert_almost(rad_to_deg(forward.angle_to(Vector3(1.0, 0.0, 0.0))), weapon.max_yaw_deg, 0.01)
	assert_gt(forward.z, 0.0, "to the right of +X is +Z")


# --- Ammo and reload ----------------------------------------------------------------

func test_each_shot_takes_ammo_and_the_last_starts_the_reload() -> void:
	weapon.ammo = 2
	weapon.reload_time = 1.0
	devices.set_ammo(WEAPON_ID, 2)
	_mount()
	_tick(Vector2.ZERO, true)
	assert_eq(devices.ammo(WEAPON_ID), 1)
	assert_eq(devices.weapons.shots.size(), 1)
	assert_false(devices.weapons.is_reloading(WEAPON_ID))
	_tick(Vector2.ZERO, true)
	assert_eq(devices.ammo(WEAPON_ID), 0)
	assert_true(devices.weapons.is_reloading(WEAPON_ID))
	_tick(Vector2.ZERO, true)
	assert_eq(devices.weapons.shots.size(), 2, "empty: nothing is fired")
	# Leaving the weapon does not stop the reload.
	_tick(Vector2.ZERO, false, true)
	assert_eq(intent.using, &"")
	_run(55)
	assert_eq(devices.ammo(WEAPON_ID), 0)
	_run(4)
	assert_eq(devices.ammo(WEAPON_ID), 2, "refilled after reload_time")
	assert_false(devices.weapons.is_reloading(WEAPON_ID))


func test_the_reload_runs_on_the_shooters_clock() -> void:
	weapon.ammo = 1
	weapon.reload_time = 1.0
	devices.set_ammo(WEAPON_ID, 1)
	_mount()
	_tick(Vector2.ZERO, true)
	player.combatant.clock.base_scale = 0.5
	_run(90)
	assert_eq(devices.ammo(WEAPON_ID), 0, "at half speed 1.5 s is 0.75 s")
	_run(40)
	assert_eq(devices.ammo(WEAPON_ID), 1)


# --- Shots --------------------------------------------------------------------------

func test_a_shot_damages_the_lock_points_part_and_the_boss() -> void:
	# A core to the left of and above the body, with its lock point on it.
	var core: Vector3 = Vector3(-1.5, 2.0, 0.0)
	var boss: SimFighter = _boss(Vector3(0.0, 0.0, -10.0), [_capsule(&"body", Vector3(0.0, 1.0, 0.0), 0.5), _capsule(&"core", core, 0.3, &"core")], [core])
	_mount()
	# Aim roughly at it, 2 degrees off: the assist does the rest.
	var to: Vector3 = boss.position() + core - Vector3(0.0, 1.0, 0.0)
	var yaw: float = rad_to_deg(atan2(to.x, -to.z)) + 2.0
	var pitch: float = rad_to_deg(atan2(to.y, Vector2(to.x, to.z).length()))
	devices.weapons.turn(WEAPON_ID, weapon, Vector2(signf(yaw), 0.0), absf(yaw) / weapon.aim_speed_deg)
	devices.weapons.turn(WEAPON_ID, weapon, Vector2(0.0, signf(pitch)), absf(pitch) / weapon.aim_speed_deg)
	assert_true(devices.weapons.aim_point(sim, WEAPON_ID, weapon, 0)["assisted"])
	_tick(Vector2.ZERO, true)
	_run(20)
	assert_eq(results.size(), 1)
	if results.is_empty():
		return
	var r: HitResult = results[0]
	assert_eq(r.outcome, HitResult.Outcome.HIT)
	assert_eq(r.attacker_id, &"player")
	assert_eq(r.defender_id, boss.id)
	assert_true(r.from_device)
	assert_true(r.is_data_marked(), "XL bosses react to it")
	assert_eq(r.part_id, &"core")
	assert_almost(r.part_damage, weapon.part_damage, 0.001)
	assert_almost(boss.combatant.parts.hp(&"core"), 200.0 - weapon.part_damage, 0.001)
	assert_almost(r.hp_damage, weapon.hp_damage, 0.001, "the whole of hp_damage, not the part's share")
	assert_almost(boss.combatant.health.hp, 1000.0 - weapon.hp_damage, 0.001)
	assert_eq(r.hitstun, 0.0)
	assert_almost(player.combatant.meter.value, 0.0, 0.001, "no meter from a weapon")
	assert_empty(devices.weapons.shots, "spent")


func test_the_second_shot_breaks_the_part() -> void:
	var boss: SimFighter = _boss(Vector3(0.0, 0.0, -10.0), [_capsule(&"core", Vector3(0.0, 1.0, 0.0), 0.4, &"core")])
	_mount()
	for i: int in 2:
		_tick(Vector2.ZERO, true)
		_run(20)
	assert_eq(results.size(), 2)
	assert_true(boss.combatant.parts.is_broken(&"core"))
	if results.size() == 2:
		assert_true(results[1].part_broken)
		assert_almost(results[1].part_damage, 200.0 - weapon.part_damage, 0.001, "only what was left")


func test_a_weak_point_just_under_the_skin_takes_the_shot() -> void:
	_boss(Vector3(0.0, 0.0, -10.0), [_capsule(&"body", Vector3(0.0, 1.0, 0.0), 0.8), _capsule(&"heart", Vector3(0.0, 1.0, 0.4), 0.3, &"core", 5)])
	_mount()
	_tick(Vector2.ZERO, true)
	_run(20)
	assert_eq(results.size(), 1)
	if not results.is_empty():
		assert_eq(results[0].region_id, &"heart")


func test_the_aim_assist_reaches_three_degrees_and_no_further() -> void:
	var near: float = 10.0 * tan(deg_to_rad(2.5))
	var far: float = 10.0 * tan(deg_to_rad(3.5))
	var f: SimFighter = _boss(Vector3(0.0, 0.0, -10.0), [], [Vector3(near, 1.0, 0.0)])
	var sent: Dictionary = devices.weapons.aim_point(sim, WEAPON_ID, weapon, 0)
	assert_true(sent["assisted"])
	assert_vec_almost(sent["point"], Vector3(near, 1.0, -10.0), 0.001)
	assert_vec_almost(sent["direction"], Vector3(near, 0.0, -10.0).normalized(), 0.001)
	sim.remove(f.id)
	_boss(Vector3(0.0, 0.0, -10.0), [], [Vector3(far, 1.0, 0.0)])
	sent = devices.weapons.aim_point(sim, WEAPON_ID, weapon, 0)
	assert_false(sent["assisted"])
	assert_vec_almost(sent["direction"], Vector3(0.0, 0.0, -1.0), 0.001)
	# The nearer of two in angle.
	_boss(Vector3(0.0, 0.0, -10.0), [], [Vector3(near, 1.0, 0.0), Vector3(-near * 0.4, 1.0, 0.0)])
	sent = devices.weapons.aim_point(sim, WEAPON_ID, weapon, 0)
	assert_vec_almost(sent["point"], Vector3(-near * 0.4, 1.0, -10.0), 0.001)
	weapon.aim_assist_deg = 0.0
	assert_false(devices.weapons.aim_point(sim, WEAPON_ID, weapon, 0)["assisted"])


func test_a_shot_flies_at_projectile_speed_and_slows_in_a_lock() -> void:
	weapon.projectile_speed = 30.0
	var boss: SimFighter = _target()
	_mount()
	_tick(Vector2.ZERO, true)
	var shot: MountedWeapons.Shot = devices.weapons.shots[0]
	_run(6)
	assert_almost(shot.travelled, 3.0, 0.001, "30 m/s for 0.1 s")
	sim.lock_scale = 0.05
	_run(60)
	assert_almost(shot.travelled, 4.5, 0.001, "a second of lock moves it 1.5 m")
	assert_almost(boss.combatant.health.hp, 1000.0, 0.001)
	sim.lock_scale = 1.0
	_run(20)
	assert_eq(results.size(), 1)


func test_a_fast_shot_does_not_pass_through_a_thin_target() -> void:
	weapon.projectile_speed = 600.0
	weapon.projectile_radius = 0.02
	_boss(Vector3(0.0, 0.0, -17.3), [_capsule(&"chain", Vector3(0.0, 1.0, 0.0), 0.03)])
	_mount()
	_tick(Vector2.ZERO, true)
	_run(5)
	assert_eq(results.size(), 1)


func test_a_wall_stops_a_shot_and_it_ends_at_max_range() -> void:
	var boss: SimFighter = _target()
	# A wall across z = -5.
	sim.los_check = func(from: Vector3, to: Vector3) -> bool: return not (from.z >= -5.0 and to.z < -5.0)
	_mount()
	_tick(Vector2.ZERO, true)
	_run(30)
	assert_empty(results)
	assert_empty(devices.weapons.shots)
	assert_almost(boss.combatant.health.hp, 1000.0, 0.001)
	sim.los_check = Callable()
	sim.remove(boss.id)
	weapon.max_range = 12.0
	_tick(Vector2.ZERO, true)
	_run(8)
	assert_eq(devices.weapons.shots.size(), 1, "8 m of 12")
	_run(6)
	assert_empty(devices.weapons.shots)


func test_standing_cover_stops_a_shot_in_a_headless_fight() -> void:
	var boss: SimFighter = _target()
	# A wall of cover across z = -5, seen by cover_check only (no los_check),
	# as in a fight with no scene (bot runs, tests).
	var asked: Array[StringName] = []
	sim.cover_check = func(from: Vector3, to: Vector3, target_id: StringName) -> bool:
		asked.append(target_id)
		return not (from.z >= -5.0 and to.z < -5.0)
	_mount()
	_tick(Vector2.ZERO, true)
	_run(30)
	assert_empty(results, "no hit behind cover")
	assert_empty(devices.weapons.shots, "no shot left in the air")
	assert_almost(boss.combatant.health.hp, 1000.0, 0.001)
	assert_true(asked.size() > 0 and asked.all(func(id: StringName) -> bool: return id == &""), "asked with no target")
	# The cover gone (broken or lowered): the next shot reaches the boss.
	sim.cover_check = func(_from: Vector3, _to: Vector3, _target_id: StringName) -> bool: return true
	_tick(Vector2.ZERO, true)
	_run(30)
	assert_eq(results.size(), 1)
	assert_almost(boss.combatant.health.hp, 1000.0 - weapon.hp_damage, 0.001)


func test_a_shot_does_not_damage_a_breakable_cover() -> void:
	# The cover set up the way Encounter does (devices.cover_clear), and a
	# pillar that has HP: a shot stops at it and the pillar loses nothing.
	var pillar: ArenaDeviceDef = ArenaDeviceDef.new()
	pillar.device_id = &"pillar"
	pillar.kind = ArenaDeviceDef.Kind.COVER
	pillar.states = PackedStringArray(["whole", "broken"])
	pillar.initial_state = &"whole"
	pillar.max_hp = 50.0
	assert_empty(pillar.validate())
	var cover_devices: ArenaDevices = ArenaDevices.new([pillar])
	var block: Array[WorldCapsule] = []
	for x: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
		var capsule: WorldCapsule = WorldCapsule.new()
		capsule.a = Vector3(x, 0.0, -5.0)
		capsule.b = Vector3(x, 2.0, -5.0)
		capsule.radius = 0.4
		block.append(capsule)
	cover_devices.set_cover_volume(&"pillar", block)
	sim.cover_check = cover_devices.cover_clear
	var boss: SimFighter = _target()
	_mount()
	_tick(Vector2.ZERO, true)
	_run(30)
	assert_empty(results)
	assert_empty(devices.weapons.shots)
	assert_almost(boss.combatant.health.hp, 1000.0, 0.001)
	assert_eq(cover_devices.state_of(&"pillar"), &"whole", "a shot does not hurt the pillar")
	assert_true(cover_devices.is_blocking(&"pillar"))


func test_a_shot_passes_through_an_enemy_that_cannot_be_hurt() -> void:
	var locked: SimFighter = _boss(Vector3(0.0, 0.0, -6.0), [_capsule(&"body", Vector3(0.0, 1.0, 0.0), 0.5)])
	locked.combatant.cinematic_invulnerable = true
	var behind: SimFighter = _target()
	_mount()
	_tick(Vector2.ZERO, true)
	_run(20)
	assert_eq(results.map(func(r: HitResult) -> int: return r.outcome), [HitResult.Outcome.IGNORED, HitResult.Outcome.HIT])
	assert_almost(locked.combatant.health.hp, 1000.0, 0.001)
	assert_almost(behind.combatant.health.hp, 1000.0 - weapon.hp_damage, 0.001)


func test_a_killing_shot_reports_the_kill() -> void:
	var boss: SimFighter = _target()
	boss.combatant.health.set_max(10.0, true)
	_mount()
	_tick(Vector2.ZERO, true)
	_run(20)
	assert_eq(results.size(), 1)
	if not results.is_empty():
		assert_true(results[0].killed)
		assert_eq(results[0].outcome, HitResult.Outcome.KILLED)
	assert_true(boss.combatant.is_dead())


# --- Leaving, ending and saving -----------------------------------------------------

func test_a_stun_leaves_the_weapon_and_the_fights_end_clears_shots() -> void:
	_mount()
	player.combatant.begin_stun(0.2)
	_tick()
	assert_eq(intent.using, &"")
	_run(30)
	_mount()
	_tick(Vector2.ZERO, true)
	assert_eq(devices.weapons.shots.size(), 1)
	devices.end_all_uses()
	assert_empty(devices.weapons.shots)


func test_without_a_muzzle_nothing_is_fired() -> void:
	_mount()
	devices.weapons.clear_mount(WEAPON_ID)
	_tick(Vector2(1.0, 0.0), true)
	assert_empty(devices.weapons.shots)
	assert_eq(devices.ammo(WEAPON_ID), weapon.ammo)


func test_a_snapshot_keeps_ammo_and_the_rest_of_a_reload() -> void:
	weapon.ammo = 1
	weapon.reload_time = 2.0
	devices.set_ammo(WEAPON_ID, 1)
	_mount()
	_tick(Vector2.ZERO, true)
	_run(60)
	var left: float = devices.weapons.reload_left(WEAPON_ID)
	assert_almost(left, 1.0, 0.02)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(devices.save_state()))
	_run(120)
	assert_eq(devices.ammo(WEAPON_ID), 1)
	devices.load_state(saved)
	assert_eq(devices.ammo(WEAPON_ID), 0)
	assert_almost(devices.weapons.reload_left(WEAPON_ID), left, 0.001)
	assert_empty(devices.weapons.shots)
	assert_vec_almost(-devices.weapons.aim_transform(WEAPON_ID).basis.z, Vector3(0.0, 0.0, -1.0), 0.001, "at rest again")
	_run(65)
	assert_eq(devices.ammo(WEAPON_ID), 1)


# --- The player brain ---------------------------------------------------------------

func test_the_brain_sends_aim_and_fire_only_on_a_weapon() -> void:
	var brain: PlayerBrain = PlayerBrain.new(PlaceholderMoves.player_moveset(), player.combatant.defense.config)
	brain.device.using = WEAPON_ID
	brain.intent.move = Vector2(0.0, 1.0)
	brain.intent.look = Vector2(1.0, 0.0)
	brain.intent.press(InputActions.ATTACK_LIGHT)
	brain.think(player, sim, TICK)
	assert_almost(brain.device.aim.length(), 1.0, 0.001, "both sticks, no faster than one")
	assert_gt(brain.device.aim.x, 0.5)
	assert_gt(brain.device.aim.y, 0.5)
	assert_true(brain.device.fire)
	assert_false(player.combatant.executor.is_running(), "no swing from the weapon")
	assert_false(player.combatant.buffer.has_command())
	brain.device.using = &""
	brain.intent.press(InputActions.ATTACK_LIGHT)
	brain.think(player, sim, TICK)
	assert_false(brain.device.fire)
	assert_true(player.combatant.executor.is_running(), "off the weapon an attack is an attack")


func test_the_weapon_data_is_validated() -> void:
	assert_empty(MountedWeaponDef.new().validate())
	var bad: MountedWeaponDef = MountedWeaponDef.new()
	bad.aim_speed_deg = 0.0
	bad.projectile_radius = 0.0
	bad.max_range = 0.0
	bad.max_pitch_deg = 90.0
	assert_eq(bad.validate().size(), 4)
