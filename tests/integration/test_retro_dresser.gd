extends TestCase
# S4.F2: RetroDresser puts the retro material on lit, opaque meshes only, takes
# it off again as authored, and follows the display settings.

var tree: SceneTree
var holder: Node3D
var dresser: RetroDresser
var _saved: Dictionary = {}
var _scale: float = 1.0
var _mode: Viewport.Scaling3DMode = Viewport.SCALING_3D_MODE_BILINEAR


func before_each() -> void:
	tree = Engine.get_main_loop() as SceneTree
	_scale = tree.root.scaling_3d_scale
	_mode = tree.root.scaling_3d_mode
	for key: String in ["display/retro_look", "display/vertex_snap"]:
		_saved[key] = SettingsService.get_value(key)
		SettingsService.set_value(key, GameSettings.default_of(key))
	holder = Node3D.new()
	tree.root.add_child(holder)
	dresser = RetroDresser.new()
	holder.add_child(dresser)


func after_each() -> void:
	holder.get_parent().remove_child(holder)
	holder.queue_free()
	for key: String in _saved:
		SettingsService.set_value(key, _saved[key])
	SettingsService.save_now()
	tree.root.scaling_3d_scale = _scale
	tree.root.scaling_3d_mode = _mode


func _box(material: Material) -> MeshInstance3D:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.material = material
	var out: MeshInstance3D = MeshInstance3D.new()
	out.mesh = mesh
	return out


func _standard(color: Color) -> StandardMaterial3D:
	var out: StandardMaterial3D = StandardMaterial3D.new()
	out.albedo_color = color
	return out


func test_markers_are_left_alone() -> void:
	var unshaded: StandardMaterial3D = _standard(Color.WHITE)
	unshaded.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var glass: StandardMaterial3D = _standard(Color.WHITE)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var glowing: StandardMaterial3D = _standard(Color.WHITE)
	glowing.emission_enabled = true
	assert_false(RetroDresser.can_dress(unshaded))
	assert_false(RetroDresser.can_dress(glass))
	assert_false(RetroDresser.can_dress(glowing))
	assert_false(RetroDresser.can_dress(null))
	assert_false(RetroDresser.can_dress(PsxMaterial.create(Color.WHITE)))
	assert_true(RetroDresser.can_dress(_standard(Color.RED)))


func test_dresses_now_and_later_and_undresses_as_authored() -> void:
	var red: MeshInstance3D = _box(_standard(Color.RED))
	holder.add_child(red)
	var override: StandardMaterial3D = _standard(Color.BLUE)
	var blue: MeshInstance3D = _box(_standard(Color.GREEN))
	blue.material_override = override
	holder.add_child(blue)
	dresser.setup(holder, 120.0)
	var on_red: ShaderMaterial = red.material_override as ShaderMaterial
	assert_not_null(on_red)
	assert_eq(on_red.get_shader_parameter(PsxMaterial.ALBEDO), Color.RED)
	assert_eq(on_red.get_shader_parameter(PsxMaterial.FADE_START), 60.0)
	assert_eq(on_red.get_shader_parameter(PsxMaterial.FADE_END), 120.0)
	var on_blue: ShaderMaterial = blue.material_override as ShaderMaterial
	assert_eq(on_blue.get_shader_parameter(PsxMaterial.ALBEDO), Color.BLUE, "the override's colour")
	var later: MeshInstance3D = _box(_standard(Color.RED))
	holder.add_child(later)
	assert_eq(later.material_override, on_red, "one material per colour")
	var outside: MeshInstance3D = _box(_standard(Color.RED))
	tree.root.add_child(outside)
	assert_null(outside.material_override, "only under the root")
	tree.root.remove_child(outside)
	outside.queue_free()
	SettingsService.set_value("display/retro_look", false)
	assert_null(red.material_override)
	assert_null(later.material_override)
	assert_eq(blue.material_override, override)
	assert_eq(tree.root.scaling_3d_scale, 1.0)
	var while_off: MeshInstance3D = _box(_standard(Color.RED))
	holder.add_child(while_off)
	assert_null(while_off.material_override)
	SettingsService.set_value("display/retro_look", true)
	assert_eq(while_off.material_override, on_red)
	assert_eq(blue.material_override, on_blue)


func test_vertex_snap_reaches_the_materials() -> void:
	var box: MeshInstance3D = _box(_standard(Color.RED))
	holder.add_child(box)
	dresser.setup(holder, 80.0)
	SettingsService.set_value("display/vertex_snap", 0.25)
	var material: ShaderMaterial = box.material_override as ShaderMaterial
	assert_eq(material.get_shader_parameter(PsxMaterial.SNAP_AMOUNT), 0.25)
	assert_eq(dresser.materials().size(), 1)


func test_leaving_takes_the_look_off() -> void:
	var box: MeshInstance3D = _box(_standard(Color.RED))
	holder.add_child(box)
	dresser.setup(holder, 80.0)
	holder.remove_child(dresser)
	assert_null(box.material_override)
	dresser.queue_free()
