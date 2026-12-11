class_name PsxGlowBinding
extends Node
# Thin node: each frame it asks GlowDriver what the actor's running move shows
# and sets it on the retro materials. Cosmetic only (D-12). The materials are
# the ones found under `body` when bind() is called, plus any added by hand.

var actor: CombatActor
var base_glow: float = 0.0
var _materials: Array[ShaderMaterial] = []


func bind(combat_actor: CombatActor, body: Node, base: float = 0.0) -> void:
	actor = combat_actor
	base_glow = base
	_materials = PsxMaterial.materials_under(body)


func add_material(material: ShaderMaterial) -> void:
	if material != null and not _materials.has(material):
		_materials.append(material)


func _process(_delta: float) -> void:
	if actor == null:
		return
	var reduced: bool = SettingsService.get_bool("comfort/flash_reduction")
	var amount: float = GlowDriver.value(actor.combatant().executor, base_glow, reduced)
	for material: ShaderMaterial in _materials:
		PsxMaterial.set_glow(material, amount)
