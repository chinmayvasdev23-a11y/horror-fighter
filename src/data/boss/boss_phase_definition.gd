class_name BossPhaseDefinition
extends Resource
# One phase of a boss (A3's BossPhaseDefinition). Phases begin when boss HP
# falls to entry_hp_pct and never interrupt a running cinematic.

@export var phase_index: int = 0
@export_range(0.0, 1.0, 0.01) var entry_hp_pct: float = 1.0
@export var min_run_tier: int = 0
@export var posture_max_mult: float = 1.0
@export var posture_regen_mult: float = 1.0
@export var transition_poise_immune: bool = true
@export var transition_sequence: CinematicSequence
@export var enrage: EnrageConfig
@export var arena_transition: ArenaSwapSpec
@export var distortion_profile_id: StringName = &""
@export var music_state: StringName = &""
@export var idle_gap_min: float = 0.4
@export var idle_gap_max: float = 1.2
@export var reaction_policy: ReactionConfig
@export var move_pool: Array[BossMoveEntry] = []


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, not move_pool.is_empty(), "move_pool is empty")
	DataValidation.check(errors, idle_gap_max >= idle_gap_min, "idle_gap_max is below idle_gap_min")
	for i: int in move_pool.size():
		if move_pool[i] == null:
			errors.append("move %d is empty" % i)
		else:
			DataValidation.merge(errors, "move %d" % i, move_pool[i].validate())
	if arena_transition != null:
		DataValidation.merge(errors, "arena_transition", arena_transition.validate())
	if transition_sequence != null:
		DataValidation.merge(errors, "transition_sequence", transition_sequence.validate())
	return errors
