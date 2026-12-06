class_name ArenaDevices
extends RefCounted
# The interactive objects of one fight (S3.15, D-31): switches, a sword in
# stone, chains, slots for found parts, mounted weapons, cover. One per fight;
# the encounter builds it from its arena and steps it after the combat step.
#
#   states        device_id -> current state. The encounter shares this very
#                 dictionary with every boss brain (BranchContext device_state,
#                 the DEVICE_STATE end condition) and with the snapshot.
#   reveal        a hidden device cannot be used, and is not offered, until it
#                 is revealed: by an action key (notify_action), a hit on it
#                 (notify_hit), a story flag (set_flag), a found item
#                 (add_item), a REVEAL_DEVICE effect, or reveal(). `revealed`
#                 tells the encounter, which reveals it to every boss brain's
#                 fairness gates (a device with known_to_boss = false is
#                 ignored by bosses until then).
#   requirements  requires_devices ("id:state", or a bare id for its last
#                 state) must hold and requires_items must be collected before
#                 the device can be used (combined devices). Items are not used
#                 up.
#   use           a user (a fighter with a DeviceIntent, add_user) presses
#                 interact within `reach` of a usable device: the use starts.
#                 hold_time 0 completes at once; otherwise the user holds
#                 interact while progress fills on the user's own clock
#                 (hit-stop and slow motion apply). Completing moves the device
#                 to its next state: SWITCH wraps round to its first state,
#                 every other kind stops at its last state and can then no
#                 longer be used. A MOUNTED_WEAPON is mounted (progress 1) until
#                 the user presses interact again (see weapons). BREAKABLE
#                 and COVER are never used: a breakable, or a cover with
#                 max_hp above 0, takes damage() and goes to its last state at
#                 0 HP.
#   weapons       a mounted user aims with DeviceIntent.aim and fires with
#                 DeviceIntent.fire. Each shot takes one of ammo(); after the
#                 last the weapon reloads for reload_time on the shooter's
#                 clock, mounted or not, and refills. Aim, reload and the shots
#                 in the air are in `weapons` (MountedWeapons, S3.15d), which
#                 needs the scene's muzzle (weapons.set_mount) to fire.
#                 Shots are removed when every use ends (end_all_uses).
#   interruption  a use ends without completing when the user lets go (a
#                 mounted weapon: presses interact again), moves
#                 out of reach, dies, is stunned or enters a cinematic. For an
#                 interruptible device the progress drops back to 0. For one
#                 that is not, a stun or cinematic only pauses the hold (the
#                 use goes on once the user can act, if still holding), and any
#                 progress is kept when the use ends. This is how a boss
#                 contests a device: its ContestDevice move hits the user.
#   effects       entering a state fires that state's DeviceEffectDefs:
#                 REVEAL_DEVICE and SET_FLAG are applied here; START_PHASE,
#                 DAMAGE_PART, OPEN_PATH, LIGHTING and SEQUENCE are emitted as
#                 `effect_fired` for the encounter and the presentation.
#   positions     device_id -> world position, set by the scene's device nodes
#                 (S3.15b); a device without one cannot be reached. Shared with
#                 the boss brains (BossBrain.device_positions). The owner drops
#                 the positions of devices that left the scene (clear_position).
#   hits          a user's own attack that sweeps through a device's hit volume
#                 (set_hit_volume) is a notify_hit() with the attack's HP
#                 damage. Only devices that need hits take them: an unbroken
#                 BREAKABLE or breakable cover, and a device still hidden until
#                 HIT. A device hit gives no meter, hit-stop or hit-confirm.
#   cover         a COVER device's volume is a set of capsules
#                 (set_cover_volume). While it stands (revealed and not in its
#                 last state) no attack reaches a target through it:
#                 cover_clear() is CombatSimulation.cover_check. A breakable
#                 cover is hit on those same capsules, by every fighter's
#                 attacks, not only the users' (a boss can bring a pillar
#                 down). Sight is the scene's side: the ArenaDevice has a
#                 StaticBody3D for the line-of-sight ray.
#   scene flips   OPEN_PATH and LIGHTING toggle the node group named by their
#                 target each time they fire. Which groups are flipped is kept
#                 here (is_flipped) so a restored fight shows them again.
#
# save_state() and load_state() keep reveals, breakable HP, kept hold progress,
# weapon ammo, items, flags and flipped groups for the encounter snapshot;
# states are saved by the encounter itself. Restoring fires no effects (they
# already happened).

