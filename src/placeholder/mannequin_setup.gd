class_name MannequinSetup
extends RefCounted
# Wires a placeholder mannequin into a fighter body (S2.10): modifiers on the
# skeleton in order (dead blend, reaction layer, then the uncanny layers for
# bosses), an AnimationPlayer holding the procedural clip library, and an
# AnimationDriver. The caller runs driver.setup(actor, player, skeleton) once
# the CombatActor exists (setup_drivers() does it for every driver).
# Version 2 (D-34, S2.3, S2.7): floating bodies use the hover clips; each
# arm group of a many-armed body gets its own AnimationPlayer and driver
# ("arm_drivers"), and the body's library leaves those arms out. scale_tier
# reaches every driver so reactions scale with the boss's size.

const CHEST_NECK := ["chest", "neck"]
const TREMOR_BONES := ["head", "hand_l"]
const SNAP_BONES := ["head", "neck", "forearm_l"]


static func attach(body: Node3D, mannequin: Node3D, actions: Array[ActionDefinition], uncanny: bool, scale_tier: BossDefinition.ScaleTier = BossDefinition.ScaleTier.S) -> Dictionary:
	mannequin.name = "Mannequin"
	body.add_child(mannequin)
	var skeleton: Skeleton3D = MannequinFactory.skeleton_of(mannequin)
	var dead_blend: DeadBlendModifier = DeadBlendModifier.new()
	dead_blend.name = "DeadBlend"
	skeleton.add_child(dead_blend)
	var reaction: ReactionLayerModifier = ReactionLayerModifier.new()
	reaction.name = "ReactionLayer"
	skeleton.add_child(reaction)
	# Giants and colossi: leg IK (or the serpent chain) and the angular limit
	# go after the reaction layer and before the uncanny layers (TD 8.1).
	var body_type: BossDefinition.BodyType = MannequinFactory.body_type_of(mannequin)
	var giant_parts: Dictionary = {}
	if body_type == BossDefinition.BodyType.GIANT or body_type == BossDefinition.BodyType.COLOSSUS:
		giant_parts = GiantRigBuilder.setup(mannequin, false)
	if uncanny:
		var breath: BreathDriftModifier = BreathDriftModifier.new()
		breath.name = "BreathDrift"
		breath.bones = PackedStringArray(CHEST_NECK)
		skeleton.add_child(breath)
		var tremor: TremorModifier = TremorModifier.new()
		tremor.name = "Tremor"
		tremor.bones = PackedStringArray(TREMOR_BONES)
		skeleton.add_child(tremor)
		var hold: StepHoldModifier = StepHoldModifier.new()
		hold.name = "StepHold"
		var hold_bones: PackedStringArray = PackedStringArray()
		for bone_name: String in MannequinRig.bone_names():
			if bone_name != "pelvis":
				hold_bones.append(bone_name)
		hold.bones = hold_bones
		skeleton.add_child(hold)
		var snap: SnapModifier = SnapModifier.new()
		snap.name = "Snap"
		snap.bones = PackedStringArray(SNAP_BONES)
		skeleton.add_child(snap)
	var groups: Array[ArmGroupDef] = MannequinFactory.arm_group_defs(mannequin)
	var arm_bones: PackedStringArray = PackedStringArray()
	for g: ArmGroupDef in groups:
		arm_bones.append_array(g.bones)
	var player: AnimationPlayer = AnimationPlayer.new()
	player.name = "AnimationPlayer"
	mannequin.add_child(player)
	player.root_node = NodePath("..")
	var crawler: bool = body_type == BossDefinition.BodyType.LONG_LIMBED
	player.add_animation_library(&"", ProceduralClips.build_library_for(skeleton, actions, arm_bones, crawler))
	var driver: AnimationDriver = AnimationDriver.new()
	driver.name = "AnimationDriver"
	driver.scale_tier = scale_tier
	driver.hovering = body_type == BossDefinition.BodyType.FLOATING_ROBED
	body.add_child(driver)
	var arm_drivers: Array[AnimationDriver] = []
	var arm_players: Array[AnimationPlayer] = []
	for g: ArmGroupDef in groups:
		var arm_player: AnimationPlayer = AnimationPlayer.new()
		arm_player.name = "ArmPlayer_%s" % g.group_id
		mannequin.add_child(arm_player)
		arm_player.root_node = NodePath("..")
		arm_player.add_animation_library(&"", ProceduralClips.build_arm_library(actions, g.bones, g.side))
		var arm_driver: AnimationDriver = AnimationDriver.new()
		arm_driver.name = "ArmDriver_%s" % g.group_id
		arm_driver.arm_group = g.group_id
		body.add_child(arm_driver)
		arm_drivers.append(arm_driver)
		arm_players.append(arm_player)
	var limb_ik: SurfaceLimbIKModifier = null
	if crawler:
		# Hands and feet find the floor, wall or ceiling under them (S2.10).
		limb_ik = SurfaceLimbIKModifier.new()
		limb_ik.name = "SurfaceLimbIK"
		limb_ik.roots = PackedStringArray(["thigh_l", "thigh_r", "upper_arm_l", "upper_arm_r"])
		limb_ik.mids = PackedStringArray(["shin_l", "shin_r", "forearm_l", "forearm_r"])
		limb_ik.tips = PackedStringArray(["foot_l", "foot_r", "hand_l", "hand_r"])
		var poles: Array[bool] = [true, true, false, false]
		limb_ik.pole_forward = poles
		limb_ik.active = false
		skeleton.add_child(limb_ik)
		skeleton.move_child(limb_ik, reaction.get_index() + 1)
	return {"skeleton": skeleton, "player": player, "driver": driver, "dead_blend": dead_blend, "reaction": reaction, "arm_drivers": arm_drivers, "arm_players": arm_players, "giant": giant_parts, "limb_ik": limb_ik}


# Binds the body driver and every arm driver to the actor.
static func setup_drivers(actor: CombatActor, rig_parts: Dictionary) -> void:
	var skeleton: Skeleton3D = rig_parts["skeleton"]
	var driver: AnimationDriver = rig_parts["driver"]
	var player: AnimationPlayer = rig_parts["player"]
	driver.setup(actor, player, skeleton)
	var arm_drivers: Array[AnimationDriver] = rig_parts["arm_drivers"]
	var arm_players: Array[AnimationPlayer] = rig_parts["arm_players"]
	for i: int in arm_drivers.size():
		arm_drivers[i].setup(actor, arm_players[i], skeleton)
