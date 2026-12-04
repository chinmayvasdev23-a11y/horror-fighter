class_name SurfaceCrawler
extends RefCounted
# Wall and ceiling crawling for long-limbed bosses (build plan S2.10, D-34).
# Pure maths plus an injected ray-cast, so tests run against an analytic room.
#
# Movement follows surface paths authored in the arena (curves on floor,
# walls and ceiling), not the navigation mesh. Each step the caller passes the
# path point, its tangent and the path's up vector; the crawler
#   1. ray-casts toward the surface along -path_up to find the real normal,
#   2. probes `lookahead` metres ahead (a ray along the tangent for a wall in
#      front, then down ahead for the surface going on, then back under a
#      convex edge) and, when the surface bends there, starts turning early,
#   3. turns its up vector toward that normal at no more than turn_rate_deg
#      per second, so edges are rounded and nothing snaps,
#   4. keeps its origin (the feet, as with every mannequin) on the surface.
# The body's basis faces -Z along the path, with +Y = up.
#
# Drop attack: on a ceiling (or a steep wall) begin_drop() lets go; the body
# falls under gravity, flips toward world up on the way, and lands on the
# first floor below. can_drop_onto() tells the boss brain (S3.5) when a
# target is under it.
#
# raycast(from: Vector3, to: Vector3) -> Dictionary returns {"position",
# "normal"} for the first hit, or {} on a miss (Godot's intersect_ray shape).

signal drop_started
signal landed(position: Vector3)

enum Surface { FLOOR, WALL, CEILING }
enum State { CRAWLING, DROPPING }

# Dot with world up above which a surface is a floor, below -this a ceiling.
const FLOOR_DOT: float = 0.5
const EDGE_ANGLE_DEG: float = 10.0

var position: Vector3 = Vector3.ZERO
var up: Vector3 = Vector3.UP
var forward: Vector3 = Vector3.FORWARD
var state: State = State.CRAWLING
var turn_rate_deg: float = 360.0
var flip_rate_deg: float = 540.0
var probe_height: float = 0.6
var probe_depth: float = 1.5
var lookahead: float = 0.8
# Height above the surface at which the forward probe runs.
var clearance: float = 0.3
var gravity: float = 20.0
var raycast: Callable = Callable()
var velocity: Vector3 = Vector3.ZERO


static func classify(normal: Vector3) -> Surface:
	var d: float = normal.normalized().dot(Vector3.UP)
	if d > FLOOR_DOT:
		return Surface.FLOOR
	if d < -FLOOR_DOT:
		return Surface.CEILING
	return Surface.WALL


# Orthonormal basis with +Y = up and -Z = forward_hint projected onto the
# plane of up. Falls back to any perpendicular when the hint is parallel.
static func align_basis(body_up: Vector3, forward_hint: Vector3) -> Basis:
	var y: Vector3 = body_up.normalized()
	var f: Vector3 = forward_hint - y * forward_hint.dot(y)
	if f.length_squared() < 0.000001:
		f = Vector3.FORWARD - y * Vector3.FORWARD.dot(y)
		if f.length_squared() < 0.000001:
			f = Vector3.RIGHT - y * Vector3.RIGHT.dot(y)
	f = f.normalized()
	var z: Vector3 = -f
	var x: Vector3 = y.cross(z).normalized()
	return Basis(x, y, z)


# Turns a unit vector toward another by at most max_radians.
static func turn_toward(from: Vector3, to: Vector3, max_radians: float) -> Vector3:
	var a: Vector3 = from.normalized()
	var b: Vector3 = to.normalized()
	var angle: float = a.angle_to(b)
	if angle <= max_radians or angle < 0.000001:
		return b
	var axis: Vector3 = a.cross(b)
	if axis.length_squared() < 0.0000001:
		# Opposite vectors: turn about any perpendicular.
		axis = a.cross(Vector3.RIGHT)
		if axis.length_squared() < 0.0000001:
			axis = a.cross(Vector3.FORWARD)
	return a.rotated(axis.normalized(), max_radians).normalized()


# Where a limb tip should go (S2.10 limb IK): onto the surface hit, keeping
# the tip's animated height above the body's surface plane.
static func limb_target(tip: Vector3, body_origin: Vector3, body_up: Vector3, hit_position: Vector3) -> Vector3:
	var n: Vector3 = body_up.normalized()
	var animated_height: float = maxf((tip - body_origin).dot(n), 0.0)
	return hit_position + n * animated_height


