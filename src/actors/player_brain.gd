class_name PlayerBrain
extends FighterBrain
# Turns player intents into actions (technical design §4.12, §7).
# Presses go into the input buffer; a buffered command starts when the
# fighter can act and the running action allows a cancel into it. Guard
# shares a button with deflect: a press deflects, holding past the deflect
# turns into a guard until release. Light attacks chain while the previous
# light is running or within combo_grace seconds after it.
# Each step it also publishes what the player is exposed by on the combatant
# (heal, cast, device, climb_rest) for the boss's fairness gates (S3.4).

var moveset: MovesetDefinition
var intent: PlayerIntent = PlayerIntent.new()
# Yaw of the camera in radians, for camera-relative movement.
var camera_yaw: float = 0.0
var has_lock: bool = false
var lock_point: Vector3 = Vector3.ZERO
# Set by the device system (S3.15) while the player works a device.
var using_device_id: StringName = &""
# True while the player rests on a climb zone (from `climb`, S3.13b).
var climb_resting: bool = false
# Shared with the ClimbCoordinator (S3.13b): this brain writes the grab
# (interact), jump and stick requests; the coordinator writes back whether the
# player is climbing or resting. While climbing, ground moves and walking stop.
var climb: ClimbIntent = ClimbIntent.new()
# Shared with the fight's ArenaDevices (S3.15): interact presses and holds go
# out, the device in reach and the one in use come back. A device in reach
# wins over a climb zone. While a device is in use the player stands still
# and starts no move; letting go of interact ends the use. On a mounted weapon
# (S3.15d) the sticks go out as aim and an attack as fire instead, and a second
# interact press leaves it.
var device: DeviceIntent = DeviceIntent.new()

var _dodge: ActionDefinition
var _deflect: ActionDefinition
var _guard: ActionDefinition
var _combo_index: int = -1
var _last_light_started: float = -999.0
var _last_light_length: float = 0.0
var _guard_latched: bool = false
var _started_action: bool = false
var _was_climbing: bool = false
var _was_using_device: bool = false


func _init(set_of_moves: MovesetDefinition = null, defense: DefenseConfig = null) -> void:
	moveset = set_of_moves if set_of_moves != null else MovesetDefinition.new()
	var d: DefenseConfig = defense if defense != null else DefenseConfig.new()
	_dodge = moveset.dodge if moveset.dodge != null else DefenseState.build_dodge_action(d)
	_deflect = moveset.deflect if moveset.deflect != null else DefenseState.build_deflect_action(d)
	_guard = moveset.guard if moveset.guard != null else DefenseState.build_guard_action()


func think(fighter: SimFighter, _sim: CombatSimulation, dt: float) -> void:
	var c: Combatant = fighter.combatant
	if c.is_dead():
		fighter.velocity = Vector3.ZERO
		intent.clear_presses()
		c.set_vulnerability(&"")
		using_device_id = &""
		device.press = false
		device.hold = false
		device.aim = Vector2.ZERO
		device.fire = false
		return
	_started_action = false
	if climb.climbing or _was_climbing:
		climb_resting = climb.climbing and climb.resting
	_was_climbing = climb.climbing
	if climb.climbing:
		_think_climbing(fighter, c)
		intent.clear_presses()
		return
	device.press = intent.is_pressed(InputActions.INTERACT)
	device.hold = intent.is_held(InputActions.INTERACT)
	# Like climb_resting: a value set by hand is kept while no device is used.
	if device.using != &"" or _was_using_device:
		using_device_id = device.using
	_was_using_device = device.using != &""
	climb.grab = device.press and device.in_reach == &"" and device.using == &""
	# For a mounted weapon; ArenaDevices ignores them on anything else.
	device.aim = (intent.move + intent.look).limit_length(1.0)
	device.fire = device.using != &"" and (intent.is_pressed(InputActions.ATTACK_LIGHT) or intent.is_pressed(InputActions.ATTACK_HEAVY))
	if device.using != &"":
		fighter.velocity = Vector3.ZERO
		_publish_vulnerability(c)
		intent.clear_presses()
		return
	_read_presses(c)
	_update_guard(c)
	_try_execute(fighter, c)
	_publish_vulnerability(c)
	_locomotion(fighter, c, dt)
	intent.clear_presses()


# On a climb zone the coordinator moves the body: the stick climbs, jump jumps
# or lets go, an attack stabs (moveset.climb_stab), and no ground move starts.
func _think_climbing(f: SimFighter, c: Combatant) -> void:
	climb.move = intent.move.limit_length(1.0)
	climb.jump = intent.is_pressed(InputActions.JUMP)
	_guard_latched = false
	f.velocity = Vector3.ZERO
	f.desired_facing = Vector3.ZERO
	var attack: bool = intent.is_pressed(InputActions.ATTACK_LIGHT) or intent.is_pressed(InputActions.ATTACK_HEAVY)
	if attack and moveset.climb_stab != null and c.can_act() and not c.executor.is_running():
		if c.start_action(moveset.climb_stab):
			_started_action = true
			f.action_direction = f.forward()
	_publish_vulnerability(c)


func move_world() -> Vector3:
	var m: Vector2 = intent.move.limit_length(1.0)
	return Basis(Vector3.UP, camera_yaw) * Vector3(m.x, 0.0, -m.y)


func combo_index() -> int:
	return _combo_index


