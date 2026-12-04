class_name ScriptedBrain
extends FighterBrain
# A training dummy: walks into range, then cycles through its moves in order
# with a fixed gap. Deterministic, for the sandbox and for tests. The real
# boss brain (utility scoring, goals, branches) is build plan P3.

var moves: Array[ActionDefinition] = []
var gap: float = 1.2
var approach_distance: float = 2.4
var walk_speed: float = 2.0
var target_id: StringName = &""
var paused: bool = false

var _cooldown: float = 1.0
var _index: int = 0


func _init(move_list: Array[ActionDefinition] = [], first_delay: float = 1.0) -> void:
	moves = move_list
	_cooldown = first_delay


func think(fighter: SimFighter, sim: CombatSimulation, dt: float) -> void:
	var c: Combatant = fighter.combatant
	fighter.velocity = Vector3.ZERO
	var target: SimFighter = sim.get_fighter(target_id) if target_id != &"" else sim.nearest_enemy(fighter)
	if target == null or c.is_dead() or target.combatant.is_dead():
		return
	fighter.warp_target_id = target.id
	var to_target: Vector3 = fighter.direction_to(target)
	fighter.desired_facing = to_target
	if paused or not c.can_act() or c.executor.is_running():
		return
	_cooldown -= dt
	if fighter.distance_to(target) > approach_distance:
		fighter.velocity = to_target * walk_speed
		return
	if _cooldown > 0.0 or moves.is_empty():
		return
	var action: ActionDefinition = moves[_index]
	if c.start_action(action):
		fighter.face(to_target)
		fighter.action_direction = fighter.forward()
		_index = (_index + 1) % moves.size()
		_cooldown = gap


func next_move() -> ActionDefinition:
	return moves[_index] if not moves.is_empty() else null
