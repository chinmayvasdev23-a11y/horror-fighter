class_name FightStage
extends Node3D
# Everything one playable placeholder fight needs, under one node (S3.F4,
# shared with the run since S5.10): the CombatWorld, the keyboard or pad
# player, the camera, specials, the EncounterPresenter and, once the fight has
# loaded, its feel. The owner adds it to the tree, calls build(), waits a
# frame, loads the encounter through `presenter` and then calls start_feel().
# To end a fight, take the whole stage out of the tree before freeing it, so
# its CombatWorld and actors unregister before the next fight's register.

const PLAYER_START: Vector3 = Vector3(0.0, 0.0, 4.0)
const LAYER_WORLD: int = 1
const LAYER_PLAYER: int = 2
const LAYER_BOSS: int = 3

var world: CombatWorld = null
var player: CombatActor = null
var rig: CameraRig = null
var presenter: EncounterPresenter = null
# Dread Director, distortion, telegraph overlay, dread sounds and music (S4.F1),
# rumble, camera and uncanny motion and the retro look (S4.F2).
var feel: FightFeel = null


func build(attempt: int, boss_index: int = 0, run_seed: int = 0, tints: Dictionary = {}) -> void:
	world = CombatWorld.new()
	world.name = "CombatWorld"
	add_child(world)
	player = _build_player()
	rig = CameraRig.new()
	rig.name = "CameraRig"
	rig.target_path = NodePath("../Player")
	add_child(rig)
	var director: SpecialDirector = SpecialDirector.new()
	director.name = "SpecialDirector"
	add_child(director)
	var view: SpecialPresentation = SpecialPresentation.new()
	view.name = "SpecialPresentation"
	add_child(view)
	presenter = EncounterPresenter.new()
	presenter.name = "EncounterPresenter"
	presenter.attempt = attempt
	presenter.boss_index = boss_index
	presenter.run_seed = run_seed
	presenter.tints = tints
	add_child(presenter)
	view.follow(director, presenter, rig)
	var driver: PlayerInputDriver = PlayerInputDriver.new()
	driver.name = "PlayerInputDriver"
	driver.actor_path = player.get_path()
	driver.camera_rig_path = rig.get_path()
	add_child(driver)


func start_feel() -> void:
	feel = FightFeel.new()
	feel.name = "FightFeel"
	feel.music_track = PlaceholderMusic.build_track()
	feel.music_section = PlaceholderMusic.SECTION_FIGHT
	feel.camera_rig = rig
	add_child(feel)
	feel.bind(presenter, rig.camera)


func _build_player() -> CombatActor:
	var body: CharacterBody3D = CharacterBody3D.new()
	body.name = "Player"
	body.position = PLAYER_START
	body.collision_layer = 1 << (LAYER_PLAYER - 1)
	body.collision_mask = (1 << (LAYER_WORLD - 1)) | (1 << (LAYER_BOSS - 1))
	var shape: CollisionShape3D = CollisionShape3D.new()
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	shape.shape = capsule
	shape.position = Vector3(0.0, 0.9, 0.0)
	body.add_child(shape)
	add_child(body)
	var rig_parts: Dictionary = MannequinSetup.attach(body, MannequinFactory.player(), ProceduralClips.default_actions(), false)
	var actor: CombatActor = CombatActor.new()
	actor.actor_id = &"player"
	actor.is_player = true
	actor.stats = PlaceholderMoves.player_stats()
	actor.hurt_capsules = PlaceholderMoves.player_hurt_capsules()
	actor.skeleton_path = NodePath("../Mannequin/Skeleton")
	actor.socket_offsets = {&"torso": Vector3(0.0, 1.2, 0.0)}
	body.add_child(actor)
	MannequinSetup.setup_drivers(actor, rig_parts)
	actor.fighter.brain = PlayerBrain.new(PlaceholderMoves.player_moveset(), actor.combatant().defense.config)
	return actor
