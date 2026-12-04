extends Node
# Capture scenarios for tools/ci/capture.sh. Each scenario is a method named
# _scenario_<name> that sets a scene up, waits, and calls shot("label").
# Add a scenario for anything new that can be seen (a boss, a camera mode, a
# menu), so reviewers and scheduled runs can check it by eye.

const OUT_DIR: String = "res://tests/output/shots"

var _scenario: String = ""
var _count: int = 0


func _ready() -> void:
	var wanted: PackedStringArray = PackedStringArray()
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--scenario="):
			wanted.append(arg.substr(11))
	if wanted.is_empty():
		wanted = all_scenarios()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	for name_: String in wanted:
		if not has_method("_scenario_" + name_):
			print("capture: unknown scenario %s (known: %s)" % [name_, ", ".join(all_scenarios())])
			continue
		_scenario = name_
		_count = 0
		await call("_scenario_" + name_)
		print("capture: %s done, %d shot(s)" % [name_, _count])
	get_tree().quit()


func all_scenarios() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for m: Dictionary in get_method_list():
		var n: String = m["name"]
		if n.begins_with("_scenario_"):
			out.append(n.substr(10))
	return out


func shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	var path: String = "%s/%s_%02d_%s.png" % [OUT_DIR, _scenario, _count, label]
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(path))
	_count += 1


func frames(n: int) -> void:
	for i: int in n:
		await get_tree().process_frame


func open_sandbox() -> Node:
	var sandbox: Node = (load("res://scenes/sandbox/sandbox.tscn") as PackedScene).instantiate()
	add_child(sandbox)
	await frames(20)
	return sandbox


# A fixed camera for a scenario, made current until the scenario closes.
func look_from(parent: Node, from: Vector3, target: Vector3) -> Camera3D:
	var cam: Camera3D = Camera3D.new()
	cam.name = "CaptureCamera"
	parent.add_child(cam)
	cam.look_at_from_position(from, target, Vector3.UP)
	cam.make_current()
	return cam


func close(node: Node) -> void:
	node.queue_free()
	await frames(2)


# --- Scenarios ---------------------------------------------------------------

func _scenario_sandbox() -> void:
	var sb: Node = await open_sandbox()
	await frames(60)
	await shot("start")
	await frames(90)
	await shot("fighting")
	await close(sb)


func _scenario_bodies() -> void:
	var sb: Node = await open_sandbox()
	var cycle: Array = (sb.get_script() as GDScript).get_script_constant_map()["BODY_CYCLE"]
	for i: int in cycle.size():
		sb.call("spawn_dummy", i)
		sb.call("reset_fighters")
		await frames(45)
		var entry: Array = cycle[i]
		var type_name: String = BossDefinition.BodyType.keys()[int(entry[0])]
		await shot("%s_%dm" % [type_name.to_lower(), int(float(entry[1]))])
	await close(sb)


func _scenario_crawl() -> void:
	# Software rendering runs at about 10 FPS while the game keeps real time,
	# so the crawl is slowed and watched from a camera aimed at the alcove.
	var sb: Node = await open_sandbox()
	var crawler: SurfaceCrawlerDriver = sb.get("crawler") as SurfaceCrawlerDriver
	crawler.speed = 1.5
	var started: bool = sb.call("start_crawl")
	print("capture: crawl started %s" % str(started))
	look_from(sb, Vector3(5.5, 3.0, -3.0), Vector3(0.0, 2.5, -10.0))
	var body: Node3D = CombatWorld.find(sb).actor_by_id(&"dummy").get_parent() as Node3D
	for i: int in 16:
		await frames(12)
		print("capture: crawl t%d at %s up %s" % [i, str(body.global_position), str(body.global_basis.y)])
		await shot("t%d" % i)
	await close(sb)


func _scenario_death() -> void:
	var sb: Node = await open_sandbox()
	var player: CombatActor = CombatWorld.find(sb).actor_by_id(&"player")
	player.combatant().health.damage(player.combatant().health.max_hp)
	await frames(40)
	await shot("player_dead")
	await close(sb)
