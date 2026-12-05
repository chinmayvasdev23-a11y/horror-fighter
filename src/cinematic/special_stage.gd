class_name SpecialStage
extends SequenceStage
# The combat stage a special's sequence runs on (S3.7, technical design §5).
# It acts on the two locked fighters of the simulation; names resolve as
# `attacker`, `victim` or a fighter id, and every anchor is the combat anchor
# (the attacker's transform at the confirm), so one sequence works anywhere;
# a lock-point special also names LOCK_POINT (S3.7c).
#
# Damage: a DamageStep's `amount` is HP, and its `max_hp_share` is its part of
# the special's climax, not of the target's max HP: the stage multiplies it by
# `climax_hp` (the special's share of the target's max HP times
# 1 - confirm_split, D-09). A sequence whose damage steps add up to 1.0 deals
# the whole climax, and the same sequence follows the low-HP share.
#
# Presentation (camera shots, clips, prompts, time scale) is only reported
# through signals; the scene layer listens (the camera and the pair
# coordinator come with S3.7b). Clip lengths come from `clip_length`
# (Callable(actor: StringName, clip: StringName) -> float), 0 without one.

signal camera_shot_requested(step: CameraShotStep)
signal animation_requested(actor: StringName, clip: StringName, speed: float)
signal prompt_shown(action: StringName, seconds: float, caption_key: String)
signal prompt_hidden
signal time_scale_requested(request_id: StringName, scale: float)
signal time_scale_cleared(request_id: StringName)
signal damage_dealt(target: StringName, hp: float, killed: bool)

const ATTACKER: StringName = &"attacker"
const VICTIM: StringName = &"victim"
# The anchor at the victim's lock point (a lock-point special, S3.7c): the
# combat anchor's orientation at the lock point's position.
const LOCK_POINT: StringName = &"lock_point"

var attacker: SimFighter
var victim: SimFighter
var combat_anchor: Transform3D = Transform3D.IDENTITY
var climax_hp: float = 0.0
var clip_length: Callable = Callable()
# The action of the prompt on screen, empty when none (bots and tests read it).
var open_prompt: StringName = &""
# A lock-point special (S3.7c): the victim's socket and where it was at the
# confirm. The pair coordinator aims contacts at the socket.
var lock_point_socket: StringName = &""
var lock_point: Vector3 = Vector3.ZERO

# Fighters the sequence may not move: a victim locked by a lock point (a
# colossus) and an attacker on a climb zone (the climb places it).
var _fixed: Array[StringName] = []


func _init(attacking: SimFighter = null, defending: SimFighter = null, anchor_xform: Transform3D = Transform3D.IDENTITY, climax: float = 0.0) -> void:
	attacker = attacking
	victim = defending
	combat_anchor = anchor_xform
	climax_hp = climax


func fighter(actor: StringName) -> SimFighter:
	if actor == ATTACKER or (attacker != null and actor == attacker.id):
		return attacker
	if actor == VICTIM or (victim != null and actor == victim.id):
		return victim
	return null


func actor_transform(actor: StringName) -> Transform3D:
	var f: SimFighter = fighter(actor)
	return f.xform if f != null else Transform3D.IDENTITY


func anchor(anchor_name: StringName) -> Transform3D:
	if anchor_name == LOCK_POINT and lock_point_socket != &"":
		return Transform3D(combat_anchor.basis, lock_point)
	return combat_anchor


func fix(fighter_id: StringName) -> void:
	if not _fixed.has(fighter_id):
		_fixed.append(fighter_id)


func is_fixed(fighter_id: StringName) -> bool:
	return _fixed.has(fighter_id)


func place_actor(actor: StringName, xform: Transform3D) -> void:
	var f: SimFighter = fighter(actor)
	if f == null or is_fixed(f.id):
		return
	f.xform = xform
	f.velocity = Vector3.ZERO
	f.knockback_velocity = Vector3.ZERO


func play_animation(actor: StringName, clip: StringName, speed: float) -> float:
	animation_requested.emit(actor, clip, speed)
	if clip_length.is_valid():
		var length: float = clip_length.call(actor, clip)
		return length
	return 0.0


func camera_shot(step: CameraShotStep) -> void:
	camera_shot_requested.emit(step)


func show_prompt(action: StringName, seconds: float, caption_key: String) -> void:
	open_prompt = action
	prompt_shown.emit(action, seconds, caption_key)


func hide_prompt() -> void:
	open_prompt = &""
	prompt_hidden.emit()


func set_time_scale(request_id: StringName, scale: float) -> void:
	time_scale_requested.emit(request_id, scale)


func clear_time_scale(request_id: StringName) -> void:
	time_scale_cleared.emit(request_id)


func apply_damage(_source: StringName, target: StringName, amount: float, max_hp_share: float) -> bool:
	var f: SimFighter = fighter(target)
	if f == null or f.combatant.is_dead():
		return false
	var hp: float = amount + max_hp_share * climax_hp
	f.combatant.health.damage(hp)
	var killed: bool = f.combatant.is_dead()
	damage_dealt.emit(target, hp, killed)
	return killed
