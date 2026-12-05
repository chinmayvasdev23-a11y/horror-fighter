class_name GoalStack
extends RefCounted
# The boss brain's goal stack (D-17, technical design §6.2): a pushdown
# automaton in the style of Elden Ring. Only the goal on top runs. Pushing a
# goal interrupts the one below, which resumes when the new one succeeds. A
# goal that fails or times out unwinds the whole stack to neutral: the brain
# then chooses again. A stagger, death or cinematic unwinds it the same way.
#
# Call tick() once per step from FighterBrain.think(). Each goal starts from
# neutral (no velocity, no turning), so it only sets what it needs.

var _goals: Array[Goal] = []


func is_empty() -> bool:
	return _goals.is_empty()


func size() -> int:
	return _goals.size()


# The goal that runs on the next tick, or null.
func top() -> Goal:
	return _goals[_goals.size() - 1] if not _goals.is_empty() else null


# Whether a goal with this goal_name() is anywhere on the stack.
func contains(kind: StringName) -> bool:
	for goal: Goal in _goals:
		if goal.goal_name() == kind:
			return true
	return false


func push(goal: Goal) -> void:
	if goal != null:
		_goals.append(goal)


# Pushes several goals so that they run in the order given, before whatever
# was already on the stack.
func push_sequence(goals: Array) -> void:
	for i: int in range(goals.size() - 1, -1, -1):
		var goal: Goal = goals[i] as Goal
		push(goal)


func clear() -> void:
	_goals.clear()


# RUNNING while a goal is still working; SUCCESS when the stack is empty
# (every goal succeeded, or there was none); FAIL on the step it unwinds.
# When a goal succeeds, the one below starts in the same step.
func tick(context: GoalContext) -> Goal.Status:
	var fighter: SimFighter = context.fighter
	_set_neutral(fighter)
	if not fighter.combatant.can_act():
		clear()
		return Goal.Status.FAIL
	var first: bool = true
	while not _goals.is_empty():
		var goal: Goal = top()
		if goal.started and first:
			# The previous step's scaled delta: 0 during hit-stop.
			goal.elapsed += fighter.scaled_dt
		first = false
		goal.started = true
		_set_neutral(fighter)
		var status: Goal.Status = goal.update(context)
		if status == Goal.Status.RUNNING:
			if goal.elapsed < goal.timeout - Goal.EPSILON:
				return Goal.Status.RUNNING
			status = Goal.Status.FAIL
		if status == Goal.Status.FAIL:
			clear()
			_set_neutral(fighter)
			return Goal.Status.FAIL
		_goals.pop_back()
	return Goal.Status.SUCCESS


func _set_neutral(fighter: SimFighter) -> void:
	fighter.velocity = Vector3.ZERO
	fighter.vertical_velocity = 0.0
	fighter.desired_facing = Vector3.ZERO
