class_name ClimbDemo
extends Node3D
# A small arena for climbing in the fight (S3.13b), used by the integration
# test and the `climb` capture: a box colossus walks a looping motion track
# (driven through CombatActor.external_motion), with a climbable back, a rest
# spot on its head, a weak point on the back, and a SHAKE_OFF window in the
# track. The player is a capsule whose PlayerBrain the caller drives through
# `player_brain.intent` (no input driver). The camera follows the player and
# tilts with the climbed zone.

const LAYER_WORLD: int = 1
const LAYER_PLAYER: int = 2
const LAYER_BOSS: int = 3
const TRACK_LENGTH: float = 8.0
const SHAKE_START: float = 5.0
const SHAKE_STRENGTH: float = 2.5
const PLAYER_START: Vector3 = Vector3(0.0, 0.0, 2.0)

var world: CombatWorld
var player_body: CharacterBody3D
var player_actor: CombatActor
var player_brain: PlayerBrain
var colossus_body: CharacterBody3D
var colossus_actor: CombatActor
var boss_brain: BossBrain
var rig: CameraRig
var back: ClimbZoneDef
var head: ClimbZoneDef
# Where the walk stopped when a hit staggered the colossus; it walks on from
# there once the stagger ends (a hit's hitstun ends a track, S3.5).
var _resume_at: float = -1.0


func _ready() -> void:
	_build_environment()
	_box(self, "Floor", Vector3(0.0, -0.5, -10.0), Vector3(60.0, 1.0, 60.0), Color(0.12, 0.11, 0.1), true)
	world = CombatWorld.new()
	world.name = "CombatWorld"
	add_child(world)
	_build_colossus()
	_build_player()
	rig = CameraRig.new()
	rig.name = "CameraRig"
	rig.target_path = player_body.get_path()
	rig.distance = 5.5
	add_child(rig)
	world.climbing.attached.connect(_on_attached)
	world.climbing.detached.connect(_on_detached)
	_register.call_deferred()


func _register() -> void:
	# Actors register deferred in their _ready; climbing hooks up after them.
	await get_tree().physics_frame
	world.add_climbable(colossus_actor)
	world.add_climber(player_actor, player_brain.climb)
	boss_brain.play_track(&"walk")
	boss_brain.track_ended.connect(_on_track_ended)


func _on_track_ended(_track: MotionTrackDef) -> void:
	_resume_at = boss_brain.track_player.time


func _physics_process(_delta: float) -> void:
	if _resume_at < 0.0 or boss_brain.state == BossBrain.State.TRACK:
		return
	var c: Combatant = colossus_actor.combatant()
	if c.can_act() and not c.executor.is_running() and boss_brain.play_track(&"walk", -1, _resume_at):
		_resume_at = -1.0


func _build_colossus() -> void:
	colossus_body = CharacterBody3D.new()
	colossus_body.name = "Colossus"
	colossus_body.collision_layer = 1 << (LAYER_BOSS - 1)
	colossus_body.collision_mask = 0
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(3.0, 8.0, 2.0)
	shape.shape = box
	shape.position = Vector3(0.0, 4.0, 0.0)
	colossus_body.add_child(shape)
	add_child(colossus_body)
	var dark: Color = Color(0.4, 0.1, 0.1)
	_box(colossus_body, "Torso", Vector3(0.0, 4.0, 0.0), Vector3(3.0, 8.0, 2.0), dark, false)
	_box(colossus_body, "Head", Vector3(0.0, 8.6, 0.0), Vector3(1.4, 1.2, 1.4), dark.lightened(0.15), false)
	_box(colossus_body, "WeakPoint", Vector3(0.0, 5.75, 1.0), Vector3(0.6, 1.5, 0.1), Color(0.9, 0.75, 0.2), false)
	# The back: the +Z face, a climber's origin 0.35 m off the surface.
	back = ClimbZoneDef.new()
	back.zone_id = &"back"
	back.bone = &"spine"
	back.offset = Vector3(0.0, 4.0, 1.0)
	back.half_extents = Vector3(1.3, 3.8, 0.35)
	back.grip_cost = 8.0
	back.connects = PackedStringArray(["head"])
	back.weak_point_region = &"weak"
	head = ClimbZoneDef.new()
	head.zone_id = &"head"
	head.bone = &"head"
	head.offset = Vector3(0.0, 8.6, 0.7)
	head.half_extents = Vector3(0.6, 0.5, 0.35)
	head.grip_cost = 8.0
	head.rest_spot = true
	var body_capsule: HurtCapsuleDef = HurtCapsuleDef.new()
	body_capsule.region_id = &"body"
	body_capsule.point_a = Vector3(0.0, 1.0, 0.0)
	body_capsule.point_b = Vector3(0.0, 7.5, 0.0)
	body_capsule.radius = 1.1
	var weak: HurtCapsuleDef = HurtCapsuleDef.new()
	weak.region_id = &"weak"
	weak.point_a = Vector3(0.0, 5.0, 0.9)
	weak.point_b = Vector3(0.0, 6.5, 0.9)
	weak.radius = 0.35
	weak.damage_mult = 2.0
	weak.priority = 10
	colossus_actor = CombatActor.new()
	colossus_actor.name = "CombatActor"
	colossus_actor.actor_id = &"colossus"
	colossus_actor.team = 1
	colossus_actor.stats = PlaceholderMoves.dummy_stats()
	var capsules: Array[HurtCapsuleDef] = [body_capsule, weak]
	colossus_actor.hurt_capsules = capsules
	var zones: Array[ClimbZoneDef] = [back, head]
	colossus_actor.climb_zones = zones
	colossus_actor.external_motion = true
	colossus_actor.scale_tier = BossDefinition.ScaleTier.XL
	colossus_body.add_child(colossus_actor)
	boss_brain = BossBrain.new(_colossus_definition(), DeterministicRng.new(31))
	colossus_actor.fighter.brain = boss_brain