signal state_changed(device_id: StringName, device_state: StringName)
signal revealed(device_id: StringName)
signal effect_fired(device_id: StringName, effect: DeviceEffectDef)
signal use_started(device_id: StringName, user_id: StringName)
signal use_ended(device_id: StringName, user_id: StringName, reason: EndReason)
# A user's attack touched a device that takes hits (S3.15b).
signal hit_landed(device_id: StringName, attacker_id: StringName, amount: float, point: Vector3)

enum EndReason { COMPLETED, RELEASED, OUT_OF_REACH, INTERRUPTED, DIED, REMOVED }

const DEFAULT_REACH: float = 1.5
const EPSILON: float = 0.0001
# Devices as hit targets: a team no fighter is on, and ids that cannot clash
# with a fighter's in an action's HitHistory.
const HIT_TEAM: int = -1000
const HIT_PREFIX: String = "device:"

# Shared: see the header.
var states: Dictionary = {}
var positions: Dictionary = {}
# device_id -> reach in metres (DEFAULT_REACH when missing).
var reach: Dictionary = {}
# device_id -> WorldCapsule in world space, for devices that can be hit.
var _volumes: Dictionary = {}
# device_id -> Array[WorldCapsule] in world space, for COVER devices.
var _cover: Dictionary = {}
# Node groups the effects have toggled (group name -> true).
var _flipped: Dictionary = {}
# Collected item keys and set story flags (key -> true).
var items: Dictionary = {}
var flags: Dictionary = {}
# Aim, reloads and shots of the mounted weapons (S3.15d).
var weapons: MountedWeapons = MountedWeapons.new()

# device_id -> ArenaDeviceDef, in the order added.
var _defs: Dictionary = {}
var _revealed: Dictionary = {}
var _hp: Dictionary = {}
var _progress: Dictionary = {}
var _ammo: Dictionary = {}
# device_id -> user id, while in use.
var _user_of: Dictionary = {}
# user id -> DeviceIntent
var _users: Dictionary = {}


func _init(defs: Array = [], shared_states: Dictionary = {}) -> void:
	states = shared_states
	for d: Variant in defs:
		var def: ArenaDeviceDef = d as ArenaDeviceDef
		if def != null:
			add_device(def)


static func from_arena(arena: ArenaDefinition, shared_states: Dictionary = {}) -> ArenaDevices:
	var defs: Array = []
	if arena != null:
		defs.append_array(arena.devices)
	return ArenaDevices.new(defs, shared_states)


# Adds a device (an arena's, or one a boss brings). Keeps a state already in
# `states` (a restored snapshot) when the device has that state.
func add_device(def: ArenaDeviceDef) -> void:
	if def == null or def.device_id == &"":
		return
	var id: StringName = def.device_id
	_defs[id] = def
	var current: StringName = StringName(str(states.get(id, "")))
	if not def.states.has(String(current)):
		states[id] = def.initial_state
	else:
		states[id] = current
	if not def.hidden:
		_revealed[id] = true
	_hp[id] = def.max_hp
	_progress[id] = 0.0
	if def.weapon != null:
		_ammo[id] = def.weapon.ammo


func has_device(device_id: StringName) -> bool:
	return _defs.has(device_id)


func ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for key: Variant in _defs.keys():
		out.append(StringName(key))
	return out


func def_of(device_id: StringName) -> ArenaDeviceDef:
	var def: ArenaDeviceDef = _defs.get(device_id, null)
	return def


func state_of(device_id: StringName) -> StringName:
	return StringName(str(states.get(device_id, "")))


func is_revealed(device_id: StringName) -> bool:
	return _revealed.has(device_id)


func hp(device_id: StringName) -> float:
	var value: float = _hp.get(device_id, 0.0)
	return value


func progress(device_id: StringName) -> float:
	var value: float = _progress.get(device_id, 0.0)
	return value


