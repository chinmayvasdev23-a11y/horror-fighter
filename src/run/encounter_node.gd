class_name EncounterNode
extends Node
# The scene wrapper of an Encounter (S3.8): steps it after the CombatWorld in
# the same physics tick and puts its news on EventBus. Bind before
# Encounter.start() so nothing is missed.

# CombatWorld steps at priority 0; the encounter judges what it left.
const STEP_PRIORITY: int = 100

var encounter: Encounter = null
var world: CombatWorld = null

var _announced: bool = false


func _init() -> void:
	process_physics_priority = STEP_PRIORITY


func bind(fight: Encounter, combat_world: CombatWorld) -> void:
	encounter = fight
	world = combat_world
	_announced = false
	encounter.intro_started.connect(_on_intro_started)
	encounter.fight_started.connect(_announce)
	encounter.phase_changed.connect(_on_phase_changed)
	encounter.actor_downed.connect(_on_actor_downed)
	encounter.ended.connect(_on_ended)
	encounter.arena_swap_started.connect(_on_arena_swap_started)
	# A mounted weapon's hits go out like the combat step's own (S3.15d).
	encounter.devices.weapons.shot_hit.connect(world.report_hit)


func _physics_process(delta: float) -> void:
	if encounter == null or world == null or world.paused:
		return
	encounter.step(delta)


func _on_intro_started(_actor_key: StringName, _sequence: CinematicSequence) -> void:
	_announce()


# Once, at the intro or, without one, at the fight's start.
func _announce() -> void:
	if _announced:
		return
	_announced = true
	var boss_id: StringName = encounter.main_boss_id()
	EventBus.encounter_started.emit(boss_id)
	EventBus.post(&"encounter_started", {"encounter": encounter.definition.encounter_id, "boss": boss_id, "attempt": encounter.attempt})


func _on_phase_changed(_actor_key: StringName, boss_id: StringName, phase_index: int) -> void:
	EventBus.boss_phase_changed.emit(boss_id, phase_index)
	EventBus.post(&"boss_phase", {"boss": boss_id, "phase": phase_index})


func _on_arena_swap_started(_from_index: int, to_index: int, streamed: ArenaSwapSpec) -> void:
	var boss_id: StringName = encounter.main_boss_id()
	EventBus.post(&"arena_swap", {"boss": boss_id, "phase": to_index, "streamed": streamed != null})


func _on_actor_downed(actor_key: StringName) -> void:
	var boss: BossDefinition = encounter.boss_of(actor_key)
	EventBus.post(&"boss_actor_downed", {"actor": actor_key, "boss": boss.boss_id if boss != null else &""})


func _on_ended(result: StringName) -> void:
	var boss_id: StringName = encounter.main_boss_id()
	EventBus.encounter_ended.emit(boss_id, result)
	EventBus.post(&"encounter_ended", {"encounter": encounter.definition.encounter_id, "boss": boss_id, "outcome": result, "seconds": encounter.fight_seconds})
