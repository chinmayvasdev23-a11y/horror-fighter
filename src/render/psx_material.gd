class_name PsxMaterial
extends RefCounted
# Builds and updates materials that use psx_material.gdshader (S4.5, technical
# design 10.3). The shader holds the look; this class holds the parameter
# names, the defaults and the way settings and moves reach it. The material
# parameters from settings come from RenderSettings.psx_params().

const SHADER_PATH: String = "res://src/render/psx_material.gdshader"

const ALBEDO: StringName = &"albedo_color"
const TEXTURE: StringName = &"albedo_texture"
const USE_TEXTURE: StringName = &"use_texture"
const SNAP_RESOLUTION: StringName = &"snap_resolution"
const SNAP_AMOUNT: StringName = &"snap_amount"
const AFFINE: StringName = &"affine_mapping"
const DITHER: StringName = &"dither_strength"
const COLOR_LEVELS: StringName = &"color_levels"
const FADE_START: StringName = &"fade_start"
const FADE_END: StringName = &"fade_end"
const FADE_COLOR: StringName = &"fade_color"
const GLOW_COLOR: StringName = &"glow_color"
const GLOW_ENERGY: StringName = &"glow_energy"
const GLOW: StringName = &"glow"

static var _shader: Shader = null


static func shader() -> Shader:
	if _shader == null:
		_shader = load(SHADER_PATH) as Shader
	return _shader


# A material with the shader's defaults and the given surface colour.
static func create(color: Color, texture: Texture2D = null) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = shader()
	material.set_shader_parameter(ALBEDO, color)
	if texture != null:
		material.set_shader_parameter(TEXTURE, texture)
		material.set_shader_parameter(USE_TEXTURE, true)
	return material


# Sets every entry of `params` (parameter name -> value) on the material.
static func apply_params(material: ShaderMaterial, params: Dictionary) -> void:
	if material == null:
		return
	for key: Variant in params.keys():
		material.set_shader_parameter(StringName(key), params[key])


# The glow term: 0 adds nothing, 1 is full. `color` changes the glow colour
# when given.
static func set_glow(material: ShaderMaterial, amount: float, color: Color = Color(0.0, 0.0, 0.0, 0.0)) -> void:
	if material == null:
		return
	material.set_shader_parameter(GLOW, clampf(amount, 0.0, 1.0))
	if color.a > 0.0:
		material.set_shader_parameter(GLOW_COLOR, color)


# Every ShaderMaterial of this shader found as a mesh override or surface
# material under `root`.
static func materials_under(root: Node) -> Array[ShaderMaterial]:
	var found: Array[ShaderMaterial] = []
	_collect(root, found)
	return found


# Puts `material` on every mesh under `root` (as the override, so the meshes'
# own materials stay as they were).
static func apply_to_tree(root: Node, material: ShaderMaterial) -> void:
	if root == null:
		return
	if root is MeshInstance3D:
		(root as MeshInstance3D).material_override = material
	for child: Node in root.get_children():
		apply_to_tree(child, material)


static func _collect(node: Node, found: Array[ShaderMaterial]) -> void:
	if node is GeometryInstance3D:
		var override: ShaderMaterial = (node as GeometryInstance3D).material_override as ShaderMaterial
		if override != null and override.shader == shader() and not found.has(override):
			found.append(override)
	for child: Node in node.get_children():
		_collect(child, found)
