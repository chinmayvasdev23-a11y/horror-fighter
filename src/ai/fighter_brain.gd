class_name FighterBrain
extends RefCounted
# Decides what a fighter does each tick: pushes commands, starts actions, sets
# locomotion velocity and facing. Player input, scripted dummies and boss AI
# (build plan P3) all extend this class. think() runs before the fighter's
# clock advances, once per simulation step.


func think(_fighter: SimFighter, _sim: CombatSimulation, _dt: float) -> void:
	pass
