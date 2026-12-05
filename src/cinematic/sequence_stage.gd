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