func ammo(device_id: StringName) -> int:
	var value: int = _ammo.get(device_id, 0)
	return value


func set_ammo(device_id: StringName, value: int) -> void:
	if _ammo.has(device_id):
		_ammo[device_id] = maxi(value, 0)
		if value > 0:
			weapons.stop_reload(device_id)


func user_of(device_id: StringName) -> StringName:
	return StringName(str(_user_of.get(device_id, "")))


func set_position(device_id: StringName, at: Vector3, reach_metres: float = DEFAULT_REACH) -> void:
	if not _defs.has(device_id):
		return
	positions[device_id] = at
	reach[device_id] = maxf(reach_metres, 0.0)


# The capsule (world space) an attack must touch to hit the device. A radius of
# 0 or less removes it.
func set_hit_volume(device_id: StringName, a: Vector3, b: Vector3, radius: float) -> void:
	if not _defs.has(device_id):
		return
	if radius <= 0.0:
		_volumes.erase(device_id)
		return
	var def: HurtCapsuleDef = HurtCapsuleDef.new()
	def.region_id = device_id
	_volumes[device_id] = WorldCapsule.new(def, a, b, radius)


func has_hit_volume(device_id: StringName) -> bool:
	return _volumes.has(device_id) or _cover.has(device_id)


# The capsules (WorldCapsule, world space) a cover stops attacks with, and that
# take hits when it can break. An empty list removes them.
func set_cover_volume(device_id: StringName, capsules: Array) -> void:
	var def: ArenaDeviceDef = def_of(device_id)
	if def == null or def.kind != ArenaDeviceDef.Kind.COVER:
		return
	var list: Array[WorldCapsule] = []
	for entry: Variant in capsules:
		var capsule: WorldCapsule = entry as WorldCapsule
		if capsule == null:
			continue
		if capsule.def == null:
			capsule.def = HurtCapsuleDef.new()
			capsule.def.region_id = device_id
		list.append(capsule)
	if list.is_empty():
		_cover.erase(device_id)
	else:
		_cover[device_id] = list


# Whether the device is a cover that stops sight and attacks now: revealed, and
# not in its last state (a cover with one state always stands).
func is_blocking(device_id: StringName) -> bool:
	var def: ArenaDeviceDef = def_of(device_id)
	if def == null or def.kind != ArenaDeviceDef.Kind.COVER or not is_revealed(device_id):
		return false
	return def.states.size() < 2 or state_of(device_id) != _last_state(def)


# True when no standing cover lies on the segment (CombatSimulation.cover_check).
# target_id is the HurtTarget being reached: a cover never shields itself.
func cover_clear(from: Vector3, to: Vector3, target_id: StringName = &"") -> bool:
	for key: Variant in _cover.keys():
		var id: StringName = StringName(key)
		if not is_blocking(id) or target_id == StringName(HIT_PREFIX + String(id)):
			continue
		var list: Array[WorldCapsule] = _cover[key]
		for capsule: WorldCapsule in list:
			if CombatGeometry.segment_distance_squared(from, to, capsule.a, capsule.b) <= capsule.radius * capsule.radius:
				return false
	return true


# Whether an attack on the device would do anything now.
func takes_hits(device_id: StringName) -> bool:
	var def: ArenaDeviceDef = def_of(device_id)
	if def == null:
		return false
	if def.hidden and def.reveal == ArenaDeviceDef.Reveal.HIT and not is_revealed(device_id):
		return true
	return _breaks(def) and is_revealed(device_id) and state_of(device_id) != _last_state(def)


# Whether the device has HP to lose: a BREAKABLE, or a cover given max_hp.
func _breaks(def: ArenaDeviceDef) -> bool:
	if def.kind == ArenaDeviceDef.Kind.BREAKABLE:
		return true
	return def.kind == ArenaDeviceDef.Kind.COVER and def.max_hp > 0.0 and def.states.size() >= 2


