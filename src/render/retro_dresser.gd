class_name RetroDresser
extends Node
# Puts the retro look (S4.5) on a scene built with ordinary materials (S4.F2):
# every mesh under `root` with an opaque, lit StandardMaterial3D gets a
# PsxMaterial of the same colour and texture as its override, and meshes added
# later (summons, arena swaps, devices) get one as they enter the tree. The
# display settings reach them: `display/retro_look` off takes the overrides off
# again (the scene looks as authored, at full resolution), `vertex_snap` scales
# the snapping and `retro_scale` sets the viewport's 3D scale
# (RenderSettings). Unshaded, transparent and glowing materials are left alone:
# they are markers that must stay readable.
#
# The distance fade runs from half of `fade_end` to `fade_end`; the fight sets
# it from the arena's fog depth so a large arena does not fade to black early.

# Set on a dressed mesh: [the material override it had before].
const META_HELD: StringName = &"retro_held"
const SETTINGS_KEYS := ["display/retro_look", "display/retro_scale", "display/vertex_snap"]

var root: Node = null
var fade_end: float = 80.0

# True while the look is on (display/retro_look).
var _look: bool = false
# [colour, texture] -> ShaderMaterial, shared between meshes of one colour.
var _materials: Dictionary = {}


func _ready() -> void:
	SettingsService.changed.connect(_on_setting_changed)
	get_tree().node_added.connect(_on_node_added)


func _exit_tree() -> void:
	if SettingsService.changed.is_connected(_on_setting_changed):
		SettingsService.changed.disconnect(_on_setting_changed)
	if get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)
	# A scene that outlives this node looks as authored again.
	if root != null and is_instance_valid(root):
		_walk(root, false)
	root = null


# Dresses everything under `scene_root` and keeps dressing what joins it.
func setup(scene_root: Node, far_fade: float) -> void:
	root = scene_root
	fade_end = maxf(far_fade, 1.0)
	refresh()


# Reads the settings again.
func refresh() -> void:
	if root == null or not is_instance_valid(root):
		return
	_look = SettingsService.get_bool("display/retro_look")
	RenderSettings.apply_to(get_viewport())
	for key: Variant in _materials.keys():
		var material: ShaderMaterial = _materials[key]
		_apply_settings(material)
	_walk(root, _look)


# The retro materials made so far (one per colour and texture).
func materials() -> Array[ShaderMaterial]:
	var out: Array[ShaderMaterial] = []
	for key: Variant in _materials.keys():
		var material: ShaderMaterial = _materials[key]
		out.append(material)
	return out


static func can_dress(material: Material) -> bool:
	var standard: StandardMaterial3D = material as StandardMaterial3D
	if standard == null:
		return false
	return standard.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED \
		and standard.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED \
		and not standard.emission_enabled


func _walk(node: Node, on: bool) -> void:
	if node is MeshInstance3D:
		if on:
			_dress(node as MeshInstance3D)
		else:
			_undress(node as MeshInstance3D)
	for child: Node in node.get_children():
		_walk(child, on)


func _dress(mesh: MeshInstance3D) -> void:
	if mesh.has_meta(META_HELD) or mesh.mesh == null or mesh.mesh.get_surface_count() != 1:
		return
	var source: Material = mesh.get_active_material(0)
	if not can_dress(source):
		return
	var standard: StandardMaterial3D = source as StandardMaterial3D
	mesh.set_meta(META_HELD, [mesh.material_override])
	mesh.material_override = _material_for(standard.albedo_color, standard.albedo_texture)


func _undress(mesh: MeshInstance3D) -> void:
	if not mesh.has_meta(META_HELD):
		return
	var held: Array = mesh.get_meta(META_HELD)
	mesh.material_override = held[0] as Material
	mesh.remove_meta(META_HELD)


func _material_for(color: Color, texture: Texture2D) -> ShaderMaterial:
	var key: Array = [color, texture]
	var material: ShaderMaterial = _materials.get(key, null) as ShaderMaterial
	if material == null:
		material = PsxMaterial.create(color, texture)
		_apply_settings(material)
		_materials[key] = material
	return material


func _apply_settings(material: ShaderMaterial) -> void:
	PsxMaterial.apply_params(material, RenderSettings.psx_params())
	PsxMaterial.apply_params(material, {PsxMaterial.FADE_START: fade_end * 0.5, PsxMaterial.FADE_END: fade_end})


func _on_node_added(node: Node) -> void:
	if _look and node is MeshInstance3D and root != null and is_instance_valid(root) and root.is_ancestor_of(node):
		_dress(node as MeshInstance3D)


func _on_setting_changed(key: String, _value: Variant) -> void:
	if SETTINGS_KEYS.has(key):
		refresh()