func surface() -> Surface:
	return classify(up)


func basis() -> Basis:
	return align_basis(up, forward)


func transform() -> Transform3D:
	return Transform3D(basis(), position)


func place(at: Vector3, normal: Vector3, forward_hint: Vector3) -> void:
	position = at
	up = normal.normalized()
	forward = align_basis(up, forward_hint) * Vector3.FORWARD
	state = State.CRAWLING
	velocity = Vector3.ZERO


func probe(at: Vector3, along_up: Vector3) -> Dictionary:
	if not raycast.is_valid():
		return {}
	var n: Vector3 = along_up.normalized()
	var hit: Variant = raycast.call(at + n * probe_height, at - n * probe_depth)
	if hit is Dictionary:
		return hit
	return {}


# The surface `lookahead` metres along the tangent: a wall in front (concave
# edge), the surface continuing, or the face under a convex edge.
func probe_ahead(from: Vector3, normal: Vector3, tangent: Vector3) -> Dictionary:
	if not raycast.is_valid() or lookahead <= 0.0:
		return {}
	var n: Vector3 = normal.normalized()
	var lifted: Vector3 = from + n * clearance
	var front: Variant = raycast.call(lifted, lifted + tangent * lookahead)
	if front is Dictionary and not (front as Dictionary).is_empty():
		return front
	var on: Dictionary = probe(from + tangent * lookahead, n)
	if not on.is_empty():
		return on
	var below: Vector3 = from + tangent * lookahead - n * clearance
	var under: Variant = raycast.call(below, below - tangent * lookahead)
	if under is Dictionary:
		return under
	return {}


# One crawling step toward a path sample. Returns the target normal used.
func follow(path_point: Vector3, tangent: Vector3, path_up: Vector3, dt: float) -> Vector3:
	if state != State.CRAWLING:
		return up
	var target: Vector3 = path_up.normalized()
	var surface_point: Vector3 = path_point
	var here: Dictionary = probe(path_point, path_up)
	if not here.is_empty():
		var n: Vector3 = here["normal"]
		target = n.normalized()
		var hp: Vector3 = here["position"]
		surface_point = hp
	var t: Vector3 = tangent.normalized() if tangent.length_squared() > 0.000001 else forward
	var ahead: Dictionary = probe_ahead(surface_point, target, t)
	if not ahead.is_empty():
		var na: Vector3 = ahead["normal"]
		if na.normalized().angle_to(target) > deg_to_rad(EDGE_ANGLE_DEG):
			target = target.slerp(na.normalized(), 0.5).normalized()
	up = turn_toward(up, target, deg_to_rad(turn_rate_deg) * maxf(dt, 0.0))
	position = surface_point
	forward = align_basis(up, t) * Vector3.FORWARD
	return target


func can_drop_onto(target: Vector3, max_angle_deg: float = 25.0) -> bool:
	if state != State.CRAWLING or surface() == Surface.FLOOR:
		return false
	var to_target: Vector3 = target - position
	if to_target.y >= -0.5:
		return false
	return to_target.normalized().angle_to(Vector3.DOWN) <= deg_to_rad(max_angle_deg)


func begin_drop() -> bool:
	if state != State.CRAWLING or surface() == Surface.FLOOR:
		return false
	state = State.DROPPING
	velocity = Vector3.ZERO
	drop_started.emit()
	return true


# One falling step; lands on the first floor-like hit below.
func step_drop(dt: float) -> void:
	if state != State.DROPPING:
		return
	velocity += Vector3.DOWN * gravity * dt
	var next: Vector3 = position + velocity * dt
	up = turn_toward(up, Vector3.UP, deg_to_rad(flip_rate_deg) * dt)
	forward = align_basis(up, forward) * Vector3.FORWARD
	if raycast.is_valid():
		var hit: Variant = raycast.call(position, next + Vector3.DOWN * 0.01)
		if hit is Dictionary and not (hit as Dictionary).is_empty():
			var d: Dictionary = hit
			var n: Vector3 = d["normal"]
			if classify(n) == Surface.FLOOR:
				var p: Vector3 = d["position"]
				position = p
				up = n.normalized()
				forward = align_basis(up, forward) * Vector3.FORWARD
				velocity = Vector3.ZERO
				state = State.CRAWLING
				landed.emit(p)
				return
	position = next