# The device left the scene: it cannot be reached or hit until placed again,
# and a use of it ends.
func clear_position(device_id: StringName) -> void:
	if user_of(device_id) != &"":
		_end_use(device_id, EndReason.REMOVED)
	positions.erase(device_id)
	reach.erase(device_id)
	_volumes.erase(device_id)
	weapons.clear_mount(device_id)
	_cover.erase(device_id)
	for key: Variant in _users.keys():
		var intent: DeviceIntent = _users[key]
		if intent.in_reach == device_id:
			intent.in_reach = &""


# Whether OPEN_PATH and LIGHTING effects have left this group toggled.
func is_flipped(group: StringName) -> bool:
	return _flipped.has(group)


# --- State ---------------------------------------------------------------------

# Moves a device to a state and fires that state's effects. False for an
# unknown device or state; true (and nothing fired) when it is already there.
func set_state(device_id: StringName, device_state: StringName) -> bool:
	var def: ArenaDeviceDef = def_of(device_id)
	if def == null or not def.states.has(String(device_state)):
		return false
	if state_of(device_id) == device_state:
		return true
	states[device_id] = device_state
	_progress[device_id] = 0.0
	state_changed.emit(device_id, device_state)
	for effect: DeviceEffectDef in def.effects:
		if effect != null and effect.on_state == device_state:
			_apply_effect(device_id, effect)
	return true


# The state a completed use moves to, empty when the device cannot advance.
func next_state(device_id: StringName) -> StringName:
	var def: ArenaDeviceDef = def_of(device_id)
	if def == null or def.states.is_empty():
		return &""
	var i: int = def.states.find(String(state_of(device_id)))
	if i + 1 < def.states.size():
		return StringName(def.states[i + 1])
	if def.kind == ArenaDeviceDef.Kind.SWITCH and def.states.size() > 1:
		return StringName(def.states[0])
	return &""


func _last_state(def: ArenaDeviceDef) -> StringName:
	return StringName(def.states[def.states.size() - 1]) if not def.states.is_empty() else &""


func _apply_effect(device_id: StringName, effect: DeviceEffectDef) -> void:
	match effect.kind:
		DeviceEffectDef.Kind.REVEAL_DEVICE:
			reveal(effect.target)
		DeviceEffectDef.Kind.SET_FLAG:
			set_flag(effect.target)
		DeviceEffectDef.Kind.OPEN_PATH, DeviceEffectDef.Kind.LIGHTING:
			if _flipped.has(effect.target):
				_flipped.erase(effect.target)
			elif effect.target != &"":
				_flipped[effect.target] = true
		_:
			pass
	effect_fired.emit(device_id, effect)


# --- Reveal ----------------------------------------------------------------------

# True when this call revealed it.
func reveal(device_id: StringName) -> bool:
	if not _defs.has(device_id) or _revealed.has(device_id):
		return false
	_revealed[device_id] = true
	revealed.emit(device_id)
	return true


# The player did something a hidden device listens for (an action key).
func notify_action(key: StringName) -> void:
	_reveal_by(ArenaDeviceDef.Reveal.ACTION, key)


# A hit landed on a device: it reveals a device hidden by HIT. A device with HP
# also takes the damage.
func notify_hit(device_id: StringName, amount: float = 0.0) -> void:
	var def: ArenaDeviceDef = def_of(device_id)
	if def == null:
		return
	if def.hidden and def.reveal == ArenaDeviceDef.Reveal.HIT:
		reveal(device_id)
	if amount > 0.0:
		damage(device_id, amount)


func set_flag(key: StringName) -> void:
	if key == &"":
		return
	flags[key] = true
	_reveal_by(ArenaDeviceDef.Reveal.STORY_FLAG, key)


func add_item(key: StringName) -> void:
	if key == &"":
		return
	items[key] = true
	_reveal_by(ArenaDeviceDef.Reveal.ITEM, key)


func _reveal_by(rule: ArenaDeviceDef.Reveal, key: StringName) -> void:
	for id: StringName in ids():
		var def: ArenaDeviceDef = def_of(id)
		if not def.hidden or def.reveal != rule:
			continue
		# An ACTION device with no key answers any action.
		if def.reveal_key == key or (rule == ArenaDeviceDef.Reveal.ACTION and def.reveal_key == &""):
			reveal(id)


# --- Damage ----------------------------------------------------------------------

