class_name CombatWorld
extends Node
# Steps every registered CombatActor through one CombatSimulation each
# physics tick (D-03), then broadcasts the results on EventBus and on the
# actors involved. Line-of-sight checks ray-cast against the world and
# sight-block physics layers.

signal hit_resolved(result: HitResult)

const GROUP: StringName = &"combat_world"
const LAYER_WORLD: int = 1
const LAYER_SIGHT_BLOCK: int = 7

@export var paused: bool = false

var sim: CombatSimulation = CombatSimulation.new()
var actors: Array[CombatActor] = []


static func find(from: Node) -> CombatWorld:
	# Skips a world that is queued for deletion: actors registering in the
	# same frame must join the new world, not the one about to go.
	if from == null or not from.is_inside_tree():
		return null
	for node: Node in from.get_tree().get_nodes_in_group(GROUP):
		if not node.is_queued_for_deletion():
			return node as CombatWorld
	return null


func _ready() -> void:
	add_to_group(GROUP)
	sim.los_check = _line_of_sight


func register(actor: CombatActor) -> void:
	if actor == null or actors.has(actor):
		return
	actors.append(actor)
	sim.add(actor.fighter)


func unregister(actor: CombatActor) -> void:
	actors.erase(actor)
	if actor != null and actor.fighter != null:
		sim.remove(actor.fighter.id)


func actor_by_id(id: StringName) -> CombatActor:
	for a: CombatActor in actors:
		if a.actor_id == id:
			return a
	return null


func enemies_of(actor: CombatActor) -> Array[CombatActor]:
	var out: Array[CombatActor] = []
	for a: CombatActor in actors:
		if a != actor and a.team != actor.team and not a.combatant().is_dead():
			out.append(a)
	return out


func _physics_process(delta: float) -> void:
	if paused:
		return
	for a: CombatActor in actors:
		a.before_step()
	var results: Array[HitResult] = sim.step(delta)
	for a: CombatActor in actors:
		a.after_step()
	for r: HitResult in results:
		hit_resolved.emit(r)
		EventBus.hit_resolved.emit(r)
		EventBus.post(&"hit", r.to_event())
		var attacker: CombatActor = actor_by_id(r.attacker_id)
		if attacker != null:
			attacker.hit_dealt.emit(r)
		var victim: CombatActor = actor_by_id(r.defender_id)
		if victim != null:
			victim.hit_taken.emit(r)
		if r.part_broken:
			EventBus.part_broken.emit(r.defender_id, r.part_id)
			EventBus.post(&"part_broken", {"actor": r.defender_id, "part": r.part_id, "attacker": r.attacker_id})
		if r.killed:
			EventBus.actor_died.emit(r.defender_id)


func _line_of_sight(from: Vector3, to: Vector3) -> bool:
	var world: World3D = get_viewport().find_world_3d()
	if world == null:
		return true
	var mask: int = (1 << (LAYER_WORLD - 1)) | (1 << (LAYER_SIGHT_BLOCK - 1))
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to, mask)
	var hit: Dictionary = world.direct_space_state.intersect_ray(query)
	return hit.is_empty()