func _read_presses(c: Combatant) -> void:
	if intent.is_pressed(InputActions.ATTACK_LIGHT):
		c.buffer.push(InputBuffer.Command.LIGHT)
	if intent.is_pressed(InputActions.ATTACK_HEAVY):
		c.buffer.push(InputBuffer.Command.HEAVY)
	if intent.is_pressed(InputActions.SPECIAL):
		c.buffer.push(InputBuffer.Command.SPECIAL)
	if intent.is_pressed(InputActions.HEAL):
		c.buffer.push(InputBuffer.Command.HEAL)
	if intent.is_pressed(InputActions.JUMP):
		c.buffer.push(InputBuffer.Command.JUMP)
	if intent.is_pressed(InputActions.DODGE):
		c.buffer.push(InputBuffer.Command.DODGE, {"direction": move_world()})
	if intent.is_pressed(InputActions.GUARD):
		c.buffer.push(InputBuffer.Command.DEFLECT)
		_guard_latched = true
	if not intent.is_held(InputActions.GUARD):
		_guard_latched = false


func _update_guard(c: Combatant) -> void:
	var ex: ActionExecutor = c.executor
	if ex.is_running() and ex.action == _guard and not intent.is_held(InputActions.GUARD):
		ex.stop(&"released")
	if not ex.is_running() and _guard_latched and c.can_act() and not c.buffer.has_command():
		c.start_action(_guard)


func _action_for(command: InputBuffer.Command, c: Combatant) -> ActionDefinition:
	match command:
		InputBuffer.Command.LIGHT:
			if moveset.light_chain.is_empty():
				return null
			return moveset.light_chain[_next_light_index(c)]
		InputBuffer.Command.HEAVY:
			return moveset.heavy
		InputBuffer.Command.SPECIAL:
			return moveset.special.opener if moveset.special != null else null
		InputBuffer.Command.HEAL:
			return moveset.heal
		InputBuffer.Command.JUMP:
			return moveset.jump
		InputBuffer.Command.DODGE:
			return _dodge
		InputBuffer.Command.DEFLECT:
			return _deflect
	return null


func _next_light_index(c: Combatant) -> int:
	var n: int = moveset.light_chain.size()
	var running: ActionDefinition = c.executor.action
	var chaining: bool = running != null and moveset.light_chain.has(running)
	if not chaining:
		chaining = c.local_time() - _last_light_started <= _last_light_length + moveset.combo_grace
	if chaining and _combo_index >= 0:
		return (_combo_index + 1) % n
	return 0


func _try_execute(f: SimFighter, c: Combatant) -> void:
	if not c.can_act() or not c.buffer.has_command():
		return
	var command: InputBuffer.Command = c.buffer.peek()
	var action: ActionDefinition = _action_for(command, c)
	if action == null:
		c.buffer.consume()
		return
	var ex: ActionExecutor = c.executor
	if ex.is_running() and not ex.can_cancel_into(action.tags):
		return
	if command == InputBuffer.Command.HEAL and c.heal_charges <= 0:
		c.buffer.consume()
		return
	var data: Dictionary = c.buffer.peek_data()
	var light_index: int = _next_light_index(c) if command == InputBuffer.Command.LIGHT else -1
	if not c.start_action(action):
		c.buffer.consume()
		return
	c.buffer.consume()
	_started_action = true
	if light_index >= 0:
		_combo_index = light_index
		_last_light_started = c.local_time()
		_last_light_length = action.total_duration
	_orient_for(f, command, data)


func _publish_vulnerability(c: Combatant) -> void:
	# A running heal or cast comes first, then a device, then resting on a
	# climb. A stunned or cinematic fighter is not doing any of them.
	var running: ActionDefinition = c.executor.action
	if not c.can_act():
		c.set_vulnerability(&"")
	elif running != null and running.has_tag("heal"):
		c.set_vulnerability(Combatant.VULNERABLE_HEAL, &"", _started_action)
	elif running != null and running.has_tag("cast"):
		c.set_vulnerability(Combatant.VULNERABLE_CAST, &"", _started_action)
	elif using_device_id != &"":
		c.set_vulnerability(Combatant.VULNERABLE_DEVICE, using_device_id)
	elif climb_resting:
		c.set_vulnerability(Combatant.VULNERABLE_CLIMB_REST)
	else:
		c.set_vulnerability(&"")


func _orient_for(f: SimFighter, command: InputBuffer.Command, data: Dictionary) -> void:
	var move: Vector3 = move_world()
	if command == InputBuffer.Command.DODGE:
		var dir: Vector3 = Vector3.ZERO
		var stored: Variant = data.get("direction", Vector3.ZERO)
		if stored is Vector3:
			dir = stored
		if dir.length_squared() < 0.01:
			dir = -f.forward()
		else:
			dir = dir.normalized()
		f.action_direction = dir
		if not has_lock:
			f.face(dir)
		return
	if has_lock:
		var to_lock: Vector3 = lock_point - f.position()
		to_lock.y = 0.0
		if to_lock.length_squared() > 0.0001:
			f.face(to_lock)
	elif move.length_squared() > 0.01:
		f.face(move)
	f.action_direction = f.forward()


func _locomotion(f: SimFighter, c: Combatant, dt: float) -> void:
	var lock_dir: Vector3 = Vector3.ZERO
	if has_lock:
		lock_dir = lock_point - f.position()
		lock_dir.y = 0.0
	if c.executor.is_running() or not c.can_act():
		f.velocity = Vector3.ZERO
		f.desired_facing = lock_dir
		return
	var dir: Vector3 = move_world()
	var amount: float = dir.length()
	if amount < 0.05:
		f.velocity = Vector3.ZERO
		f.desired_facing = lock_dir
		return
	var speed: float = moveset.run_speed * amount
	if intent.is_held(InputActions.SPRINT) and amount > 0.5 and c.stamina.value > 0.0:
		speed = moveset.sprint_speed
		c.stamina.drain(moveset.sprint_stamina_per_second * dt)
	f.velocity = dir.normalized() * speed
	f.desired_facing = lock_dir if has_lock else dir