# Damages a revealed BREAKABLE device or breakable cover; at 0 HP it goes to its
# last state. True when this hit broke it.
func damage(device_id: StringName, amount: float) -> bool:
	var def: ArenaDeviceDef = def_of(device_id)
	if def == null or not _breaks(def) or amount <= 0.0 or not is_revealed(device_id):
		return false
	var broken_state: StringName = _last_state(def)
	if state_of(device_id) == broken_state:
		return false
	var left: float = maxf(hp(device_id) - amount, 0.0)
	_hp[device_id] = left
	if left > EPSILON:
		return false
	set_state(device_id, broken_state)
	return true


# --- Requirements and use --------------------------------------------------------

func requirements_met(device_id: StringName) -> bool:
	return missing_requirements(device_id).is_empty()


# What still stands in the way: "device_id:state" entries and item keys.
func missing_requirements(device_id: StringName) -> PackedStringArray:
	var missing: PackedStringArray = PackedStringArray()
	var def: ArenaDeviceDef = def_of(device_id)
	if def == null:
		return missing
	for req: String in def.requires_devices:
		var parts: PackedStringArray = ArenaDeviceDef.split_requirement(req)
		var other: ArenaDeviceDef = def_of(StringName(parts[0]))
		var wanted: StringName = StringName(parts[1])
		if other != null and wanted == &"":
			wanted = _last_state(other)
		if other == null or state_of(other.device_id) != wanted:
			missing.append("%s:%s" % [parts[0], wanted])
	for item: String in def.requires_items:
		if not items.has(StringName(item)):
			missing.append(item)
	return missing


# Whether `user_id` could start using the device now (reach aside).
func can_use(device_id: StringName, user_id: StringName = &"") -> bool:
	var def: ArenaDeviceDef = def_of(device_id)
	if def == null or not is_revealed(device_id):
		return false
	if def.kind == ArenaDeviceDef.Kind.BREAKABLE or def.kind == ArenaDeviceDef.Kind.COVER:
		return false
	var holder: StringName = user_of(device_id)
	if holder != &"" and holder != user_id:
		return false
	if def.kind != ArenaDeviceDef.Kind.MOUNTED_WEAPON and next_state(device_id) == &"":
		return false
	return requirements_met(device_id)


func add_user(user_id: StringName, intent: DeviceIntent) -> void:
	if user_id != &"" and intent != null:
		_users[user_id] = intent


func remove_user(user_id: StringName) -> void:
	var device: StringName = using_of(user_id)
	if device != &"":
		_end_use(device, EndReason.REMOVED)
	_users.erase(user_id)


# The device `user_id` is using, empty when none.
func using_of(user_id: StringName) -> StringName:
	for key: Variant in _user_of.keys():
		if StringName(str(_user_of[key])) == user_id:
			return StringName(key)
	return &""


# The nearest device `user_id` could use from `at`, empty when none in reach.
func usable_in_reach(user_id: StringName, at: Vector3) -> StringName:
	var best: StringName = &""
	var best_d: float = INF
	for id: StringName in ids():
		if not positions.has(id) or not can_use(id, user_id):
			continue
		var p: Vector3 = positions[id]
		var d: float = p.distance_to(at)
		var r: float = reach.get(id, DEFAULT_REACH)
		if d <= r + EPSILON and d < best_d:
			best = id
			best_d = d
	return best


# Starts a use without the reach check (a script, a test, a cinematic).
func begin_use(device_id: StringName, user_id: StringName) -> bool:
	if user_id == &"" or using_of(user_id) != &"" or not can_use(device_id, user_id):
		return false
	_user_of[device_id] = user_id
	use_started.emit(device_id, user_id)
	var def: ArenaDeviceDef = def_of(device_id)
	if def.kind == ArenaDeviceDef.Kind.MOUNTED_WEAPON:
		_progress[device_id] = 1.0
	elif def.hold_time <= EPSILON:
		_complete(device_id)
	return true


