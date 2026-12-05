class_name EncounterSnapshot
extends RefCounted
# What a fight looks like at one moment (S3.8, D-18, technical design §6.3):
# for phase checkpoints, retries and resuming. It holds the run numbers the
# encounter seed comes from, the player, every actor (spawned or not) with its
# part pools, and every device state. Transient things (the running action,
# hit-stop, stun, cooldowns, goals) are not kept: a restored fight starts from
# neutral. to_dict() is JSON-safe; from_dict() converts JSON's floats back.

const VERSION: int = 1

var encounter_id: StringName = &""
var run_seed: int = 0
var attempt: int = 0
var boss_index: int = 0
var fight_seconds: float = 0.0
# fighter_state() of the player.
var player: Dictionary = {}
# One entry per EncounterActorDef: {"key": String, "spawned": bool} and, when
# spawned, fighter_state() plus "phase" and "enrage_forced".
var actors: Array[Dictionary] = []
# device_id (String) -> state (String).
var devices: Dictionary = {}
# ArenaDevices.save_state(): reveals, breakable HP, kept hold progress, ammo,
# items and flags (S3.15). Missing in older snapshots, which load with {}.
var device_extra: Dictionary = {}


func actor_entry(key: StringName) -> Dictionary:
	for entry: Dictionary in actors:
		if String(entry["key"]) == String(key):
			return entry
	return {}


static func fighter_state(f: SimFighter) -> Dictionary:
	var c: Combatant = f.combatant
	var staleness: Dictionary = {}
	for category: Variant in c.meter.staleness.keys():
		staleness[str(category)] = c.meter.staleness[category]
	var history: Array = []
	history.append_array(c.meter.history)
	var parts: Dictionary = {}
	for id: StringName in c.parts.ids():
		parts[String(id)] = {"hp": c.parts.hp(id), "broken": c.parts.is_broken(id)}
	var at: Vector3 = f.position()
	var facing: Vector3 = f.forward()
	return {
		"hp": c.health.hp,
		"stamina": c.stamina.value,
		"posture": c.posture.value,
		"meter": c.meter.value,
		"staleness": staleness,
		"history": history,
		"heals": c.heal_charges,
		"position": [at.x, at.y, at.z],
		"facing": [facing.x, facing.z],
		"parts": parts,
	}


# Writes a fighter_state() back. Maximums are left as they are (the new fight
# has applied its own scaling); no death or break signal fires.
static func apply_fighter_state(f: SimFighter, state: Dictionary) -> void:
	var c: Combatant = f.combatant
	var hp: float = state.get("hp", c.health.max_hp)
	c.health.hp = clampf(hp, 0.0, c.health.max_hp)
	c.health.regain = 0.0
	var stamina: float = state.get("stamina", c.stamina.max_value)
	c.stamina.value = clampf(stamina, 0.0, c.stamina.max_value)
	var posture: float = state.get("posture", 0.0)
	c.posture.reset()
	c.posture.value = maxf(posture, 0.0)
	var meter: float = state.get("meter", 0.0)
	c.meter.reset()
	c.meter.value = clampf(meter, 0.0, c.meter.config.overcharge_cap)
	var staleness: Dictionary = state.get("staleness", {})
	for key: Variant in staleness.keys():
		var category: int = str(key).to_int()
		if c.meter.staleness.has(category):
			var amount: float = staleness[key]
			c.meter.staleness[category] = amount
	var history: Array = state.get("history", [])
	for entry: Variant in history:
		var category: int = int(entry)
		c.meter.history.append(category)
	var heals: float = state.get("heals", c.heal_charges)
	c.heal_charges = int(heals)
	var at: Array = state.get("position", [])
	if at.size() == 3:
		var x: float = at[0]
		var y: float = at[1]
		var z: float = at[2]
		f.set_position(Vector3(x, y, z))
	var facing: Array = state.get("facing", [])
	if facing.size() == 2:
		var fx: float = facing[0]
		var fz: float = facing[1]
		f.face(Vector3(fx, 0.0, fz))
	f.xform_prev = f.xform
	var parts: Dictionary = state.get("parts", {})
	for key: Variant in parts.keys():
		var part: Dictionary = parts[key]
		var part_hp: float = part.get("hp", 0.0)
		var broken: bool = part.get("broken", false)
		c.parts.restore(StringName(str(key)), part_hp, broken)


func to_dict() -> Dictionary:
	return {
		"version": VERSION,
		"encounter_id": String(encounter_id),
		# As text: JSON numbers are floats and would round a large seed.
		"run_seed": str(run_seed),
		"attempt": attempt,
		"boss_index": boss_index,
		"fight_seconds": fight_seconds,
		"player": player.duplicate(true),
		"actors": actors.duplicate(true),
		"devices": devices.duplicate(true),
		"device_extra": device_extra.duplicate(true),
	}


# Null when the data is not a snapshot of this version.
static func from_dict(data: Dictionary) -> EncounterSnapshot:
	if int(data.get("version", 0)) != VERSION:
		return null
	var s: EncounterSnapshot = EncounterSnapshot.new()
	s.encounter_id = StringName(str(data.get("encounter_id", "")))
	s.run_seed = str(data.get("run_seed", "0")).to_int()
	s.attempt = int(data.get("attempt", 0))
	s.boss_index = int(data.get("boss_index", 0))
	s.fight_seconds = data.get("fight_seconds", 0.0)
	var saved_player: Dictionary = data.get("player", {})
	s.player = _with_whole_numbers(saved_player)
	var saved_actors: Array = data.get("actors", [])
	for entry: Variant in saved_actors:
		var actor: Dictionary = entry
		s.actors.append(_with_whole_numbers(actor))
	var saved_devices: Dictionary = data.get("devices", {})
	s.devices = saved_devices.duplicate(true)
	var saved_extra: Dictionary = data.get("device_extra", {})
	s.device_extra = saved_extra.duplicate(true)
	return s


# A copy of a fighter entry with the counts that are integers made so again.
static func _with_whole_numbers(entry: Dictionary) -> Dictionary:
	var out: Dictionary = entry.duplicate(true)
	for key: String in ["heals", "phase"]:
		if out.has(key):
			out[key] = int(out[key])
	if out.has("history"):
		var history: Array = out["history"]
		for i: int in history.size():
			history[i] = int(history[i])
	return out
