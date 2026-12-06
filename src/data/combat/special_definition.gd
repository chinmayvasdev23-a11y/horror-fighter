class_name SpecialDefinition
extends Resource
# A special move (D-09, technical design §5). The opener is an ordinary action;
# a clean hit locks both fighters into one of the sequences. Damage is a share
# of the target's max HP, split between the confirm impact and the climax.

enum Owner { PLAYER, BOSS }

const BYPASS_GIANT: int = 1
const BYPASS_AIRBORNE: int = 2
const BYPASS_WALL_PINNED: int = 4

@export var special_id: StringName = &""
@export var display_name_key: String = ""
@export var owner_kind: Owner = Owner.PLAYER
@export var opener: ActionDefinition
@export var meter_cost: float = 100.0

@export_group("Sequences")
@export var full_sequence: CinematicSequence
@export var snap_sequence: CinematicSequence
@export var finisher_sequence: CinematicSequence
@export var phase_sequences: Array[CinematicSequence] = []

@export_group("Damage")
@export_range(0.0, 1.0, 0.01) var damage_share: float = 0.22
@export_range(0.0, 1.0, 0.01) var low_hp_share: float = 0.30
@export_range(0.0, 1.0, 0.01) var low_hp_threshold: float = 0.30
@export_range(0.0, 1.0, 0.01) var confirm_split: float = 0.2
@export_range(0.0, 1.0, 0.01) var burst_share: float = 0.18
@export var prompts: Array[PromptWindow] = []

@export_group("Lock and clash")
@export var invuln_after: float = 0.3
@export var bystander_time_scale: float = 0.05
@export var clash_window: float = 0.067
@export var clash_duration: float = 1.1
@export_range(0.0, 1.0, 0.01) var clash_refund: float = 0.5
# Two openers clash only when their fighters are within this many metres of
# each other (the smaller range of the two specials). With several bosses
# (D-32) a far boss's opener must not clash with one aimed elsewhere (S3.7b).
@export var clash_range: float = 6.0
# A boss presses its clash answer this many seconds into the clash; the
# player must press before it to win. Negative: this boss never answers and
# the clash goes to the higher meter (S3.7b).
@export var clash_answer_time: float = 0.55

@export_group("Alignment")
@export var pair_offset: Vector3 = Vector3(0.0, 0.0, -1.6)
@export var clearance_radius: float = 1.2
@export_flags("Giant", "Airborne", "Wall pinned") var bypass_for: int = 7
# On a target this special would bypass as a giant, lock onto the target's
# lock point nearest the hit instead (a colossus's head or arm, S3.7c): the
# victim stays where it is and the attacker is placed so that the lock point
# sits at pair_offset in front of it (on its own floor; a climbing attacker is
# not moved). Without a lock point within lock_point_reach of the hit, the
# burst applies as before.
@export var lock_point_target: bool = false
@export var lock_point_reach: float = 3.0
# A climbing attacker lets go of the body at the exit (a leap-off ending);
# otherwise it stays on its zone (S3.7c).
@export var release_climb: bool = false


func share_for(attacker_hp_ratio: float) -> float:
	if attacker_hp_ratio < low_hp_threshold:
		return low_hp_share
	return damage_share


func sequence_for(first_in_phase: bool, lethal: bool, phase_index: int) -> CinematicSequence:
	if lethal and finisher_sequence != null:
		return finisher_sequence
	if first_in_phase or lethal:
		if phase_index >= 0 and phase_index < phase_sequences.size() and phase_sequences[phase_index] != null:
			return phase_sequences[phase_index]
		return full_sequence
	return snap_sequence if snap_sequence != null else full_sequence


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, special_id != &"", "special_id is empty")
	DataValidation.check(errors, opener != null, "opener is missing")
	if opener != null:
		DataValidation.merge(errors, "opener", opener.validate())
		DataValidation.check(errors, opener.has_active_windows(), "opener cannot hit (no active windows)")
	DataValidation.check(errors, full_sequence != null, "full_sequence is missing")
	if full_sequence != null:
		DataValidation.merge(errors, "full_sequence", full_sequence.validate())
	if snap_sequence != null:
		DataValidation.merge(errors, "snap_sequence", snap_sequence.validate())
	DataValidation.check(errors, low_hp_share >= damage_share, "low_hp_share is below damage_share")
	DataValidation.check(errors, clash_range > 0.0, "clash_range must be above 0")
	DataValidation.check(errors, clash_answer_time < clash_duration, "clash_answer_time must be shorter than clash_duration")
	DataValidation.check(errors, lock_point_reach > 0.0, "lock_point_reach must be above 0")
	for i: int in prompts.size():
		if prompts[i] == null:
			errors.append("prompt %d is empty" % i)
		else:
			DataValidation.merge(errors, "prompt %d" % i, prompts[i].validate())
	return errors