func _colossus_definition() -> BossDefinition:
	var d: BossDefinition = BossDefinition.new()
	var track: MotionTrackDef = MotionTrackDef.new()
	track.track_id = &"walk"
	track.length = TRACK_LENGTH
	track.loop = true
	# A slow walk away from the start, turning a little to the right.
	var path: Curve3D = Curve3D.new()
	path.add_point(Vector3.ZERO)
	path.add_point(Vector3(0.6, 0.0, -2.0))
	path.add_point(Vector3(2.0, 0.0, -4.0))
	track.root_path = path
	var shake: MotionWindowDef = MotionWindowDef.new()
	shake.kind = MotionWindowDef.Kind.SHAKE_OFF
	shake.start = SHAKE_START
	shake.end = SHAKE_START + 0.3
	shake.shake_strength = SHAKE_STRENGTH
	track.windows.append(shake)
	d.motion_tracks.append(track)
	return d


func _build_player() -> void:
	player_body = CharacterBody3D.new()
	player_body.name = "Player"
	player_body.transform = Transform3D(Basis.looking_at(Vector3(0.0, 0.0, -1.0)), PLAYER_START)
	player_body.collision_layer = 1 << (LAYER_PLAYER - 1)
	player_body.collision_mask = (1 << (LAYER_WORLD - 1)) | (1 << (LAYER_BOSS - 1))
	player_body.floor_snap_length = 0.3
	var shape: CollisionShape3D = CollisionShape3D.new()
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	shape.shape = capsule
	shape.position = Vector3(0.0, 0.9, 0.0)
	player_body.add_child(shape)
	var visual: MeshInstance3D = MeshInstance3D.new()
	visual.name = "Visual"
	var mesh: CapsuleMesh = CapsuleMesh.new()
	mesh.radius = 0.35
	mesh.height = 1.8
	visual.mesh = mesh
	visual.position = Vector3(0.0, 0.9, 0.0)
	visual.material_override = _material(Color(0.85, 0.82, 0.76))
	player_body.add_child(visual)
	add_child(player_body)
	player_actor = CombatActor.new()
	player_actor.name = "CombatActor"
	player_actor.actor_id = &"player"
	player_actor.is_player = true
	player_actor.stats = PlaceholderMoves.player_stats()
	player_actor.hurt_capsules = PlaceholderMoves.player_hurt_capsules()
	player_body.add_child(player_actor)
	player_brain = PlayerBrain.new(PlaceholderMoves.player_moveset(), player_actor.combatant().defense.config)
	player_actor.fighter.brain = player_brain


func _on_attached(climber_id: StringName, _owner_id: StringName, _zone_id: StringName) -> void:
	if climber_id == &"player":
		rig.set_climb_frame(_climb_up, _climb_face)


func _on_detached(climber_id: StringName, _owner_id: StringName, _reason: ClimbCoordinator.DetachReason) -> void:
	if climber_id == &"player":
		rig.clear_climb_frame()


func _climb_up() -> Vector3:
	return world.climbing.climbed_zone_world(&"player").basis.y


# The climber faces into the zone's +Z face (S3.F3b: the rig turns behind them).
func _climb_face() -> Vector3:
	return -world.climbing.climbed_zone_world(&"player").basis.z


func _build_environment() -> void:
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.02, 0.03)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.3, 0.38)
	env.ambient_light_energy = 0.8
	var we: WorldEnvironment = WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.name = "Moon"
	sun.rotation_degrees = Vector3(-50.0, 30.0, 0.0)
	sun.light_energy = 0.8
	sun.shadow_enabled = true
	add_child(sun)


func _box(parent: Node, box_name: String, at: Vector3, size: Vector3, color: Color, solid: bool) -> void:
	var mesh_instance: MeshInstance3D = MeshInstance3D.new()
	mesh_instance.name = box_name
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	mesh_instance.material_override = _material(color)
	mesh_instance.position = at
	if not solid:
		parent.add_child(mesh_instance)
		return
	var body: StaticBody3D = StaticBody3D.new()
	body.name = box_name
	body.collision_layer = 1 << (LAYER_WORLD - 1)
	body.position = at
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box_shape: BoxShape3D = BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	body.add_child(shape)
	mesh_instance.position = Vector3.ZERO
	body.add_child(mesh_instance)
	parent.add_child(body)


func _material(color: Color) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.9
	return m