# Adds hold time to a running use (the user's scaled dt). Completes it when
# full. False when nothing was advanced.
func advance(device_id: StringName, dt: float) -> bool:
	var def: ArenaDeviceDef = def_of(device_id)
	if def == null or user_of(device_id) == &"" or def.kind == ArenaDeviceDef.Kind.MOUNTED_WEAPON:
		return false
	var p: float = progress(device_id) + dt / maxf(def.hold_time, EPSILON)
	_progress[device_id] = minf(p, 1.0)
	if p >= 1.0 - EPSILON:
		_complete(device_id)
	return true


# Ends every use (the fight is over, or an arena swap starts). Nothing is in
# reach until the next step() either, so a climb grab is not held back by a
# device the user has left behind.
func end_all_uses() -> void:
	for key: Variant in _user_of.keys():
		_end_use(StringName(key), EndReason.INTERRUPTED)
	for key: Variant in _users.keys():
		var intent: DeviceIntent = _users[key]
		intent.in_reach = &""
	weapons.clear_shots()


# Ends a use from outside (a boss's contest, a cinematic, a script). An
# interruptible device loses its progress; one that is not keeps it.
func interrupt(device_id: StringName) -> bool:
	if user_of(device_id) == &"":
		return false
	_end_use(device_id, EndReason.INTERRUPTED)
	return true


func _complete(device_id: StringName) -> void:
	var to: StringName = next_state(device_id)
	var user: StringName = user_of(device_id)
	_user_of.erase(device_id)
	_progress[device_id] = 0.0
	if to != &"":
		set_state(device_id, to)
	_release_intent(user)
	use_ended.emit(device_id, user, EndReason.COMPLETED)


func _end_use(device_id: StringName, why: EndReason) -> void:
	var user: StringName = user_of(device_id)
	_user_of.erase(device_id)
	var def: ArenaDeviceDef = def_of(device_id)
	if def != null and (def.interruptible or def.kind == ArenaDeviceDef.Kind.MOUNTED_WEAPON):
		_progress[device_id] = 0.0
	_release_intent(user)
	use_ended.emit(device_id, user, why)


# Tells the user's DeviceIntent at once that its use is over. A use can end
# outside step() (an arena swap, the end of the fight, a restore), and while
# the encounter is in transit nothing steps the devices: a stale `using` would
# keep the brain standing at the device.
func _release_intent(user_id: StringName) -> void:
	var intent: DeviceIntent = _users.get(user_id, null)
	if intent != null:
		intent.using = &""
		intent.progress = 0.0


# --- Step --------------------------------------------------------------------------

# Call after every CombatSimulation.step(), with the same fixed dt. Applies the
# users' attacks to devices, then answers every user's DeviceIntent: starts,
# holds and ends uses.
func step(sim: CombatSimulation) -> void:
	_resolve_hits(sim)
	_step_weapons(sim)
	for key: Variant in _users.keys():
		var user_id: StringName = StringName(key)
		var intent: DeviceIntent = _users[key]
		var f: SimFighter = sim.get_fighter(user_id) if sim != null else null
		_step_user(user_id, intent, f, sim)
		intent.clear_requests()


# Shots in the air and reloads; the mounted users' aim and fire follow in
# _step_user.
func _step_weapons(sim: CombatSimulation) -> void:
	weapons.begin_step()
	if sim == null:
		return
	for key: Variant in _ammo.keys():
		var id: StringName = StringName(key)
		if ammo(id) > 0:
			continue
		var weapon: MountedWeaponDef = def_of(id).weapon
		# Emptied by a script: the reload still starts.
		if not weapons.is_reloading(id):
			weapons.start_reload(id, weapon.reload_time, user_of(id))
		if weapons.step_reload(sim, id):
			_ammo[id] = weapon.ammo
	weapons.step_shots(sim)


func _work_weapon(sim: CombatSimulation, device_id: StringName, intent: DeviceIntent, f: SimFighter) -> void:
	var weapon: MountedWeaponDef = def_of(device_id).weapon
	if weapon == null or not weapons.has_mount(device_id):
		return
	weapons.turn(device_id, weapon, intent.aim, f.scaled_dt)
	if not intent.fire or ammo(device_id) <= 0:
		return
	if weapons.fire(sim, device_id, weapon, f) == null:
		return
	_ammo[device_id] = ammo(device_id) - 1
	if ammo(device_id) <= 0:
		if weapon.reload_time <= EPSILON:
			_ammo[device_id] = weapon.ammo
		else:
			weapons.start_reload(device_id, weapon.reload_time, f.id)


