class_name ArenaPlan
extends RefCounted
# Where a fight is at a given boss phase (S3.9, D-18): which streamed arena is
# in force and which swap groups of that arena are on. Pure: the same answer
# for a live phase change, a checkpoint restore and a retry.
#
# Phase p changes the arena with its ArenaSwapSpec on entry; phase 0 is the
# start, so a spec on it is ignored, and so are phases above the run's tier
# (BossBrain never enters them). Swaps add up: the plan at phase N is every
# swap of phases 1..N in order, including phases a big hit jumped over.
#
# Swap groups belong to the arena scene in force: a STREAMED swap starts a new
# scene, and its own groups_on/groups_off apply to that new scene. A group's
# starting state in a scene is the opposite of the first thing a swap does to
# it there (a group a later phase turns on starts off), so authors do not have
# to set it twice.

# The streamed arena in force; empty = the fight's own arena.
var scene_path: String = ""
# Swap group name (String) -> true when on.
var group_states: Dictionary = {}


# The swap of one phase, or null when that phase changes nothing in this run.
static func swap_of(boss: BossDefinition, phase_index: int, run_tier: int) -> ArenaSwapSpec:
	if boss == null or phase_index <= 0 or phase_index >= boss.phases.size():
		return null
	var phase: BossPhaseDefinition = boss.phases[phase_index]
	if phase == null or phase.min_run_tier > run_tier:
		return null
	var swap: ArenaSwapSpec = phase.arena_transition
	if swap == null or swap.kind == ArenaSwapSpec.Kind.NONE:
		return null
	return swap


# Swaps of the phases after `from_index` up to and including `to_index`.
static func swaps_between(boss: BossDefinition, from_index: int, to_index: int, run_tier: int) -> Array[ArenaSwapSpec]:
	var out: Array[ArenaSwapSpec] = []
	for i: int in range(from_index + 1, to_index + 1):
		var swap: ArenaSwapSpec = swap_of(boss, i, run_tier)
		if swap != null:
			out.append(swap)
	return out


# The STREAMED swap that decides the scene after that change, or null when the
# change stays in the same arena.
static func streamed_between(boss: BossDefinition, from_index: int, to_index: int, run_tier: int) -> ArenaSwapSpec:
	var found: ArenaSwapSpec = null
	for swap: ArenaSwapSpec in swaps_between(boss, from_index, to_index, run_tier):
		if swap.kind == ArenaSwapSpec.Kind.STREAMED:
			found = swap
	return found


static func at_phase(boss: BossDefinition, phase_index: int, run_tier: int) -> ArenaPlan:
	var plan: ArenaPlan = ArenaPlan.new()
	if boss == null:
		return plan
	# The scene in force: from the last STREAMED swap reached, until the next.
	var first: int = 1
	var end: int = boss.phases.size()
	for i: int in range(1, boss.phases.size()):
		var swap: ArenaSwapSpec = swap_of(boss, i, run_tier)
		if swap == null or swap.kind != ArenaSwapSpec.Kind.STREAMED:
			continue
		if i <= phase_index:
			first = i
			plan.scene_path = swap.target_scene
		else:
			end = i
			break
	for i: int in range(first, end):
		var swap: ArenaSwapSpec = swap_of(boss, i, run_tier)
		if swap == null:
			continue
		for group: String in swap.groups_off:
			if not plan.group_states.has(group):
				plan.group_states[group] = true
		for group: String in swap.groups_on:
			if not plan.group_states.has(group):
				plan.group_states[group] = false
	for i: int in range(first, mini(end, phase_index + 1)):
		var swap: ArenaSwapSpec = swap_of(boss, i, run_tier)
		if swap == null:
			continue
		for group: String in swap.groups_off:
			plan.group_states[group] = false
		for group: String in swap.groups_on:
			plan.group_states[group] = true
	return plan
