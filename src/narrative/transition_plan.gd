class_name TransitionPlan
extends RefCounted
# What the transition director chose to show between two fights (technical
# design §11.2, D-53): resolution(A, outcome) + bridge(A -> B) + intro(B).
# Any slot may be empty. The bridge is a bespoke storylet or a template, never
# both. `fill` holds the values for the placeholders in template text.

var from_boss: StringName = &""
var to_boss: StringName = &""
var outcome: StringName = &""
var resolution: Storylet = null
var bridge: Storylet = null
var template: BridgeTemplate = null
var intro: Storylet = null
var fill: Dictionary = {}


# The sequences to play, in order (empty slots left out).
func sequences() -> Array[CinematicSequence]:
	var list: Array[CinematicSequence] = []
	for storylet: Storylet in [resolution, bridge]:
		if storylet != null and storylet.sequence != null:
			list.append(storylet.sequence)
	if template != null and template.sequence != null:
		list.append(template.sequence)
	if intro != null and intro.sequence != null:
		list.append(intro.sequence)
	return list


# The storylet ids that will play, in order (for `EventBus.storylet_played`).
func storylet_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for storylet: Storylet in [resolution, bridge, intro]:
		if storylet != null:
			ids.append(storylet.id)
	return ids


func is_empty() -> bool:
	return resolution == null and bridge == null and template == null and intro == null


# Records everything in the plan as shown: storylets (codex, run flag,
# effects), the template and the pair. Call once the sequences have played.
func mark_shown(world: WorldState) -> void:
	if world == null:
		return
	for storylet: Storylet in [resolution, bridge, intro]:
		if storylet != null:
			storylet.mark_shown(world)
	if template != null:
		world.mark_codex_seen(template.seen_key())
	if from_boss != &"" and to_boss != &"":
		world.mark_codex_seen(WorldState.pair_key(from_boss, to_boss))
