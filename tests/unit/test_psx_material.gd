extends TestCase
# S4.5: the retro material's parameters, the render setup from settings and
# the glow term driven by telegraphs.

const UNIFORMS := [
	"albedo_color", "albedo_texture", "use_texture", "snap_resolution", "snap_amount",
	"affine_mapping", "dither_strength", "color_levels", "fade_start", "fade_end",
	"fade_color", "glow_color", "glow_energy", "glow",
]


func _action(glow: bool, lead: float = 0.4, first_active: float = 0.6) -> ActionDefinition:
	var a: ActionDefinition = ActionDefinition.new()
	a.action_id = &"lunge"
	a.total_duration = 1.2
	var w: ActiveWindow = ActiveWindow.new()
	w.start = first_active
	w.end = first_active + 0.1
	a.active_windows.append(w)
	var cue: TelegraphCue = TelegraphCue.new()
	cue.lead_time = lead
	cue.glow = glow
	a.telegraph = cue
	return a


func test_shader_loads_and_declares_every_parameter() -> void:
	var shader: Shader = PsxMaterial.shader()
	assert_not_null(shader)
	assert_eq(shader.get_mode(), Shader.MODE_SPATIAL)
	var code: String = shader.code
	for name_: String in UNIFORMS:
		assert_true(code.contains("uniform") and code.contains(name_), "shader code has " + name_)
	assert_false(code.contains("ALPHA ="), "writing ALPHA would make the material transparent")
	# The constants name the shader's own parameters.
	for const_name: StringName in [PsxMaterial.ALBEDO, PsxMaterial.SNAP_AMOUNT, PsxMaterial.GLOW, PsxMaterial.COLOR_LEVELS]:
		assert_true(UNIFORMS.has(String(const_name)), String(const_name))


func test_create_and_apply_params() -> void:
	var material: ShaderMaterial = PsxMaterial.create(Color(0.2, 0.4, 0.6))
	assert_eq(material.shader, PsxMaterial.shader())
	var color: Color = material.get_shader_parameter(PsxMaterial.ALBEDO)
	assert_almost(color.g, 0.4)
	PsxMaterial.apply_params(material, {PsxMaterial.SNAP_AMOUNT: 0.25, PsxMaterial.DITHER: 0.0})
	var snap: float = material.get_shader_parameter(PsxMaterial.SNAP_AMOUNT)
	assert_almost(snap, 0.25)
	PsxMaterial.apply_params(null, {})


func test_glow_is_clamped_and_colour_optional() -> void:
	var material: ShaderMaterial = PsxMaterial.create(Color.WHITE)
	PsxMaterial.set_glow(material, 3.0)
	var amount: float = material.get_shader_parameter(PsxMaterial.GLOW)
	assert_almost(amount, 1.0)
	PsxMaterial.set_glow(material, -1.0, Color(1.0, 0.0, 0.0, 1.0))
	amount = material.get_shader_parameter(PsxMaterial.GLOW)
	assert_almost(amount, 0.0)
	var glow_color: Color = material.get_shader_parameter(PsxMaterial.GLOW_COLOR)
	assert_almost(glow_color.r, 1.0)
	assert_almost(glow_color.g, 0.0)


func test_apply_to_tree_and_materials_under() -> void:
	var root: Node3D = Node3D.new()
	var a: MeshInstance3D = MeshInstance3D.new()
	var b: MeshInstance3D = MeshInstance3D.new()
	root.add_child(a)
	a.add_child(b)
	var material: ShaderMaterial = PsxMaterial.create(Color.RED)
	PsxMaterial.apply_to_tree(root, material)
	assert_eq(a.material_override, material)
	assert_eq(b.material_override, material)
	var found: Array[ShaderMaterial] = PsxMaterial.materials_under(root)
	assert_eq(found.size(), 1, "one shared material is listed once")
	root.free()


func test_look_off_means_full_resolution_and_no_effects() -> void:
	assert_almost(RenderSettings.scale_for(false, 0.5), 1.0)
	assert_almost(RenderSettings.scale_for(true, 0.5), 0.5)
	assert_almost(RenderSettings.scale_for(true, 0.05), 0.2)
	var off: Dictionary = RenderSettings.psx_params_for(false, 1.0)
	var off_snap: float = off[PsxMaterial.SNAP_AMOUNT]
	var off_dither: float = off[PsxMaterial.DITHER]
	var off_levels: float = off[PsxMaterial.COLOR_LEVELS]
	assert_almost(off_snap, 0.0)
	assert_almost(off_dither, 0.0)
	assert_almost(off_levels, 0.0)


