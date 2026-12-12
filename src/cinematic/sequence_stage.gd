class_name SequenceStage
extends RefCounted
# What a running sequence acts on (S3.6, technical design §11.3). The
# Sequencer decides timing and order; the stage carries the steps out on real
# actors, cameras, prompts and services. Names are resolved here, so the same
# sequence works in any arena: specials use the combat anchor.
#
# This base class does nothing, so a sequence can run headless. The combat
# stage for specials (S3.7) and the story stage (P5) override what they use.
# Methods are called on the sequencer's tick, never from a timer of their own.


# Once, before the first step.
func begin(_sequence: CinematicSequence) -> void:
	pass


# Once, when the sequence completes or aborts; `reason` is
# Sequencer.COMPLETED or the abort reason. Restore the camera and collision
# here. Time-scale requests and the prompt are already released.
func finish(_reason: StringName) -> void:
	pass


func actor_transform(_actor: StringName) -> Transform3D:
	return Transform3D.IDENTITY


func anchor(_anchor_name: StringName) -> Transform3D:
	return Transform3D.IDENTITY


func place_actor(_actor: StringName, _xform: Transform3D) -> void:
	pass


# Starts the clip and returns its length in seconds (at speed 1).
func play_animation(_actor: StringName, _clip: StringName, _speed: float) -> float:
	return 0.0


func camera_shot(_step: CameraShotStep) -> void:
	pass


func show_prompt(_action: StringName, _seconds: float, _caption_key: String) -> void:
	pass


func hide_prompt() -> void:
	pass


# Through TimeService (D-03).
func set_time_scale(_request_id: StringName, _scale: float) -> void:
	pass


func clear_time_scale(_request_id: StringName) -> void:
	pass


# Applies `amount` HP plus `max_hp_share` of the target's maximum HP (brace
# already applied). Returns true when the target died from it.
func apply_damage(_source: StringName, _target: StringName, _amount: float, _max_hp_share: float) -> bool:
	return false


func set_device_state(_device_id: StringName, _state: StringName) -> void:
	pass


# Starts the track and returns its length in seconds.
func play_motion_track(_actor: StringName, _track_id: StringName) -> float:
	return 0.0


func attach_climber(_actor: StringName, _carrier: StringName, _zone_id: StringName) -> void:
	pass


func detach_climber(_actor: StringName) -> void:
	pass


# --- Story steps (S5.5). The story stage (S5.10) and the presenters
# (S5.6, S5.7) override what they show; headless, none of it does anything.

func camera_shake(_strength: float, _duration: float) -> void:
	pass


func show_panel(_page_id: StringName, _panel_id: StringName, _transition: StringName) -> void:
	pass


# `voice_cue` may be empty.
func show_line(_speaker_key: String, _text_key: String, _voice_cue: StringName) -> void:
	pass


func hide_line() -> void:
	pass


# Shows the "press to continue" hint while a wait for input is open.
func show_input_hint(_action: StringName) -> void:
	pass


func hide_input_hint() -> void:
	pass


# The presenter answers with Sequencer.choose(index).
func show_choice(_choice_id: StringName, _prompt_key: String, _options: Array[ChoiceOption], _default_index: int, _seconds: float) -> void:
	pass


func hide_choice() -> void:
	pass


# The choice is made; the story stage posts EventBus.choice_made.
func record_choice(_choice_id: StringName, _option_id: StringName) -> void:
	pass


func set_flag(_flag: StringName, _value: bool, _persistent: bool) -> void:
	pass


func get_flag(_flag: StringName) -> bool:
	return false


# The story stage posts EventBus.game_event.
func emit_game_event(_event_name: StringName, _data: Dictionary) -> void:
	pass


func play_audio(_cue_id: StringName, _bus: StringName) -> void:
	pass


func set_music(_music_state: StringName, _fade_time: float) -> void:
	pass


func set_presentation(_mode_id: StringName, _enabled: bool, _fade_time: float) -> void:
	pass


# --- First-person path scenes (S5.7). RailStage overrides them.

# Starts walking the camera to a mark on its path and returns the seconds the
# walk takes. `speed` 0 means the scene's own speed.
func travel_to(_mark: StringName, _speed: float) -> float:
	return 0.0


# The travel step to `mark` has ended, on arrival or by a skip: be there.
func end_travel(_mark: StringName) -> void:
	pass
