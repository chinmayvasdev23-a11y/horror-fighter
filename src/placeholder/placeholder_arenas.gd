class_name PlaceholderArenas
extends RefCounted
# Code-built arena scenes for the placeholder bosses (S3.10): a floor, fog, a
# light, and the markers the encounter reads (ArenaStage: PlayerSpawn,
# BossAnchor). Export them to scenes/arenas/ with
# tools/headless/export_placeholders.gd; the scenes are committed because
# boss data refers to them by path, and test_placeholder_bosses fails when a
# committed scene no longer matches what this builds.
#
# Roots are Node3D (ArenaSwitch hides a whole arena through its root). The
# colossus field holds the two ArenaDevice nodes of PlaceholderBosses'
# devices; the crawler's vault has walls, a ceiling and a Path3D "CrawlPath"
# over floor, wall and ceiling for SurfaceCrawlerDriver.

const DUELIST_HALL: StringName = &"placeholder_duelist_hall"
const GIANT_COURT: StringName = &"placeholder_giant_court"
const GIANT_BELOW: StringName = &"placeholder_giant_below"
const TRIO_CHAPEL: StringName = &"placeholder_trio_chapel"
const COLOSSUS_PLAIN: StringName = &"placeholder_colossus_plain"
const CRAWLER_VAULT: StringName = &"placeholder_crawler_vault"

const DIR: String = "res://scenes/arenas"
const CRAWL_PATH: String = "CrawlPath"
const VAULT_HALF: float = 10.0
const VAULT_HEIGHT: float = 8.0


static func ids() -> Array[StringName]:
	var out: Array[StringName] = [DUELIST_HALL, GIANT_COURT, GIANT_BELOW, TRIO_CHAPEL, COLOSSUS_PLAIN, CRAWLER_VAULT]
	return out


static func path_of(id: StringName) -> String:
	return DIR.path_join("%s.tscn" % String(id))


# A packed copy of the arena, ready to save.
static func pack(id: StringName) -> PackedScene:
	var root: Node3D = build(id)
	var packed: PackedScene = PackedScene.new()
	var err: Error = packed.pack(root)
	root.free()
	if err != OK:
		push_error("PlaceholderArenas: could not pack %s: %s" % [id, error_string(err)])
	return packed


static func build(id: StringName) -> Node3D:
	var root: Node3D
	match id:
		DUELIST_HALL:
			root = _base(id, 30.0, Color(0.05, 0.04, 0.06), Vector3(0.0, 0.0, 7.0), Vector3(0.0, 0.0, -3.0))
		GIANT_COURT:
			root = _base(id, 90.0, Color(0.06, 0.06, 0.08), Vector3(0.0, 0.0, 14.0), Vector3(0.0, 0.0, -20.0))
		GIANT_BELOW:
			root = _base(id, 90.0, Color(0.09, 0.03, 0.03), Vector3(0.0, 0.0, 14.0), Vector3(0.0, 0.0, -20.0))
		TRIO_CHAPEL:
			root = _base(id, 34.0, Color(0.04, 0.05, 0.08), Vector3(0.0, 0.0, 8.0), Vector3(0.0, 0.0, -6.0))
		COLOSSUS_PLAIN:
			root = _base(id, 240.0, Color(0.05, 0.05, 0.07), Vector3(0.0, 0.0, 20.0), Vector3(0.0, 0.0, -20.0))
			_device(root, PlaceholderBosses.BALLISTA, Vector3(-14.0, 0.0, 10.0))
			_device(root, PlaceholderBosses.SWORD, Vector3(12.0, 0.0, 0.0))
		CRAWLER_VAULT:
			root = _base(id, VAULT_HALF * 2.0 + 4.0, Color(0.04, 0.05, 0.04), Vector3(0.0, 0.0, 6.0), Vector3(0.0, 0.0, -6.0))
			_vault(root)
		_:
			push_error("PlaceholderArenas: no arena '%s'" % id)
			root = _base(id, 30.0, Color(0.05, 0.05, 0.05), Vector3(0.0, 0.0, 6.0), Vector3(0.0, 0.0, -4.0))
	_claim(root, root)
	return root