# Live attack volumes against the devices that take hits, with the same sweeps,
# substeps, hit history, line of sight and cover as hits on fighters. Users hit
# every such device; other fighters only a standing breakable cover.
func _resolve_hits(sim: CombatSimulation) -> void:
	if sim == null or (_volumes.is_empty() and _cover.is_empty()):
		return
	for f: SimFighter in sim.fighters:
		# A frozen fighter did not advance (see CombatSimulation).
		if f.scaled_dt <= 0.0 or f.combatant.is_dead():
			continue
		var by_user: bool = _users.has(f.id)
		_resolve_executor_hits(sim, f, f.combatant.executor, by_user)
		for key: Variant in f.combatant.arm_executors.keys():
			var arm: ActionExecutor = f.combatant.arm_executors[key]
			_resolve_executor_hits(sim, f, arm, by_user)


func _resolve_executor_hits(sim: CombatSimulation, f: SimFighter, ex: ActionExecutor, by_user: bool) -> void:
	if not ex.is_running() or ex.live_hit_groups().is_empty():
		return
	var posts: Array[HurtTarget] = []
	# Covers are kept apart: their own body would stop the line-of-sight ray.
	var walls: Array[HurtTarget] = []
	for id: StringName in ids():
		if not takes_hits(id):
			continue
		var cover: bool = def_of(id).kind == ArenaDeviceDef.Kind.COVER
		# is_blocking() is only true of covers.
		if not by_user and not is_blocking(id):
			continue
		var capsules: Array[WorldCapsule] = []
		if cover:
			if _cover.has(id):
				capsules.assign(_cover[id])
		elif _volumes.has(id):
			capsules.append(_volumes[id])
		if capsules.is_empty():
			continue
		var target: HurtTarget = _hit_target(id, capsules)
		if cover:
			walls.append(target)
		else:
			posts.append(target)
	var contacts: Array[HitContact] = []
	if not posts.is_empty():
		contacts.append_array(HitDetector.detect(f.id, f.team, ex, f.xform_prev, f.xform, posts, f.socket_lookup, sim.los_check, cover_clear))
	if not walls.is_empty():
		contacts.append_array(HitDetector.detect(f.id, f.team, ex, f.xform_prev, f.xform, walls, f.socket_lookup, Callable(), cover_clear))
	var action: ActionDefinition = ex.action
	var payload: HitPayload = action.payload if action.payload != null else HitPayload.new()
	for contact: HitContact in contacts:
		var id: StringName = StringName(String(contact.target_id).trim_prefix(HIT_PREFIX))
		var amount: float = payload.hp_damage * f.combatant.damage_scale
		hit_landed.emit(id, f.id, amount, contact.point)
		notify_hit(id, amount)


func _hit_target(device_id: StringName, capsules: Array[WorldCapsule]) -> HurtTarget:
	var target: HurtTarget = HurtTarget.new(StringName(HIT_PREFIX + String(device_id)), HIT_TEAM)
	var middle: Vector3 = Vector3.ZERO
	for capsule: WorldCapsule in capsules:
		middle += (capsule.a + capsule.b) * 0.5
	target.position = middle / float(capsules.size())
	target.capsules = capsules
	return target


