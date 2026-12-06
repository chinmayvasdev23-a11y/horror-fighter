class_name CombatWorld
extends Node
# Steps every registered CombatActor through one CombatSimulation each
# physics tick (D-03), then broadcasts the results on EventBus and on the
# actors involved. Line-of-sight checks ray-cast against the world and
# sight-block physics layers. Climbing (S3.13b) runs through `climbing`
# after each step: register bodies with add_climbable() and the player with
# add_climber().

signal hit_resolved(result: HitResult)

const GROUP: StringName = &"combat_world"
const LAYER_WORLD: int = 1
const LAYER_SIGHT_BLOCK: int = 7

@export var paused: bool = false

var sim: CombatSimulation = CombatSimulation.new()
var actors: Array[CombatActor] = []
var climbing: ClimbCoordinator = ClimbCoordinator.new()
# Climber bodies that keep a collision exception with the body they climbed
# until they land: climber id -> climbed body (PhysicsBody3D).
var _climb_exceptions: Dictionary = {}
# Climber id -> physics steps since it let go. is_on_floor() is stale until
# the body has moved again, so landing is checked from the second step on.
var _climb_fall_steps: Dictionary = {}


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
	climbing.attached.connect(_on_climb_attached)
	climbing.detached.connect(_on_climb_detached)
	climbing.jumped.connect(_on_climb_jumped)


# A boss whose climb_zones the player can climb (call after it registered).
func add_climbable(actor: CombatActor) -> void:
	climbing.add_body(actor.actor_id, actor.climb_zones, actor.climb_zone_world, actor.fighter, actor.fighter.brain as BossBrain)


func add_climber(actor: CombatActor, intent: ClimbIntent) -> void:
	climbing.add_climber(actor.fighter, intent)


func register(actor: CombatActor) -> void:
	if actor == null or actors.has(actor):
		return
	actors.append(actor)
	sim.add(actor.fighter)


func unregister(actor: CombatActor) -> void:
	actors.erase(actor)
	if actor != null and actor.fighter != null:
		climbing.remove_body(actor.fighter.id)
		climbing.remove_climber(actor.fighter.id)
		_climb_exceptions.erase(actor.fighter.id)
		_climb_fall_steps.erase(actor.fighter.id)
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
	climbing.step(delta)
	for a: CombatActor in actors:
		if a.fighter.climbing:
			a.place_climber()
	_release_landed_climbers()
	for r: HitResult in results:
		report_hit(r)


# Broadcasts one result on EventBus and on the actors involved: the step's own,
# and those resolved outside it (a mounted weapon's shot, S3.15d).
func report_hit(r: HitResult) -> void:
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


# --- Climbing (S3.13b) ----------------------------------------------------------

func _on_climb_attached(climber_id: StringName, owner_id: StringName, _zone_id: StringName) -> void:
	var climber: CombatActor = actor_by_id(climber_id)
	var climbed: CombatActor = actor_by_id(owner_id)
	if climber == null:
		return
	# The climber is placed on the body, so the two bodies must not push each
	# other until the climber lands again.
	var a: PhysicsBody3D = climber.body as PhysicsBody3D
	var b: PhysicsBody3D = climbed.body as PhysicsBody3D if climbed != null else null
	if a != null and b != null:
		a.add_collision_exception_with(b)
		_climb_exceptions[climber_id] = b
	_climb_fall_steps.erase(climber_id)
	climber.place_climber()
	if climber.body != null:
		climber.body.reset_physics_interpolation()


func _on_climb_jumped(climber_id: StringName, _owner_id: StringName, _from_zone: StringName, _to_zone: StringName) -> void:
	var climber: CombatActor = actor_by_id(climber_id)
	if climber != null:
		climber.place_climber()


func _on_climb_detached(climber_id: StringName, _owner_id: StringName, _reason: ClimbCoordinator.DetachReason) -> void:
	var climber: CombatActor = actor_by_id(climber_id)
	_climb_fall_steps[climber_id] = 0
	if climber != null and climber.body != null:
		climber.place_climber()
		climber.body.reset_physics_interpolation()


# A climber that let go is falling under its own physics: once its body is on
# the floor, the coordinator is told (grip regains, it can grab again) and the
# collision exception with the body it climbed ends.
func _release_landed_climbers() -> void:
	for key: Variant in _climb_fall_steps.keys():
		var id: StringName = StringName(str(key))
		var climber: CombatActor = actor_by_id(id)
		if climber == null or climber.fighter.climbing:
			_climb_fall_steps.erase(key)
			continue
		var steps: int = int(_climb_fall_steps[key]) + 1
		_climb_fall_steps[key] = steps
		var cb: CharacterBody3D = climber.body as CharacterBody3D
		if cb == null or (steps >= 2 and cb.is_on_floor()):
			climbing.landed(id)
			_end_climb_exception(id, climber)
			_climb_fall_steps.erase(key)


func _end_climb_exception(id: StringName, climber: CombatActor) -> void:
	if not _climb_exceptions.has(id):
		return
	var raw: Variant = _climb_exceptions[id]
	_climb_exceptions.erase(id)
	var pb: PhysicsBody3D = climber.body as PhysicsBody3D
	if pb != null and is_instance_valid(raw):
		var other: PhysicsBody3D = raw as PhysicsBody3D
		pb.remove_collision_exception_with(other)
