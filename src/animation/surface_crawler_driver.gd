class_name SurfaceCrawlerDriver
extends Node
# Runs a SurfaceCrawler for one body along a Path3D authored on the arena's
# floor, walls and ceiling (S2.10). While running it owns the body's
# transform: the CombatActor is switched to external_motion, and the
# AnimationDriver (if any) to its crawl clips. The path's points, tangents
# and up vectors are sampled in world space (tilt applied). For a path that
# climbs in one vertical plane (floor, wall, ceiling) the curve's own
# parallel-transported up already is the surface normal; elsewhere authors set
# tilts. The crawler's ray-casts then refine it against the real geometry.
# request_drop() lets go when the body is on a wall or ceiling; the fall
# ends on the first floor below, and the actor gets its normal movement back.

signal finished
signal dropped
signal landed

@export var body_path: NodePath
@export var actor_path: NodePath
@export var path_node: NodePath
@export var animation_driver_path: NodePath
@export var speed: float = 2.5
@export var loop: bool = false
@export_flags_3d_physics var collision_mask: int = 1
@export var turn_rate_deg: float = 300.0

var crawler: SurfaceCrawler = SurfaceCrawler.new()
var offset: float = 0.0
var running: bool = false

var _body: Node3D = null
var _actor: CombatActor = null
var _path: Path3D = null
var _anim: AnimationDriver = null


func _ready() -> void:
	crawler.raycast = _raycast
	crawler.landed.connect(_on_landed)
	bind(get_node_or_null(body_path) as Node3D, get_node_or_null(actor_path) as CombatActor, get_node_or_null(path_node) as Path3D, get_node_or_null(animation_driver_path) as AnimationDriver)


# Points the driver at a body (code-built scenes call this instead of
# setting the paths). Stops a crawl in progress.
func bind(body: Node3D, actor: CombatActor, path: Path3D, anim: AnimationDriver) -> void:
	if running:
		stop()
	_body = body
	_actor = actor
	_path = path
	_anim = anim
	crawler.turn_rate_deg = turn_rate_deg


func start(from_offset: float = 0.0) -> bool:
	if _body == null or _path == null or _path.curve == null or _path.curve.get_baked_length() <= 0.0:
		return false
	offset = from_offset
	var sample: Dictionary = sample_path(offset)
	var at: Vector3 = sample["position"]
	var normal: Vector3 = sample["up"]
	var tangent: Vector3 = sample["tangent"]
	crawler.place(at, normal, tangent)
	running = true
	_set_external(true)
	return true


func stop() -> void:
	running = false
	_set_external(false)


func request_drop() -> bool:
	if not running or not crawler.begin_drop():
		return false
	dropped.emit()
	return true


func is_dropping() -> bool:
	return crawler.state == SurfaceCrawler.State.DROPPING


# {position, tangent, up} of the path at a distance along it, in world space.
func sample_path(at_offset: float) -> Dictionary:
	var curve: Curve3D = _path.curve
	var length: float = curve.get_baked_length()
	var o: float = clampf(at_offset, 0.0, length)
	var xf: Transform3D = _path.global_transform
	var eps: float = minf(0.05, length * 0.5)
	var behind: Vector3 = curve.sample_baked(maxf(o - eps, 0.0))
	var ahead: Vector3 = curve.sample_baked(minf(o + eps, length))
	var tangent: Vector3 = xf.basis * (ahead - behind)
	tangent = tangent.normalized() if tangent.length_squared() > 0.0000001 else Vector3.FORWARD
	var up_vec: Vector3 = (xf.basis * curve.sample_baked_up_vector(o, true)).normalized()
	return {"position": xf * curve.sample_baked(o), "tangent": tangent, "up": up_vec}


func _physics_process(delta: float) -> void:
	if not running or _body == null:
		return
	if crawler.state == SurfaceCrawler.State.DROPPING:
		crawler.step_drop(delta)
		if not running:
			# Landed this step; _on_landed already placed the body upright.
			return
	else:
		var length: float = _path.curve.get_baked_length()
		offset += speed * delta
		if offset >= length:
			if loop:
				offset = fposmod(offset, length)
			else:
				offset = length
		var sample: Dictionary = sample_path(offset)
		crawler.follow(sample["position"], sample["tangent"], sample["up"], delta)
		if not loop and offset >= length:
			_body.global_transform = crawler.transform()
			# Listeners may answer with request_drop(); otherwise stop here.
			finished.emit()
			if crawler.state != SurfaceCrawler.State.DROPPING:
				stop()
			return
	_body.global_transform = crawler.transform()


func _on_landed(_at: Vector3) -> void:
	_body.global_transform = crawler.transform()
	stop()
	landed.emit()


func _set_external(on: bool) -> void:
	if _actor != null:
		_actor.external_motion = on
	if _anim != null:
		_anim.crawling = on
	if not on and _body != null:
		# Back on its feet: upright, facing where it was heading.
		var heading: Vector3 = crawler.forward
		heading.y = 0.0
		if heading.length_squared() < 0.000001:
			heading = Vector3.FORWARD
		_body.global_transform = Transform3D(Basis.looking_at(heading.normalized(), Vector3.UP), _body.global_position)
		_body.reset_physics_interpolation()


func _raycast(from: Vector3, to: Vector3) -> Dictionary:
	if _body == null or not _body.is_inside_tree():
		return {}
	var space: PhysicsDirectSpaceState3D = _body.get_world_3d().direct_space_state
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to, collision_mask)
	if _body is CollisionObject3D:
		var excluded: Array[RID] = [(_body as CollisionObject3D).get_rid()]
		query.exclude = excluded
	return space.intersect_ray(query)