func _step_user(user_id: StringName, intent: DeviceIntent, f: SimFighter, sim: CombatSimulation) -> void:
	var device: StringName = using_of(user_id)
	if f == null:
		if device != &"":
			_end_use(device, EndReason.REMOVED)
		_answer(intent, user_id)
		return
	var c: Combatant = f.combatant
	if device != &"":
		var def: ArenaDeviceDef = def_of(device)
		var blocked: bool = c.is_stunned() or c.in_cinematic
		var mounted: bool = def.kind == ArenaDeviceDef.Kind.MOUNTED_WEAPON
		# A weapon is left by a second press; anything else by letting go.
		var left: bool = intent.press if mounted else not intent.hold
		if c.is_dead():
			_end_use(device, EndReason.DIED)
		elif blocked and (def.interruptible or mounted):
			_end_use(device, EndReason.INTERRUPTED)
		elif not _within_reach(device, f.position()):
			_end_use(device, EndReason.OUT_OF_REACH)
		elif left:
			_end_use(device, EndReason.RELEASED)
		elif mounted:
			_work_weapon(sim, device, intent, f)
		elif not blocked:
			advance(device, f.scaled_dt)
	elif intent.press and not c.is_dead() and not c.is_stunned() and not c.in_cinematic and not f.climbing:
		var target: StringName = usable_in_reach(user_id, f.position())
		if target != &"":
			begin_use(target, user_id)
	_answer(intent, user_id, f)


func _answer(intent: DeviceIntent, user_id: StringName, f: SimFighter = null) -> void:
	intent.using = using_of(user_id)
	intent.progress = progress(intent.using) if intent.using != &"" else 0.0
	var can_reach: bool = f != null and not f.climbing and not f.combatant.is_dead()
	intent.in_reach = usable_in_reach(user_id, f.position()) if can_reach and intent.using == &"" else &""


func _within_reach(device_id: StringName, at: Vector3) -> bool:
	if not positions.has(device_id):
		return true
	var p: Vector3 = positions[device_id]
	var r: float = reach.get(device_id, DEFAULT_REACH)
	# A little slack, so a shove at the edge does not end a hold.
	return p.distance_to(at) <= r + 0.5


# --- Snapshot ----------------------------------------------------------------------

# JSON-safe. States are not included (the encounter saves them).
func save_state() -> Dictionary:
	var per: Dictionary = {}
	for id: StringName in ids():
		per[String(id)] = {
			"revealed": is_revealed(id),
			"hp": hp(id),
			"progress": progress(id),
			# A float, as JSON gives it back (load_state converts it with int()).
			"ammo": float(ammo(id)),
			"reload": weapons.reload_left(id),
		}
	var item_keys: Array = []
	for k: Variant in items.keys():
		item_keys.append(str(k))
	var flag_keys: Array = []
	for k: Variant in flags.keys():
		flag_keys.append(str(k))
	var flipped_keys: Array = []
	for k: Variant in _flipped.keys():
		flipped_keys.append(str(k))
	return {"devices": per, "items": item_keys, "flags": flag_keys, "flipped": flipped_keys}


# Puts saved values back without firing effects or reveals. Uses in progress
# end (a restored fight starts from neutral).
func load_state(data: Dictionary) -> void:
	for key: Variant in _user_of.keys():
		_release_intent(StringName(str(_user_of[key])))
	_user_of.clear()
	weapons.reset()
	var per: Dictionary = data.get("devices", {})
	for key: Variant in per.keys():
		var id: StringName = StringName(str(key))
		if not _defs.has(id):
			continue
		var entry: Dictionary = per[key]
		var shown: bool = entry.get("revealed", is_revealed(id))
		if shown:
			_revealed[id] = true
		else:
			_revealed.erase(id)
		var saved_hp: float = entry.get("hp", hp(id))
		_hp[id] = saved_hp
		var saved_progress: float = entry.get("progress", 0.0)
		_progress[id] = clampf(saved_progress, 0.0, 1.0)
		if _ammo.has(id):
			_ammo[id] = int(entry.get("ammo", ammo(id)))
			var reload: float = entry.get("reload", 0.0)
			if reload > 0.0 and ammo(id) <= 0:
				# The fight's user (the player) loads it.
				var loader: StringName = StringName(str(_users.keys()[0])) if not _users.is_empty() else &""
				weapons.start_reload(id, reload, loader)
	var saved_items: Array = data.get("items", [])
	items.clear()
	for k: Variant in saved_items:
		items[StringName(str(k))] = true
	var saved_flags: Array = data.get("flags", [])
	flags.clear()
	for k: Variant in saved_flags:
		flags[StringName(str(k))] = true
	var saved_flipped: Array = data.get("flipped", [])
	_flipped.clear()
	for k: Variant in saved_flipped:
		_flipped[StringName(str(k))] = true
