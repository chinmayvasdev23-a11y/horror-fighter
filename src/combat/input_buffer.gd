class_name InputBuffer
extends RefCounted
# Single-slot priority input buffer (D-06, A3 §3).
# A newer command replaces the stored one only when its priority is equal or
# higher. Lifetimes: attacks 200 ms, deflect 100 ms, everything else 167 ms.
# The buffer ages on the owner's scaled clock, so inputs survive hit-stop.
# Flushed on hitstun, guard break, stagger and perfect-dodge slow motion;
# while stunned, inputs are accepted only in the last 150 ms of the stun.

enum Command { NONE, LIGHT, HEAVY, SPECIAL, DODGE, JUMP, DEFLECT, HEAL }

var config: InputConfig

var _command: Command = Command.NONE
var _age: float = 0.0
var _lifetime: float = 0.0
var _data: Dictionary = {}
var _stun_remaining: float = 0.0


func _init(cfg: InputConfig = null) -> void:
	config = cfg if cfg != null else InputConfig.new()


func priority_of(command: Command) -> int:
	match command:
		Command.DEFLECT:
			return config.priority_deflect
		Command.DODGE:
			return config.priority_dodge
		Command.JUMP:
			return config.priority_jump
		Command.SPECIAL:
			return config.priority_special
		Command.HEAVY:
			return config.priority_heavy
		Command.HEAL:
			return config.priority_heal
		Command.LIGHT:
			return config.priority_light
	return 0


func lifetime_of(command: Command) -> float:
	match command:
		Command.LIGHT, Command.HEAVY:
			return config.attack_lifetime
		Command.DEFLECT:
			return config.deflect_lifetime
	return config.default_lifetime


func push(command: Command, data: Dictionary = {}) -> bool:
	if command == Command.NONE:
		return false
	if _stun_remaining > config.stun_accept_window:
		return false
	if _command != Command.NONE and priority_of(command) < priority_of(_command):
		return false
	_command = command
	_age = 0.0
	_lifetime = lifetime_of(command)
	_data = data
	return true


func tick(dt: float) -> void:
	if _stun_remaining > 0.0:
		_stun_remaining = maxf(0.0, _stun_remaining - dt)
	if _command == Command.NONE:
		return
	_age += dt
	if _age > _lifetime + 0.000001:
		clear()


func peek() -> Command:
	return _command


func peek_data() -> Dictionary:
	return _data


func age() -> float:
	return _age


func has_command() -> bool:
	return _command != Command.NONE


func consume() -> Command:
	var c: Command = _command
	clear()
	return c


func clear() -> void:
	_command = Command.NONE
	_age = 0.0
	_lifetime = 0.0
	_data = {}


func flush() -> void:
	clear()


func begin_stun(duration: float) -> void:
	clear()
	_stun_remaining = maxf(duration, 0.0)


func end_stun() -> void:
	_stun_remaining = 0.0


func is_stun_gated() -> bool:
	return _stun_remaining > config.stun_accept_window
