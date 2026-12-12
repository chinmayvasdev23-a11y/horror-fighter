extends Node
# Autoload "EventBus": cross-system events (technical design §3.3).
# Simulation code emits; presentation, story and meta systems listen.
# Every system also posts game_event() for anything an achievement or
# telemetry might count, so new achievements need no new signals.
@warning_ignore_start("unused_signal")

# Combat
signal action_started(actor_id: StringName, action_id: StringName)
signal action_ended(actor_id: StringName, action_id: StringName, reason: StringName)
signal hit_resolved(result: HitResult)
signal posture_broken(actor_id: StringName)
signal special_confirmed(attacker_id: StringName, special_id: StringName)
signal special_finished(attacker_id: StringName, special_id: StringName, reason: StringName)
signal actor_died(actor_id: StringName)
signal telegraph_started(actor_id: StringName, cue: Dictionary)
# The telegraph of actor_id's action closed: its first active frame came, or the
# action ended or was replaced first (S4.F1).
signal telegraph_ended(actor_id: StringName)
signal part_broken(actor_id: StringName, part_id: StringName)

# Encounter
signal encounter_started(boss_id: StringName)
signal boss_phase_changed(boss_id: StringName, phase_index: int)
signal encounter_ended(boss_id: StringName, outcome: StringName)
# A device effect asks the story layer to play a sequence (S3.15b).
signal device_sequence_requested(device_id: StringName, sequence: CinematicSequence)

# Run
signal run_started(playthrough: int, length: int)
signal boss_defeated(boss_id: StringName, order_index: int)
signal run_ended(outcome: StringName)

# Story
signal transition_started(from_id: StringName, to_id: StringName)
signal storylet_played(storylet_id: StringName)
signal choice_made(choice_id: StringName, option_id: StringName)

# Meta
signal achievement_unlocked(achievement_id: StringName)
signal collectible_found(collectible_id: StringName)
signal power_changed(rank: int)

# Feel
signal dread_changed(params: Dictionary)

# Generic event stream for achievements and telemetry.
signal game_event(event_name: StringName, data: Dictionary)


func post(event_name: StringName, data: Dictionary = {}) -> void:
	game_event.emit(event_name, data)