func test_vertex_snap_setting_scales_only_the_snapping() -> void:
	var half: Dictionary = RenderSettings.psx_params_for(true, 0.5)
	var snap: float = half[PsxMaterial.SNAP_AMOUNT]
	var dither: float = half[PsxMaterial.DITHER]
	assert_almost(snap, 0.5)
	assert_almost(dither, RenderSettings.DITHER_STRENGTH)
	var clamped: Dictionary = RenderSettings.psx_params_for(true, 4.0)
	var clamped_snap: float = clamped[PsxMaterial.SNAP_AMOUNT]
	assert_almost(clamped_snap, 1.0)


func test_settings_have_the_new_keys() -> void:
	assert_true(GameSettings.has_key("display/retro_look"))
	assert_true(GameSettings.has_key("display/vertex_snap"))
	var s: GameSettings = GameSettings.new()
	assert_true(s.get_bool("display/retro_look"))
	assert_almost(s.get_float("display/vertex_snap"), 1.0)
	s.set_value("display/vertex_snap", 2.0)
	assert_almost(s.get_float("display/vertex_snap"), 1.0)


func test_apply_to_uses_the_settings() -> void:
	var viewport: SubViewport = SubViewport.new()
	RenderSettings.apply_to(viewport)
	assert_eq(viewport.scaling_3d_mode, Viewport.SCALING_3D_MODE_NEAREST)
	assert_almost(viewport.scaling_3d_scale, SettingsService.get_float("display/retro_scale"))
	RenderSettings.apply_to(null)
	viewport.free()


func test_glow_rises_through_the_telegraph() -> void:
	var a: ActionDefinition = _action(true, 0.4, 0.6)
	assert_almost(GlowDriver.telegraph_glow(a, 0.0), 0.0, 0.0001, "before the telegraph")
	assert_almost(GlowDriver.telegraph_glow(a, 0.2), 0.0, 0.0001, "at its start")
	assert_almost(GlowDriver.telegraph_glow(a, 0.4), 0.5, 0.0001, "halfway")
	assert_almost(GlowDriver.telegraph_glow(a, 0.6), 1.0, 0.0001, "at the first active frame")
	assert_almost(GlowDriver.telegraph_glow(a, 0.7), 0.5, 0.0001, "fading out")
	assert_almost(GlowDriver.telegraph_glow(a, 0.9), 0.0, 0.0001, "gone after the fade")


func test_moves_without_glow_add_nothing() -> void:
	var a: ActionDefinition = _action(false)
	for t: float in [0.0, 0.3, 0.5, 0.6, 0.7]:
		assert_almost(GlowDriver.telegraph_glow(a, t), 0.0)
	a.telegraph = null
	assert_almost(GlowDriver.telegraph_glow(a, 0.5), 0.0)
	assert_almost(GlowDriver.telegraph_glow(null, 0.5), 0.0)
	var no_active: ActionDefinition = _action(true)
	no_active.active_windows.clear()
	assert_almost(GlowDriver.telegraph_glow(no_active, 0.5), 0.0)


func test_value_combines_base_executor_and_comfort_cap() -> void:
	assert_almost(GlowDriver.value(null), 0.0)
	assert_almost(GlowDriver.value(null, 0.3), 0.3)
	var ex: ActionExecutor = ActionExecutor.new()
	assert_almost(GlowDriver.value(ex, 0.3), 0.3, 0.0001, "idle executor shows the base glow only")
	ex.start(_action(true, 0.4, 0.6))
	ex.time = 0.6
	assert_almost(GlowDriver.value(ex, 0.3), 1.0, 0.0001, "the telegraph beats a lower base")
	assert_almost(GlowDriver.value(ex, 0.3, true), GlowDriver.REDUCED_CAP, 0.0001, "flash reduction caps it")
	ex.time = 0.0
	assert_almost(GlowDriver.value(ex, 0.8), 0.8, 0.0001, "a higher base stays")
