extends TestCase

const TICK: float = 1.0 / 60.0


static func swing_action(sweep: SweptVolume, start: float = 0.1, end: float = 0.3) -> ActionDefinition:
	var a: ActionDefinition = ActionDefinition.new()
	a.action_id = &"swing"
	a.total_duration = 0.6
	var w: ActiveWindow = ActiveWindow.new()
	w.start = start
	w.end = end
	a.active_windows.append(w)
	a.sweeps.append(sweep)
	a.payload = HitPayload.new()
	return a


static func arc_sweep() -> SweptVolume:
	var s: SweptVolume = SweptVolume.new()
	s.mode = SweptVolume.Mode.ARC
	s.start_angle_deg = -90.0
	s.end_angle_deg = 90.0
	s.inner_radius = 0.3
	s.outer_radius = 2.0
	s.height = 1.0
	s.end_height = 1.0
	s.radius = 0.2
	return s


static func standing_target(id: StringName, team: int, position: Vector3) -> HurtTarget:
	var t: HurtTarget = HurtTarget.new(id, team)
	var body: HurtCapsuleDef = HurtCapsuleDef.new()
	body.region_id = &"body"
	body.point_a = Vector3(0, 0.2, 0)
	body.point_b = Vector3(0, 1.6, 0)
	body.radius = 0.35
	var defs: Array[HurtCapsuleDef] = [body]
	t.set_from_defs(defs, Transform3D(Basis.IDENTITY, position))
	return t


func _run(action: ActionDefinition, targets: Array[HurtTarget], los: Callable = Callable()) -> Array[HitContact]:
	var ex: ActionExecutor = ActionExecutor.new()
	ex.start(action)
	var all: Array[HitContact] = []
	var xform: Transform3D = Transform3D.IDENTITY
	all.append_array(HitDetector.detect(&"attacker", 0, ex, xform, xform, targets, Callable(), los))
	while ex.is_running():
		ex.tick(TICK)
		all.append_array(HitDetector.detect(&"attacker", 0, ex, xform, xform, targets, Callable(), los))
	return all


func test_substep_count() -> void:
	assert_eq(HitDetector.substep_count(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3(0.05, 0, 0), 0.2), 1)
	assert_eq(HitDetector.substep_count(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3(0.52, 0, 0), 0.2), 6)
	assert_eq(HitDetector.substep_count(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3(10, 0, 0), 0.2), HitDetector.MAX_SUBSTEPS)


func test_arc_hits_target_in_front_once() -> void:
	var targets: Array[HurtTarget] = [standing_target(&"dummy", 1, Vector3(0, 0, -1.5))]
	var contacts: Array[HitContact] = _run(swing_action(arc_sweep()), targets)
	assert_eq(contacts.size(), 1)
	if contacts.size() == 1:
		assert_eq(contacts[0].target_id, &"dummy")
		assert_eq(contacts[0].region.region_id, &"body")
		assert_between(contacts[0].point.z, -2.0, -1.0)


func test_arc_misses_target_behind() -> void:
	var targets: Array[HurtTarget] = [standing_target(&"dummy", 1, Vector3(0, 0, 1.5))]
	assert_eq(_run(swing_action(arc_sweep()), targets).size(), 0)


func test_same_team_is_ignored() -> void:
	var targets: Array[HurtTarget] = [standing_target(&"friend", 0, Vector3(0, 0, -1.5))]
	assert_eq(_run(swing_action(arc_sweep()), targets).size(), 0)


func test_two_targets_both_hit() -> void:
	var targets: Array[HurtTarget] = [standing_target(&"a", 1, Vector3(0, 0, -1.5)), standing_target(&"b", 1, Vector3(1.2, 0, -0.6))]
	assert_eq(_run(swing_action(arc_sweep()), targets).size(), 2)


func test_max_hits_and_cooldown() -> void:
	var sweep: SweptVolume = SweptVolume.new()
	sweep.mode = SweptVolume.Mode.THRUST
	sweep.start_offset = Vector3(0, 1, -1.5)
	sweep.end_offset = Vector3(0, 1, -1.6)
	sweep.blade_length = 1.0
	sweep.radius = 0.2
	sweep.max_hits = 3
	sweep.rehit_cooldown = 0.1
	var targets: Array[HurtTarget] = [standing_target(&"dummy", 1, Vector3(0, 0, -1.5))]
	var contacts: Array[HitContact] = _run(swing_action(sweep, 0.0, 0.5), targets)
	assert_eq(contacts.size(), 3, "three hits, each at least 0.1 s apart")
	if contacts.size() == 3:
		assert_true(contacts[1].action_time - contacts[0].action_time >= 0.1 - 0.0001)


func test_tiny_window_still_hits() -> void:
	var sweep: SweptVolume = SweptVolume.new()
	sweep.mode = SweptVolume.Mode.THRUST
	sweep.start_offset = Vector3(0, 1, -0.5)
	sweep.end_offset = Vector3(0, 1, -2.5)
	sweep.blade_length = 1.0
	sweep.radius = 0.2
	var targets: Array[HurtTarget] = [standing_target(&"dummy", 1, Vector3(0, 0, -1.8))]
	assert_eq(_run(swing_action(sweep, 0.2, 0.201), targets).size(), 1)


func test_region_priority() -> void:
	var t: HurtTarget = HurtTarget.new(&"dummy", 1)
	var body: HurtCapsuleDef = HurtCapsuleDef.new()
	body.region_id = &"body"
	body.point_a = Vector3(0, 0.2, 0)
	body.point_b = Vector3(0, 1.4, 0)
	var head: HurtCapsuleDef = HurtCapsuleDef.new()
	head.region_id = &"head"
	head.point_a = Vector3(0, 0.9, 0)
	head.point_b = Vector3(0, 1.3, 0)
	head.radius = 0.35
	head.priority = 5
	var defs: Array[HurtCapsuleDef] = [body, head]
	t.set_from_defs(defs, Transform3D(Basis.IDENTITY, Vector3(0, 0, -1.5)))
	var targets: Array[HurtTarget] = [t]
	var contacts: Array[HitContact] = _run(swing_action(arc_sweep()), targets)
	assert_eq(contacts.size(), 1)
	if contacts.size() == 1:
		assert_eq(contacts[0].region.region_id, &"head")


func test_line_of_sight_blocks() -> void:
	var sweep: SweptVolume = arc_sweep()
	sweep.check_line_of_sight = true
	var targets: Array[HurtTarget] = [standing_target(&"dummy", 1, Vector3(0, 0, -1.5))]
	var blocked: Callable = func(_from: Vector3, _to: Vector3) -> bool: return false
	assert_eq(_run(swing_action(sweep), targets, blocked).size(), 0)
	var clear: Callable = func(_from: Vector3, _to: Vector3) -> bool: return true
	assert_eq(_run(swing_action(sweep), targets, clear).size(), 1)


func test_shockwave_hits_standing_and_misses_airborne() -> void:
	var sweep: SweptVolume = SweptVolume.new()
	sweep.mode = SweptVolume.Mode.SHOCKWAVE
	sweep.inner_radius = 0.5
	sweep.outer_radius = 4.0
	sweep.height = 0.5
	sweep.radius = 0.3
	var standing: Array[HurtTarget] = [standing_target(&"dummy", 1, Vector3(3, 0, 0))]
	assert_eq(_run(swing_action(sweep, 0.0, 0.5), standing).size(), 1)
	var airborne: Array[HurtTarget] = [standing_target(&"jumper", 1, Vector3(3, 1.0, 0))]
	assert_eq(_run(swing_action(sweep, 0.0, 0.5), airborne).size(), 0)
