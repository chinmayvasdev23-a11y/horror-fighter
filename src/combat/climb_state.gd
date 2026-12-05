class_name ClimbState
extends RefCounted
# A climber's hold on a boss's body (S3.13, D-30). Pure: the owner passes the
# zone's world transform each step (CombatActor.climb_zone_world(), read
# after the skeleton updates), so the climber rides the animated body.
#
# The climbing surface is the zone box's +Z face: the climber stays at local
# z = half_extents.z and moves in local x (sideways) and y (up the zone's
# up vector), clamped to the box. Grip stamina drains at the zone's
# grip_cost per second (moving costs `move_cost_scale` times as much) and
# refills at `rest_regain` per second on a rest spot. A shake-off costs grip
# (strength / shake_resistance * shake_cost); when a shake costs more grip
# than is left, or grip runs out, the climber falls. Every rule is
# deterministic, so a replayed attempt climbs the same.

enum Result { HOLDING, FELL_STAMINA, SHAKEN_OFF, NOT_CLIMBING }

# Tunables, in seconds and per-second rates (D-03). Provisional numbers:
# S3.10 and S3.11 tune them with the colossus.
var max_grip: float = 100.0
var rest_regain: float = 25.0
var climb_speed: float = 1.6
var move_cost_scale: float = 1.5
var shake_cost: float = 30.0
var jump_cost: float = 10.0

var zone: ClimbZoneDef = null
# Position on the climbing face, in the zone's local x and y (metres).
var local: Vector2 = Vector2.ZERO
var grip: float = 100.0


func _init(max_grip_value: float = 100.0) -> void:
	max_grip = max_grip_value
	grip = max_grip


func is_climbing() -> bool:
	return zone != null


func grip_fraction() -> float:
	return grip / max_grip if max_grip > 0.0 else 0.0


# The hurt-capsule region a stab from here reaches, or empty (S3.13 weak
# points are hurt capsules on the zone).
func weak_point_region() -> StringName:
	return zone.weak_point_region if zone != null else &""


# Grabs `z` at the point of its face nearest `world_position`. Grip is kept
# (a climber who jumps on with little grip stays weak).
func attach(z: ClimbZoneDef, zone_world: Transform3D, world_position: Vector3) -> void:
	zone = z
	var p: Vector3 = zone_world.affine_inverse() * world_position
	local = _clamped(Vector2(p.x, p.y))


func detach() -> void:
	zone = null


# Where the climber is: on the face, oriented with the zone (up = the zone's
# up, facing into the surface).
func world_transform(zone_world: Transform3D) -> Transform3D:
	if zone == null:
		return zone_world
	var basis: Basis = zone_world.basis.orthonormalized()
	var point: Vector3 = zone_world * Vector3(local.x, local.y, zone.half_extents.z)
	return Transform3D(basis, point)


# One combat step. `move` is the stick in the zone's plane (x sideways,
# y up), length up to 1. Returns HOLDING or FELL_STAMINA.
func step(move: Vector2, dt: float) -> Result:
	if zone == null:
		return Result.NOT_CLIMBING
	var input: Vector2 = move.limit_length(1.0)
	local = _clamped(local + input * climb_speed * dt)
	if zone.rest_spot and input.is_zero_approx():
		grip = minf(max_grip, grip + rest_regain * dt)
	else:
		var scale: float = move_cost_scale if not input.is_zero_approx() else 1.0
		grip -= zone.grip_cost * scale * dt
	if grip <= 0.0:
		grip = 0.0
		detach()
		return Result.FELL_STAMINA
	return Result.HOLDING


# A shake-off (a SHAKE_OFF window or a ShakeOff goal). Returns SHAKEN_OFF
# when it beats the grip that is left, otherwise HOLDING with the cost paid.
func shake(strength: float) -> Result:
	if zone == null:
		return Result.NOT_CLIMBING
	var cost: float = maxf(strength, 0.0) / zone.shake_resistance * shake_cost
	if cost >= grip:
		grip = maxf(grip - cost, 0.0)
		detach()
		return Result.SHAKEN_OFF
	grip -= cost
	return Result.HOLDING


# Grip comes back off the body (ClimbCoordinator.ground_regain while standing).
func regain(amount: float) -> void:
	grip = clampf(grip + maxf(amount, 0.0), 0.0, max_grip)


# Whether the climber can jump from the current zone to `to`: they must be
# linked (either zone may list the other) and enough grip must be left.
func can_jump_to(to: ClimbZoneDef) -> bool:
	if zone == null or to == null or to == zone:
		return false
	var linked: bool = zone.connects.has(String(to.zone_id)) or to.connects.has(String(zone.zone_id))
	return linked and grip > jump_cost


# Jumps to a connected zone, landing at the point of its face nearest where
# the climber was. Returns false (and stays put) when the jump is not allowed.
func jump_to(to: ClimbZoneDef, from_world: Transform3D, to_world: Transform3D) -> bool:
	if not can_jump_to(to):
		return false
	var here: Vector3 = world_transform(from_world).origin
	grip -= jump_cost
	attach(to, to_world, here)
	return true


func _clamped(p: Vector2) -> Vector2:
	var he: Vector3 = zone.half_extents
	return Vector2(clampf(p.x, -he.x, he.x), clampf(p.y, -he.y, he.y))