# The root, an environment with fog, a light, the floor and the two markers.
static func _base(id: StringName, floor_size: float, tint: Color, spawn: Vector3, anchor: Vector3) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = String(id).to_pascal_case()
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = tint
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.3, 0.3, 0.36)
	env.ambient_light_energy = 0.7
	env.fog_enabled = true
	env.fog_light_color = tint
	env.fog_density = 0.01
	var world_env: WorldEnvironment = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	root.add_child(world_env)
	var moon: DirectionalLight3D = DirectionalLight3D.new()
	moon.name = "Moon"
	moon.rotation_degrees = Vector3(-50.0, 30.0, 0.0)
	moon.light_energy = 0.8
	moon.shadow_enabled = true
	root.add_child(moon)
	root.add_child(_solid("Floor", Vector3(0.0, -0.5, 0.0), Vector3(floor_size, 1.0, floor_size), tint.lightened(0.18)))
	root.add_child(_marker(ArenaStage.PLAYER_SPAWN, spawn))
	root.add_child(_marker(ArenaStage.BOSS_ANCHOR, anchor))
	return root


static func _marker(marker_name: String, at: Vector3) -> Marker3D:
	var m: Marker3D = Marker3D.new()
	m.name = marker_name
	m.position = at
	return m


# A box that blocks the world layer and shows as a box.
static func _solid(solid_name: String, at: Vector3, size: Vector3, color: Color) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = solid_name
	body.position = at
	body.collision_layer = 1 << (CombatWorld.LAYER_WORLD - 1)
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.name = "Shape"
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var look: MeshInstance3D = MeshInstance3D.new()
	look.name = "Mesh"
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	mesh.material = material
	look.mesh = mesh
	body.add_child(look)
	return body


static func _device(root: Node3D, id: StringName, at: Vector3) -> void:
	var node: ArenaDevice = ArenaDevice.new()
	node.name = String(id).to_pascal_case()
	node.device_id = id
	node.position = at
	root.add_child(node)


# Four walls, a ceiling and the crawler's path along them.
static func _vault(root: Node3D) -> void:
	var wall_color: Color = Color(0.12, 0.14, 0.12)
	var span: float = VAULT_HALF * 2.0 + 2.0
	root.add_child(_solid("WallWest", Vector3(-VAULT_HALF - 0.5, VAULT_HEIGHT * 0.5, 0.0), Vector3(1.0, VAULT_HEIGHT, span), wall_color))
	root.add_child(_solid("WallEast", Vector3(VAULT_HALF + 0.5, VAULT_HEIGHT * 0.5, 0.0), Vector3(1.0, VAULT_HEIGHT, span), wall_color))
	root.add_child(_solid("WallNorth", Vector3(0.0, VAULT_HEIGHT * 0.5, -VAULT_HALF - 0.5), Vector3(span, VAULT_HEIGHT, 1.0), wall_color))
	root.add_child(_solid("WallSouth", Vector3(0.0, VAULT_HEIGHT * 0.5, VAULT_HALF + 0.5), Vector3(span, VAULT_HEIGHT, 1.0), wall_color))
	root.add_child(_solid("Ceiling", Vector3(0.0, VAULT_HEIGHT + 0.5, 0.0), Vector3(span, 1.0, span), wall_color))
	# The ceiling shades the moon, so the vault has a lamp of its own.
	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.name = "Lamp"
	lamp.position = Vector3(0.0, VAULT_HEIGHT - 1.5, 0.0)
	lamp.omni_range = 30.0
	lamp.light_energy = 2.5
	lamp.light_color = Color(0.85, 0.95, 0.8)
	root.add_child(lamp)
	# Down from the ceiling's far side, across the floor, up the west wall and
	# back along the ceiling: points on the surfaces themselves.
	var curve: Curve3D = Curve3D.new()
	var points: Array[Vector3] = [
		Vector3(-6.0, 0.0, 6.0), Vector3(-6.0, 0.0, -6.0), Vector3(-VAULT_HALF, 0.0, -6.0),
		Vector3(-VAULT_HALF, VAULT_HEIGHT * 0.5, -6.0), Vector3(-VAULT_HALF, VAULT_HEIGHT, -6.0),
		Vector3(-4.0, VAULT_HEIGHT, -6.0), Vector3(4.0, VAULT_HEIGHT, -6.0), Vector3(VAULT_HALF, VAULT_HEIGHT, -6.0),
		Vector3(VAULT_HALF, VAULT_HEIGHT * 0.5, -6.0), Vector3(VAULT_HALF, 0.0, -6.0), Vector3(4.0, 0.0, 0.0),
	]
	for p: Vector3 in points:
		curve.add_point(p)
	var path: Path3D = Path3D.new()
	path.name = CRAWL_PATH
	path.curve = curve
	root.add_child(path)


# Every node below `node` belongs to `root`, so PackedScene.pack keeps it.
static func _claim(root: Node, node: Node) -> void:
	for child: Node in node.get_children():
		child.owner = root
		_claim(root, child)
