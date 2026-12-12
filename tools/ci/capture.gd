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
	# capture.sh runs the bot fights (fight_*) in their own launch.
	var only: String = ""
	var skip: String = ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--only-prefix="):
			only = arg.substr(14)
		elif arg.begins_with("--skip-prefix="):
			skip = arg.substr(14)
	if wanted.is_empty():
		for scenario_name: String in all_scenarios():
			if (only == "" or scenario_name.begins_with(only)) and (skip == "" or not scenario_name.begins_with(skip)):
				wanted.append(scenario_name)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	for name_: String in wanted:
		if not has_method("_scenario_" + name_):
			print("capture: unknown scenario %s (known: %s)" % [name_, ", ".join(all_scenarios())])
			continue
		_scenario = name_
		_count = 0
		await call("_scenario_" + name_)
		# A fight's retro look (S4.F2) sets the viewport's 3D scale.
		get_viewport().scaling_3d_scale = 1.0
		get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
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
# Climbing in the fight (S3.13b): the player grabs the back of a walking box
# colossus, climbs, stabs the weak point (yellow), and is thrown by the
# track's shake window.
func physics(n: int) -> void:
	for i: int in n:
		await get_tree().physics_frame


func _scenario_climb() -> void:
	var demo: ClimbDemo = ClimbDemo.new()
	add_child(demo)
	await physics(10)
	await frames(5)
	await shot("approach")
	demo.player_brain.intent.press(InputActions.INTERACT)
	await physics(10)
	print("capture: climb grabbed %s at %s" % [str(demo.player_brain.climb.climbing), str(demo.player_body.global_position)])
	await shot("grabbed")
	demo.player_brain.intent.move = Vector2(0.0, 1.0)
	await physics(135)
	# Sideways over the weak point (the grab lands where the player stood).
	var state: ClimbState = demo.world.climbing.climb_state(&"player")
	for i: int in 60:
		if absf(state.local.x) < 0.05:
			break
		demo.player_brain.intent.move = Vector2(-signf(state.local.x) * 0.5, 0.0)
		await physics(1)
	demo.player_brain.intent.move = Vector2.ZERO
	await physics(10)
	print("capture: climb at %s, grip %.0f%%, colossus at %s" % [str(demo.player_body.global_position), demo.player_brain.climb.grip_fraction * 100.0, str(demo.colossus_body.global_position)])
	await shot("climbing")
	var hits: Array[HitResult] = []
	demo.world.hit_resolved.connect(func(r: HitResult) -> void: hits.append(r))
	demo.player_brain.intent.press(InputActions.ATTACK_LIGHT)
	await physics(22)
	await shot("stab")
	await physics(20)
	print("capture: climb stab hits %s" % str(hits.map(func(r: HitResult) -> String: return "%s/%s" % [r.defender_id, r.region_id])))
	var t: int = 0
	while demo.player_brain.climb.climbing and t < 200:
		await physics(1)
		t += 1
	await physics(8)
	print("capture: climb thrown after %d more frames at track time %.2f, player at %s" % [t, demo.boss_brain.track_player.time, str(demo.player_body.global_position)])
	await shot("thrown")
	await physics(80)
	print("capture: climb landed %s at %s" % [str(demo.player_body.is_on_floor()), str(demo.player_body.global_position)])
	await shot("landed")
	await close(demo)


# Lock-point specials (S3.7c): on the box colossus of the climb demo, made a
# giant with two lock points (ankle and weak point). From the ground the
# player is placed facing the ankle and the colossus is not moved; from the
# climb the player locks the weak point, keeps its grip and stays on the back.
func _scenario_lock_point() -> void:
	var demo: ClimbDemo = ClimbDemo.new()
	add_child(demo)
	await physics(10)
	var colossus: CombatActor = demo.colossus_actor
	colossus.combatant().stats.mass_class = CombatantStats.MassClass.GIANT
	colossus.socket_offsets = {&"ankle": Vector3(0.6, 0.6, 1.0), &"weak": Vector3(0.0, 5.75, 1.0)}
	var ankle: LockOnSocket = LockOnSocket.new()
	ankle.socket = &"ankle"
	ankle.lower_limb = true
	var weak: LockOnSocket = LockOnSocket.new()
	weak.socket = &"weak"
	var sockets: Array[LockOnSocket] = [ankle, weak]
	colossus.lock_on_sockets = sockets
	# Cyan cubes mark the two lock points.
	for at: Vector3 in [Vector3(0.6, 0.6, 1.0), Vector3(0.0, 5.75, 1.0)]:
		var mark: MeshInstance3D = MeshInstance3D.new()
		var cube: BoxMesh = BoxMesh.new()
		cube.size = Vector3(0.3, 0.3, 0.3)
		mark.mesh = cube
		var lit: StandardMaterial3D = StandardMaterial3D.new()
		lit.albedo_color = Color(0.2, 0.9, 1.0)
		lit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mark.material_override = lit
		mark.position = at + Vector3(0.0, 0.0, 0.1)
		demo.colossus_body.add_child(mark)
	var director: SpecialDirector = SpecialDirector.new()
	director.read_input = false
	demo.add_child(director)
	director.bind(demo.world)
	var mine: SpecialDefinition = _capture_special(&"lock_point_special")
	mine.lock_point_target = true
	director.register_special(&"player", mine)
	var events: Array = []
	director.runner.lock_started.connect(func(_a: StringName, _v: StringName, _s: CinematicSequence) -> void: events.append("lock"))
	director.runner.burst_landed.connect(func(_a: StringName, _v: StringName, _hp: float) -> void: events.append("burst"))
	# From the ground: 2.8 m in front of the colossus, a little to the side.
	var cx: Transform3D = demo.colossus_body.global_transform
	demo.player_actor.teleport(Transform3D(cx.basis.orthonormalized(), cx * Vector3(-0.3, 0.0, 2.8)))
	await physics(4)
	await shot("ground_before")
	var colossus_at: Vector3 = demo.colossus_body.global_position
	demo.player_actor.combatant().meter.add_flat(100.0)
	demo.player_actor.combatant().start_action(mine.opener)
	for i: int in 90:
		await physics(1)
		if director.runner.is_locked():
			break
	await physics(2)
	var socket: StringName = director.runner.stage.lock_point_socket if director.runner.stage != null else &""
	var ankle_at: Vector3 = colossus.socket_world(&"ankle")
	var flat: Vector3 = Vector3(ankle_at.x - demo.player_body.global_position.x, 0.0, ankle_at.z - demo.player_body.global_position.z)
	print("capture: lock_point ground %s on %s, player %.2f m from the ankle, colossus moved %.2f m (it walks its track)" % [str(events), socket, flat.length(), demo.colossus_body.global_position.distance_to(colossus_at)])
	await shot("ground_locked")
	# The same moment from straight above (the colossus's +Z face down the
	# screen): player, ankle cube and colossus in one view.
	var follow: Camera3D = get_viewport().get_camera_3d()
	var top: Vector3 = demo.colossus_body.global_transform * Vector3(0.0, 14.0, 2.0)
	var side: Camera3D = Camera3D.new()
	demo.add_child(side)
	side.global_transform = Transform3D(demo.colossus_body.global_transform.basis.orthonormalized() * Basis(Vector3.RIGHT, -PI / 2.0), top)
	side.make_current()
	await shot("ground_locked_above")
	side.queue_free()
	if follow != null:
		follow.make_current()
	while director.runner.is_locked():
		await physics(1)
	await physics(20)
	print("capture: lock_point ground exit, colossus hp %.0f / %.0f" % [colossus.combatant().health.hp, colossus.combatant().health.max_hp])
	# From the climb: grab the back, climb to the weak point, open.
	events.clear()
	demo.player_brain.intent.press(InputActions.INTERACT)
	await physics(10)
	demo.player_brain.intent.move = Vector2(0.0, 1.0)
	await physics(110)
	demo.player_brain.intent.move = Vector2.ZERO
	await physics(4)
	var state: ClimbState = demo.world.climbing.climb_state(&"player")
	print("capture: lock_point climbing %s at %s, grip %.0f%%" % [str(demo.player_brain.climb.climbing), str(demo.player_body.global_position), state.grip_fraction() * 100.0])
	await shot("climbing")
	demo.player_actor.combatant().meter.add_flat(100.0)
	demo.player_actor.combatant().start_action(mine.opener)
	for i: int in 60:
		await physics(1)
		if director.runner.is_locked() or not events.is_empty():
			break
	await physics(2)
	var grip_at_lock: float = state.grip_fraction()
	socket = director.runner.stage.lock_point_socket if director.runner.stage != null else &""
	print("capture: lock_point climb %s on %s, player at %s" % [str(events), socket, str(demo.player_body.global_position)])
	await shot("climb_locked")
	while director.runner.is_locked():
		await physics(1)
	await physics(4)
	print("capture: lock_point climb exit, still climbing %s on %s, grip %.0f%% (at the lock %.0f%%)" % [str(demo.player_brain.climb.climbing), demo.world.climbing.climbed_body(&"player"), state.grip_fraction() * 100.0, grip_at_lock * 100.0])
	await shot("climb_after")
	await close(demo)


# The pair coordinator (S3.7e): a side view of the player's special with the
# contacts on (the arm reaches for the dummy's torso, the heads turn to each
# other), the same moment with the arm IK off, then an abort with the dummy
# lifted 0.8 m by hand: both drop to the floor and cut into recovery clips.
func _scenario_pair() -> void:
	var stage: Node3D = Node3D.new()
	add_child(stage)
	_plain_arena(stage)
	var world: CombatWorld = CombatWorld.new()
	stage.add_child(world)
	var player: CombatActor = _standing_actor(stage, Vector3(0.0, 0.0, 1.5), &"player", 0, PlaceholderMoves.player_stats())
	var brain: PlayerBrain = PlayerBrain.new(PlaceholderMoves.player_moveset(), player.combatant().defense.config)
	player.fighter.brain = brain
	var theirs: SpecialDefinition = PlaceholderMoves.dummy_special()
	var dummy: CombatActor = _casting_dummy(stage, Vector3(0.0, 0.0, -1.2), theirs.opener)
	var director: SpecialDirector = SpecialDirector.new()
	director.read_input = false
	stage.add_child(director)
	director.bind(world)
	var view: SpecialPresentation = SpecialPresentation.new()
	stage.add_child(view)
	view.bind(director)
	view.register_player(player)
	var camera: Camera3D = look_from(stage, Vector3(4.2, 1.6, 0.4), Vector3(0.0, 1.1, 0.4))
	var mine: SpecialDefinition = brain.moveset.special
	await physics(30)
	for run: int in 2:
		player.teleport(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 1.5)))
		dummy.teleport(Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.0, -1.2)))
		await physics(20)
		player.combatant().meter.add_flat(100.0)
		player.combatant().start_action(mine.opener)
		await _until_lock(director)
		await physics(24)
		camera.look_at_from_position(Vector3(4.2, 1.6, director.runner.stage.combat_anchor.origin.z - 0.8), director.runner.stage.combat_anchor.origin + Vector3(0.0, 1.1, -0.8), Vector3.UP)
		await frames(2)
		var torso: Vector3 = dummy.socket_world(&"torso")
		var hand_on: float = player.sockets().bone_transform(&"hand_r").origin.distance_to(torso)
		if run == 0:
			await shot("contact")
			var arm: SkeletonModifier3D = view.pair.modifiers_of(&"player")[0]
			arm.active = false
			await frames(2)
			var hand_off: float = player.sockets().bone_transform(&"hand_r").origin.distance_to(dummy.socket_world(&"torso"))
			print("capture: pair hand to torso %.2f m with the contact, %.2f m with the arm IK off, weight %.2f" % [hand_on, hand_off, view.pair.weight_of(&"player")])
			await shot("contact_off")
			arm.active = true
			while director.runner.is_locked():
				await physics(1)
			await physics(4)
			await frames(1)
			await shot("normal_end")
			await physics(40)
		else:
			var up: Transform3D = dummy.fighter.xform
			up.origin += Vector3(0.0, 0.8, 0.0)
			# Body and fighter both: before_step() copies the body into the
			# fighter, so lifting only the fighter is undone on the next step.
			dummy.teleport(up)
			await physics(1)
			await frames(1)
			await shot("lifted")
			var lifted_y: float = dummy.fighter.xform.origin.y
			director.runner.abort()
			await physics(3)
			await frames(1)
			var pd: AnimationDriver = player.body.get_node("AnimationDriver") as AnimationDriver
			var dd: AnimationDriver = dummy.body.get_node("AnimationDriver") as AnimationDriver
			print("capture: pair lifted: dummy y %.2f before the abort" % lifted_y)
			print("capture: pair abort: dummy y %.2f, clips %s / %s, contacts left %d" % [dummy.fighter.xform.origin.y, pd.current_clip(), dd.current_clip(), view.pair.modifiers_of(&"player").size()])
			await shot("aborted")
	await close(stage)


func _scenario_sandbox() -> void:
	var sb: Node = await open_sandbox()
	await frames(60)
	await shot("start")
	await frames(90)
	await shot("fighting")
	await close(sb)


# The first-person path scene (S5.7): the walk, a line at the portrait, the
# dwell ring, a note, the hidden doll, the choice with names over the doors,
# the answer, and large captions. Driven at 60 steps a second whatever the
# rendering speed.
func _scenario_rail() -> void:
	var saved_size: Variant = SettingsService.get_value("captions/size")
	SettingsService.set_value("captions/size", 1.0)
	var holder: Node3D = Node3D.new()
	add_child(holder)
	PlaceholderRail.build_world(holder)
	var rail: RailScene = RailScene.new()
	holder.add_child(rail)
	rail.set_process(false)
	var view: RailView = rail.view
	view.set_physics_process(false)
	rail.play(PlaceholderRail.definition())
	await physics(4)
	_rail_run(rail, 1.3)
	await frames(3)
	await shot("walking")
	_rail_walk(rail)
	await frames(3)
	print("capture: rail portrait stop, eye %s, heading %.0f deg, line '%s'" % [str(view.eye()), rad_to_deg(view.look.base_yaw), view.hud.line_text()])
	await shot("portrait_stop")
	view.look_toward(PlaceholderRail.PORTRAIT_AT)
	_rail_gaze(rail, 0.6)
	await frames(3)
	print("capture: rail dwell %.2f on '%s'" % [view.hud.ring_fraction(), view.hud.name_text()])
	await shot("dwell")
	_rail_gaze(rail, 0.6)
	await frames(3)
	print("capture: rail examined, note '%s', flag %s" % [view.hud.note_text(), str(rail.stage.get_flag(PlaceholderRail.FLAG_PORTRAIT))])
	await shot("examined")
	view.look_toward(PlaceholderRail.DOLL_AT)
	_rail_run(rail, 0.1)
	_rail_gaze(rail, 1.0)
	await frames(3)
	print("capture: rail doll found %s, look yaw %.0f pitch %.0f deg" % [str(view.is_found(PlaceholderRail.DOLL)), rad_to_deg(view.look.yaw), rad_to_deg(view.look.pitch)])
	await shot("doll_found")
	view.press(InputActions.INTERACT)
	_rail_walk(rail)
	view.look_toward(Vector3(0.0, 1.45, -12.0))
	_rail_run(rail, 0.1)
	await frames(3)
	await shot("doors")
	view.press(InputActions.INTERACT)
	_rail_run(rail, 0.1)
	_rail_gaze(rail, 0.1)
	await frames(3)
	await shot("choice")
	view.look_toward(view.answer_object(2).position)
	_rail_run(rail, 0.1)
	_rail_gaze(rail, 0.9)
	await frames(3)
	print("capture: rail spot dwell %.2f, spot %s" % [view.hud.ring_fraction(), str(view.is_spot(2))])
	await shot("spot_dwell")
	view.look_toward(PlaceholderRail.RIGHT_DOOR_AT)
	_rail_run(rail, 0.1)
	_rail_gaze(rail, 0.9)
	await frames(3)
	print("capture: rail choice dwell %.2f on '%s'" % [view.hud.ring_fraction(), view.hud.name_text()])
	await shot("choice_dwell")
	_rail_gaze(rail, 0.8)
	_rail_run(rail, 0.2)
	await frames(3)
	print("capture: rail chose %s, line '%s'" % [rail.sequencer.choice(PlaceholderRail.CHOICE), view.hud.line_text()])
	await shot("chosen")
	SettingsService.set_value("captions/size", 2.0)
	rail.play(PlaceholderRail.definition())
	await physics(4)
	_rail_walk(rail)
	view.press(InputActions.INTERACT)
	_rail_run(rail, 0.1)
	_rail_walk(rail)
	view.press(InputActions.INTERACT)
	_rail_run(rail, 0.1)
	_rail_gaze(rail, 0.1)
	await frames(3)
	await shot("choice_large_text")
	SettingsService.set_value("captions/size", saved_size)
	SettingsService.save_now()
	await close(holder)


func _rail_run(rail: RailScene, seconds: float) -> void:
	for i: int in int(round(seconds * 60.0)):
		rail.step(1.0 / 60.0)


# Walks until the camera stands, and a second more for the view to settle.
func _rail_walk(rail: RailScene) -> void:
	# A press only reaches the sequence on its next tick, which starts the walk.
	_rail_run(rail, 0.1)
	var count: int = 0
	while rail.view.is_moving() and count < 1200:
		rail.step(1.0 / 60.0)
		count += 1
	_rail_run(rail, 1.0)


func _rail_gaze(rail: RailScene, seconds: float) -> void:
	for i: int in int(round(seconds * 60.0)):
		rail.view.look_step(1.0 / 60.0)


# Captions (S4.9) over the sandbox: speech with a speaker, three sounds with
# directions (one from a world position, one repeated), then the large size
# with no background, then speaker names and sound captions turned off.
func _scenario_captions() -> void:
	var sb: Node = await open_sandbox()
	var saved: Dictionary = {}
	for key: String in ["captions/size", "captions/background_opacity", "captions/speaker_names", "captions/sound_captions"]:
		saved[key] = SettingsService.get_value(key)
	# Start from the defaults, whatever an earlier run left in the saved settings.
	SettingsService.reset_section("captions")
	var view: CaptionView = CaptionView.new()
	sb.add_child(view)
	await frames(5)
	view.post_speech("CAPTION_SAMPLE_SPEECH", "CAPTION_SAMPLE_SPEAKER", 60.0)
	view.post_sound("CAPTION_SAMPLE_GROWL", CaptionQueue.DIR_BEHIND, 60.0, "CAPTION_SAMPLE_SOURCE")
	view.post_sound_at("CAPTION_SAMPLE_FOOTSTEPS", Vector3(6.0, 0.0, -2.0), "", 60.0)
	view.post_sound_at("CAPTION_SAMPLE_FOOTSTEPS", Vector3(6.0, 0.0, -2.0), "", 60.0)
	await frames(5)
	print("capture: captions default %s" % str(view.snapshot()))
	await shot("default")
	SettingsService.set_value("captions/size", 2.0)
	SettingsService.set_value("captions/background_opacity", 0.0)
	view.queue.clear()
	view.post_speech("CAPTION_SAMPLE_SPEECH_LONG", "CAPTION_SAMPLE_SPEAKER", 60.0)
	view.post_sound("CAPTION_SAMPLE_SKITTER", CaptionQueue.DIR_ABOVE, 60.0)
	await frames(5)
	print("capture: captions large %s" % str(view.snapshot()))
	await shot("large_no_background")
	SettingsService.set_value("captions/size", 1.0)
	SettingsService.set_value("captions/background_opacity", 0.6)
	SettingsService.set_value("captions/speaker_names", false)
	SettingsService.set_value("captions/sound_captions", false)
	await frames(5)
	print("capture: captions sounds and names off %s" % str(view.snapshot()))
	await shot("speech_only")
	for key: String in saved.keys():
		SettingsService.set_value(key, saved[key])
	# quit() skips the delayed save; write the restored values now so the next
	# run does not start from this scenario's last state.
	SettingsService.save_now()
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


# Camera for scale (S3.14): lock-on framing on a 9 m giant and the 30 m
# colossi, switching lock points, and a crawler overhead.
func press(action: StringName) -> void:
	Input.action_press(action)
	for i: int in 2:
		await get_tree().physics_frame
	Input.action_release(action)
	await get_tree().physics_frame


func _scenario_scale() -> void:
	var sb: Node = await open_sandbox()
	var rig: CameraRig = sb.get("rig") as CameraRig
	var driver: PlayerInputDriver = sb.get_node("PlayerInputDriver") as PlayerInputDriver
	for entry: Array in [[4, "giant"], [5, "colossus"], [6, "serpent"]]:
		sb.call("spawn_dummy", int(entry[0]))
		sb.call("reset_fighters")
		await frames(20)
		await press(InputActions.LOCK_ON)
		await frames(40)
		print("capture: scale %s locked %s on %s, arm %.1f pitch %.1f fov %.0f" % [entry[1], str(rig.is_locked()), str(driver.lock_socket), rig.framing.arm if rig.framing != null else 0.0, rad_to_deg(rig.pitch), rig.camera.fov])
		await shot("%s_lock" % entry[1])
		await press(InputActions.LOCK_SWITCH_RIGHT)
		await frames(40)
		print("capture: scale %s switched to %s" % [entry[1], str(driver.lock_socket)])
		await shot("%s_switch" % entry[1])
		await press(InputActions.LOCK_ON)
		await frames(5)
	# The long-limbed body crawls onto the alcove ceiling; the player stands
	# under it and locks on.
	sb.call("spawn_dummy", 0)
	sb.call("reset_fighters")
	await frames(10)
	var crawler: SurfaceCrawlerDriver = sb.get("crawler") as SurfaceCrawlerDriver
	crawler.speed = 1.5
	sb.call("start_crawl")
	var player: CombatActor = CombatWorld.find(sb).actor_by_id(&"player")
	var body: Node3D = CombatWorld.find(sb).actor_by_id(&"dummy").get_parent() as Node3D
	for i: int in 400:
		await frames(1)
		if body.global_basis.y.y < -0.9:
			break
	# Under the front of the ceiling, with open floor behind for the camera.
	player.teleport(Transform3D(Basis.looking_at(Vector3(0.0, 0.0, -1.0)), Vector3(0.0, 0.0, -6.5)))
	await frames(3)
	await press(InputActions.LOCK_ON)
	await frames(25)
	print("capture: scale crawler at %s, locked %s on %s, pitch %.1f, player at %s, camera at %s" % [str(body.global_position), str(rig.is_locked()), str(driver.lock_actor.actor_id if driver.lock_actor != null else &""), rad_to_deg(rig.pitch), str(player.get_parent().get("global_position")), str(rig.camera.global_position)])
	await shot("crawler_overhead")
	await frames(25)
	await shot("crawler_overhead_later")
	await close(sb)


# Encounter flow (S3.8): the loading screen, a trio on one shared bar taking
# turns with one attack token, one of them down, and the end.
func _scenario_encounter() -> void:
	var stage: Node3D = Node3D.new()
	add_child(stage)
	var arena: Node3D = _plain_arena(stage)
	var world: CombatWorld = CombatWorld.new()
	stage.add_child(world)
	var player: CombatActor = _standing_player(stage, Vector3(0.0, 0.0, 3.0))
	look_from(stage, Vector3(5.5, 3.8, 6.5), Vector3(-0.5, 1.0, -0.5))
	var presenter: EncounterPresenter = EncounterPresenter.new()
	stage.add_child(presenter)
	await frames(2)
	# Not awaited, to photograph the loading screen.
	presenter.load_encounter(_trio(), {&"sister": _sister()}, world, player, arena)
	await frames(2)
	await shot("loading")
	while presenter.is_loading:
		await frames(1)
	var fight: Encounter = presenter.encounter
	print("capture: encounter prewarmed %d meshes, state %s" % [presenter.prewarmed, Encounter.State.keys()[fight.state]])
	# The player outlasts the capture.
	player.combatant().health.set_max(100000.0, true)
	await frames(8)
	await shot("start")
	for i: int in 4:
		await frames(10)
		var busy: PackedStringArray = PackedStringArray()
		for key: StringName in fight.spawned_actors():
			if fight.fighter(key).combatant.executor.is_running():
				busy.append(String(key))
		print("capture: encounter t%d token %s, attacking [%s]" % [i, str(fight.tokens.holders()), ", ".join(busy)])
		await shot("turns_%d" % i)
	var first: Combatant = fight.fighter(&"sister_0").combatant
	first.health.damage(first.health.max_hp)
	await frames(30)
	print("capture: encounter down %s" % str(fight.downed_actors))
	await shot("one_down")
	for key: StringName in fight.spawned_actors():
		var c: Combatant = fight.fighter(key).combatant
		c.health.damage(c.health.max_hp)
	await frames(30)
	print("capture: encounter ended %s" % str(fight.outcome))
	await shot("victory")
	await close(stage)


# Arena swaps (S3.9): a change in place (the red gate and the calm sky go,
# rubble and a red sky come), then a streamed swap by traversal: the blue
# passage, and the arrival in the foggy green arena below.
func _scenario_arena() -> void:
	var stage: Node3D = Node3D.new()
	add_child(stage)
	var arena: Node3D = _plain_arena(stage)
	for child: Node in arena.get_children():
		if child is WorldEnvironment:
			child.add_to_group("calm")
	var storm: WorldEnvironment = _sky(Color(0.28, 0.05, 0.04), false)
	storm.add_to_group("storm")
	arena.add_child(storm)
	for x: float in [-4.5, -1.5, 1.5, 4.5]:
		var gate: StaticBody3D = _block(Vector3(x, 1.5, -6.0), Vector3(2.6, 3.0, 0.4), Color(0.7, 0.12, 0.1))
		gate.add_to_group("gate")
		arena.add_child(gate)
	for at: Vector3 in [Vector3(-4.0, 0.4, -2.0), Vector3(3.5, 0.6, -3.5), Vector3(-2.0, 0.3, -5.5)]:
		var rubble: StaticBody3D = _block(at, Vector3(1.4, at.y * 2.0, 1.2), Color(0.85, 0.5, 0.1))
		rubble.add_to_group("rubble")
		arena.add_child(rubble)
	var world: CombatWorld = CombatWorld.new()
	stage.add_child(world)
	var player: CombatActor = _standing_player(stage, Vector3(0.0, 0.0, 3.0))
	look_from(stage, Vector3(6.5, 5.0, 8.0), Vector3(-0.5, 0.8, -1.5))

	var witch: BossDefinition = _sister()
	var pool: Array[BossMoveEntry] = witch.phases[0].move_pool
	var phases: Array[BossPhaseDefinition] = []
	var thresholds: Array[float] = [1.0, 0.7, 0.4]
	for i: int in 3:
		var phase: BossPhaseDefinition = BossPhaseDefinition.new()
		phase.phase_index = i
		phase.entry_hp_pct = thresholds[i]
		phase.move_pool = pool
		phases.append(phase)
	var change: ArenaSwapSpec = ArenaSwapSpec.new()
	change.kind = ArenaSwapSpec.Kind.IN_PLACE
	change.groups_off = PackedStringArray(["gate", "calm"])
	change.groups_on = PackedStringArray(["rubble", "storm"])
	phases[1].arena_transition = change
	var move: ArenaSwapSpec = ArenaSwapSpec.new()
	move.kind = ArenaSwapSpec.Kind.STREAMED
	move.transit = ArenaSwapSpec.Transit.TRAVERSAL
	move.traversal_scene = _saved_scene(_passage(), "capture_passage")
	move.target_scene = _saved_scene(_arena_below(), "capture_below")
	phases[2].arena_transition = move
	witch.phases = phases
	var fight: EncounterDefinition = EncounterDefinition.new()
	fight.encounter_id = &"capture_arena"
	var actor: EncounterActorDef = EncounterActorDef.new()
	actor.actor_key = &"witch"
	actor.boss_id = &"sister"
	actor.spawn_offset = Vector3(0.0, 0.0, -2.0)
	fight.actors = [actor]

	var presenter: EncounterPresenter = EncounterPresenter.new()
	stage.add_child(presenter)
	await frames(2)
	await presenter.load_encounter(fight, {&"sister": witch}, world, player, arena)
	player.combatant().health.set_max(100000.0, true)
	await frames(12)
	await shot("phase_1")
	var c: Combatant = presenter.encounter.fighter(&"witch").combatant
	c.health.damage(c.health.max_hp * 0.35)
	await frames(20)
	print("capture: arena in place, plan %s, camera far %.0f" % [str(presenter.encounter.arena_plan().group_states), get_viewport().get_camera_3d().far])
	await shot("in_place")
	c.health.damage(c.health.max_hp * 0.3)
	var tries: int = 0
	while presenter.arena_stage.traversal == null and tries < 200:
		await frames(1)
		tries += 1
	await frames(15)
	print("capture: arena walking %s, player at %s" % [str(presenter.arena_stage.traversal != null), str(player.fighter.position())])
	await shot("passage")
	player.teleport(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -4.0)))
	tries = 0
	while presenter.transit != null and tries < 300:
		await frames(1)
		tries += 1
	await frames(20)
	print("capture: arena arrived %s, player at %s, boss at %s" % [presenter.arena_stage.streamed_path, str(player.fighter.position()), str(presenter.encounter.fighter(&"witch").position())])
	await shot("arrived")
	await close(stage)


func _sky(color: Color, fog: bool) -> WorldEnvironment:
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = color
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = color.lightened(0.55)
	env.fog_enabled = fog
	env.fog_light_color = color.lightened(0.2)
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	return we


func _block(at: Vector3, size: Vector3, color: Color) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.position = at
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var mesh_instance: MeshInstance3D = MeshInstance3D.new()
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material = material
	mesh_instance.mesh = mesh
	body.add_child(mesh_instance)
	return body


func _mark(marker_name: String, at: Vector3) -> Marker3D:
	var marker: Marker3D = Marker3D.new()
	marker.name = marker_name
	marker.position = at
	return marker


func _passage() -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "Passage"
	root.add_child(_sky(Color(0.03, 0.05, 0.12), false))
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-60.0, 10.0, 0.0)
	root.add_child(sun)
	root.add_child(_block(Vector3(0.0, -0.5, 0.0), Vector3(4.0, 1.0, 14.0), Color(0.15, 0.2, 0.45)))
	for x: float in [-2.2, 2.2]:
		root.add_child(_block(Vector3(x, 0.6, 0.0), Vector3(0.4, 1.2, 14.0), Color(0.2, 0.3, 0.6)))
	root.add_child(_block(Vector3(0.0, 0.03, -4.0), Vector3(1.2, 0.06, 1.2), Color(0.2, 0.9, 0.4)))
	root.add_child(_mark(ArenaStage.PLAYER_SPAWN, Vector3(0.0, 0.0, 4.0)))
	root.add_child(_mark(ArenaStage.EXIT, Vector3(0.0, 0.0, -4.0)))
	return root


func _arena_below() -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "Below"
	root.add_child(_sky(Color(0.04, 0.12, 0.08), true))
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45.0, -40.0, 0.0)
	sun.shadow_enabled = true
	root.add_child(sun)
	root.add_child(_block(Vector3(0.0, -0.5, 0.0), Vector3(60.0, 1.0, 60.0), Color(0.12, 0.3, 0.18)))
	for i: int in 8:
		root.add_child(_block(Vector3(-7.0 if i % 2 == 0 else 5.0, 2.0, -4.0 * i + 4.0), Vector3(0.8, 4.0, 0.8), Color(0.5, 0.75, 0.55)))
	root.add_child(_mark(ArenaStage.PLAYER_SPAWN, Vector3(0.0, 0.0, 3.0)))
	root.add_child(_mark(ArenaStage.BOSS_ANCHOR, Vector3(-1.0, 0.0, 0.0)))
	return root


# A code-built arena saved as a scene file, so it can be loaded like a real
# one. The tree is freed.
func _saved_scene(root: Node3D, file: String) -> String:
	for node: Node in root.find_children("*", "", true, false):
		node.owner = root
	var packed: PackedScene = PackedScene.new()
	packed.pack(root)
	var path: String = "user://%s.tscn" % file
	ResourceSaver.save(packed, path)
	root.free()
	return path


func _plain_arena(parent: Node3D) -> Node3D:
	var arena: Node3D = Node3D.new()
	parent.add_child(arena)
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.05, 0.07)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.48, 0.55)
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	arena.add_child(we)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, 30.0, 0.0)
	sun.shadow_enabled = true
	arena.add_child(sun)
	var ground: StaticBody3D = StaticBody3D.new()
	ground.position = Vector3(0.0, -0.5, 0.0)
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(30.0, 1.0, 30.0)
	shape.shape = box
	ground.add_child(shape)
	var mesh_instance: MeshInstance3D = MeshInstance3D.new()
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = box.size
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = Color(0.18, 0.17, 0.16)
	mesh.material = material
	mesh_instance.mesh = mesh
	ground.add_child(mesh_instance)
	arena.add_child(ground)
	return arena


func _standing_player(parent: Node3D, at: Vector3) -> CombatActor:
	var body: CharacterBody3D = CharacterBody3D.new()
	body.name = "Player"
	body.position = at
	body.collision_layer = 2
	body.collision_mask = 1 | 4
	var shape: CollisionShape3D = CollisionShape3D.new()
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	shape.shape = capsule
	shape.position = Vector3(0.0, 0.9, 0.0)
	body.add_child(shape)
	parent.add_child(body)
	var rig_parts: Dictionary = MannequinSetup.attach(body, MannequinFactory.player(), ProceduralClips.default_actions(), false)
	var actor: CombatActor = CombatActor.new()
	actor.actor_id = &"player"
	actor.is_player = true
	actor.stats = PlaceholderMoves.player_stats()
	actor.hurt_capsules = PlaceholderMoves.player_hurt_capsules()
	actor.skeleton_path = NodePath("../Mannequin/Skeleton")
	body.add_child(actor)
	MannequinSetup.setup_drivers(actor, rig_parts)
	return actor


func _sister() -> BossDefinition:
	var boss: BossDefinition = BossDefinition.new()
	boss.boss_id = &"sister"
	boss.display_name_key = "BOSS_TRAINING_DUMMY"
	boss.height = 2.4
	boss.scale_tier = BossDefinition.ScaleTier.S
	boss.stats = PlaceholderMoves.dummy_stats()
	boss.hurt_capsules = PlaceholderMoves.dummy_hurt_capsules()
	var lock_point: LockOnSocket = LockOnSocket.new()
	lock_point.socket = &"torso"
	boss.lock_on_sockets = [lock_point]
	var phase: BossPhaseDefinition = BossPhaseDefinition.new()
	var pool: Array[BossMoveEntry] = []
	for action: ActionDefinition in [PlaceholderMoves.dummy_sweep(), PlaceholderMoves.dummy_slam()]:
		var entry: BossMoveEntry = BossMoveEntry.new()
		entry.action = action
		entry.max_distance = 2.8
		entry.max_angle_deg = 90.0
		pool.append(entry)
	phase.move_pool = pool
	boss.phases = [phase]
	return boss


func _trio() -> EncounterDefinition:
	var trio: EncounterDefinition = EncounterDefinition.new()
	trio.encounter_id = &"capture_trio"
	trio.end_condition = EncounterDefinition.EndCondition.ALL_DOWN
	var actors: Array[EncounterActorDef] = []
	var offsets: Array[Vector3] = [Vector3(-3.0, 0.0, -1.0), Vector3(0.0, 0.0, -2.5), Vector3(3.0, 0.0, -1.0)]
	for i: int in 3:
		var actor: EncounterActorDef = EncounterActorDef.new()
		actor.actor_key = StringName("sister_%d" % i)
		actor.boss_id = &"sister"
		actor.spawn_offset = offsets[i]
		actor.shared_bar = &"sisters"
		actors.append(actor)
	trio.actors = actors
	return trio


# Specials in the scene (S3.7b): a lock (the dummy pulled to the pair spot,
# the fight timer paused), a clash the player wins with a press, and a burst
# on a giant that bypasses the lock. Then on screen (S3.7d), with a camera rig
# and the HUD: the player's special with its shots and resonance prompt, the
# blend back, the clash prompt, and the dummy's special with its brace prompt.
func _scenario_specials() -> void:
	var stage: Node3D = Node3D.new()
	add_child(stage)
	_plain_arena(stage)
	var world: CombatWorld = CombatWorld.new()
	stage.add_child(world)
	var player: CombatActor = _standing_actor(stage, Vector3(0.0, 0.0, 1.5), &"player", 0, PlaceholderMoves.player_stats())
	var dummy: CombatActor = _standing_actor(stage, Vector3(0.0, 0.0, -1.2), &"dummy", 1, PlaceholderMoves.dummy_stats())
	dummy.body.rotation.y = PI
	look_from(stage, Vector3(5.0, 2.6, 0.5), Vector3(0.0, 1.0, 0.0))
	await physics(4)
	var fight: Encounter = Encounter.new()
	var director: SpecialDirector = SpecialDirector.new()
	director.read_input = false
	stage.add_child(director)
	director.bind(world, fight)
	var mine: SpecialDefinition = _capture_special(&"player_special")
	director.register_special(&"player", mine)
	await frames(4)
	await shot("before")
	player.combatant().meter.add_flat(100.0)
	player.combatant().start_action(mine.opener)
	for i: int in 90:
		await physics(1)
		if director.runner.is_locked():
			break
	await physics(2)
	print("capture: specials locked %s, timer paused %s, dummy at %s, pair spot %s" % [str(director.runner.is_locked()), str(fight.timer_paused), str(dummy.body.global_position), str(player.fighter.xform * mine.pair_offset)])
	await shot("locked")
	while director.runner.is_locked():
		await physics(1)
	await physics(30)
	print("capture: specials exit, dummy hp %.0f / %.0f" % [dummy.combatant().health.hp, dummy.combatant().health.max_hp])
	await shot("after_lock")
	# Clash: both openers at once; the player presses and wins.
	var theirs: SpecialDefinition = _capture_special(&"dummy_special")
	theirs.owner_kind = SpecialDefinition.Owner.BOSS
	director.register_special(&"dummy", theirs)
	player.teleport(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 1.5)))
	dummy.teleport(Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.0, -1.2)))
	await physics(30)
	var winners: Array = []
	director.runner.clash_ended.connect(func(w: StringName, l: StringName) -> void: winners.append([w, l]))
	for actor: CombatActor in [player, dummy]:
		actor.combatant().meter.add_flat(100.0)
	player.combatant().start_action(mine.opener)
	dummy.combatant().start_action(theirs.opener)
	for i: int in 60:
		await physics(1)
		if director.runner.in_clash():
			break
	await physics(10)
	print("capture: specials clash %s" % str(director.runner.in_clash()))
	await shot("clash")
	director.press_clash()
	for i: int in 120:
		await physics(1)
		if not winners.is_empty():
			break
	await physics(6)
	print("capture: specials clash won by %s, locked %s" % [str(winners), str(director.runner.is_locked())])
	await shot("clash_won")
	while director.runner.is_locked():
		await physics(1)
	await physics(30)
	# Burst: a giant takes the in-arena burst, no lock.
	var giant_stats: CombatantStats = PlaceholderMoves.dummy_stats()
	giant_stats.mass_class = CombatantStats.MassClass.GIANT
	dummy.combatant().stats = giant_stats
	player.teleport(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 1.5)))
	dummy.teleport(Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.0, -1.2)))
	await physics(30)
	var bursts: Array = []
	director.runner.burst_landed.connect(func(_a: StringName, _v: StringName, hp: float) -> void: bursts.append(hp))
	player.combatant().meter.add_flat(100.0)
	player.combatant().start_action(mine.opener)
	for i: int in 90:
		await physics(1)
		if not bursts.is_empty():
			break
	await physics(4)
	print("capture: specials burst %s, locked %s" % [str(bursts), str(director.runner.is_locked())])
	await shot("burst")
	await close(stage)
	await _specials_on_screen()


func _specials_on_screen() -> void:
	var stage: Node3D = Node3D.new()
	add_child(stage)
	_plain_arena(stage)
	var world: CombatWorld = CombatWorld.new()
	stage.add_child(world)
	var player: CombatActor = _standing_actor(stage, Vector3(0.0, 0.0, 1.5), &"player", 0, PlaceholderMoves.player_stats())
	var brain: PlayerBrain = PlayerBrain.new(PlaceholderMoves.player_moveset(), player.combatant().defense.config)
	player.fighter.brain = brain
	var theirs: SpecialDefinition = PlaceholderMoves.dummy_special()
	var dummy: CombatActor = _casting_dummy(stage, Vector3(0.0, 0.0, -1.2), theirs.opener)
	var rig: CameraRig = CameraRig.new()
	rig.target_path = player.body.get_path()
	stage.add_child(rig)
	var hud: CombatHud = CombatHud.new()
	stage.add_child(hud)
	hud.bind(world, &"player", &"dummy", "BOSS_TRAINING_DUMMY")
	var director: SpecialDirector = SpecialDirector.new()
	director.read_input = false
	stage.add_child(director)
	director.bind(world)
	var view: SpecialPresentation = SpecialPresentation.new()
	stage.add_child(view)
	view.bind(director, rig, hud)
	view.register_player(player)
	director.register_special(&"dummy", theirs)
	var mine: SpecialDefinition = brain.moveset.special
	await physics(40)
	await shot("orbit")
	# The player's special: first shot, second shot, prompt, climax, blend back.
	player.combatant().meter.add_flat(100.0)
	player.combatant().start_action(mine.opener)
	await _until_lock(director)
	await physics(30)
	await frames(1)
	print("capture: specials shot 1 eye %s, clips %s / %s" % [str(rig.camera.global_position), (player.body.get_node("AnimationDriver") as AnimationDriver).current_clip(), (dummy.body.get_node("AnimationDriver") as AnimationDriver).current_clip()])
	await shot("player_shot_side")
	await physics(30)
	await shot("player_shot_low")
	for i: int in 200:
		await physics(1)
		if director.runner.stage == null or director.runner.stage.open_prompt != &"":
			break
	await frames(2)
	await shot("resonance_prompt")
	director.press(InputActions.ATTACK_LIGHT)
	await physics(50)
	await shot("player_climax")
	while director.runner.is_locked():
		await physics(1)
	await physics(40)
	await frames(2)
	print("capture: specials back to orbit %s, dummy hp %.0f, posture %.0f" % [str(not rig.is_cinematic()), dummy.combatant().health.hp, dummy.combatant().posture.value])
	await shot("blended_back")
	# Clash: the prompt shows the special button.
	player.teleport(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 1.5)))
	dummy.teleport(Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.0, -1.2)))
	await physics(30)
	player.combatant().meter.add_flat(100.0)
	player.combatant().start_action(mine.opener)
	dummy.combatant().start_action(theirs.opener)
	for i: int in 60:
		await physics(1)
		if director.runner.in_clash():
			break
	await physics(6)
	await frames(1)
	print("capture: specials clash prompt %s" % str(hud.snapshot()["prompt_visible"]))
	await shot("clash_prompt")
	# Not pressed: the dummy answers, wins and its special plays on the player.
	for i: int in 120:
		await physics(1)
		if director.runner.is_locked() and not director.runner.in_clash():
			break
	await physics(30)
	await shot("dummy_shot_side")
	for i: int in 200:
		await physics(1)
		if director.runner.stage == null or director.runner.stage.open_prompt != &"":
			break
	await frames(2)
	await shot("brace_prompt")
	director.press(InputActions.GUARD)
	await physics(30)
	await shot("dummy_shot_low")
	while director.runner.is_locked():
		await physics(1)
	await physics(40)
	print("capture: specials player hp %.0f / %.0f" % [player.combatant().health.hp, player.combatant().health.max_hp])
	await close(stage)


func _until_lock(director: SpecialDirector) -> void:
	for i: int in 120:
		await physics(1)
		if director.runner.is_locked() and not director.runner.in_clash():
			return


# The dummy as in _standing_actor, with `opener` in its clip library.
func _casting_dummy(parent: Node3D, at: Vector3, opener: ActionDefinition) -> CombatActor:
	var body: CharacterBody3D = CharacterBody3D.new()
	body.name = "dummy"
	body.position = at
	body.rotation.y = PI
	body.collision_layer = 4
	body.collision_mask = 1 | 2
	var shape: CollisionShape3D = CollisionShape3D.new()
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.radius = 0.55
	capsule.height = 2.4
	shape.shape = capsule
	shape.position = Vector3(0.0, 1.2, 0.0)
	body.add_child(shape)
	parent.add_child(body)
	var moves: Array[ActionDefinition] = [opener]
	var rig_parts: Dictionary = MannequinSetup.attach(body, MannequinFactory.humanoid(2.4), moves, false)
	var actor: CombatActor = CombatActor.new()
	actor.actor_id = &"dummy"
	actor.team = 1
	actor.stats = PlaceholderMoves.dummy_stats()
	actor.hurt_capsules = PlaceholderMoves.dummy_hurt_capsules()
	actor.skeleton_path = NodePath("../Mannequin/Skeleton")
	body.add_child(actor)
	MannequinSetup.setup_drivers(actor, rig_parts)
	return actor


func _capture_special(id: StringName) -> SpecialDefinition:
	var s: SpecialDefinition = PlaceholderMoves.player_special()
	s.special_id = id
	var q: CinematicSequence = CinematicSequence.new()
	q.sequence_id = &"capture_full"
	var w: WaitStep = WaitStep.new()
	w.seconds = 0.6
	q.steps.append(w)
	var d: DamageStep = DamageStep.new()
	d.source = SpecialStage.ATTACKER
	d.target = SpecialStage.VICTIM
	d.max_hp_share = 1.0
	q.steps.append(d)
	s.full_sequence = q
	s.snap_sequence = q
	return s


func _standing_actor(parent: Node3D, at: Vector3, id: StringName, team: int, stats: CombatantStats) -> CombatActor:
	var body: CharacterBody3D = CharacterBody3D.new()
	body.name = String(id)
	body.position = at
	body.collision_layer = 2
	body.collision_mask = 1 | 4
	var shape: CollisionShape3D = CollisionShape3D.new()
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	shape.shape = capsule
	shape.position = Vector3(0.0, 0.9, 0.0)
	body.add_child(shape)
	parent.add_child(body)
	var rig_parts: Dictionary = MannequinSetup.attach(body, (MannequinFactory.player() if id == &"player" else MannequinFactory.humanoid()), ProceduralClips.default_actions(), false)
	var actor: CombatActor = CombatActor.new()
	actor.actor_id = id
	actor.team = team
	actor.is_player = id == &"player"
	actor.stats = stats
	actor.hurt_capsules = PlaceholderMoves.player_hurt_capsules() if actor.is_player else PlaceholderMoves.dummy_hurt_capsules()
	actor.skeleton_path = NodePath("../Mannequin/Skeleton")
	body.add_child(actor)
	MannequinSetup.setup_drivers(actor, rig_parts)
	return actor


# Arena devices (S3.15b): every placeholder, the prompt over the sword in
# reach, the hold half done, the sword drawn, then the chains before and after
# the player's attacks break them (the hidden cache shows once struck).
func _scenario_devices() -> void:
	var stage: Node3D = Node3D.new()
	add_child(stage)
	var arena: Node3D = _plain_arena(stage)
	var sword: ArenaDeviceDef = _capture_device(&"sword", ArenaDeviceDef.Kind.PULL_HOLD, ["stuck", "drawn"], "DEVICE_SWORD")
	sword.hold_time = 3.0
	var chains: ArenaDeviceDef = _capture_device(&"chains", ArenaDeviceDef.Kind.BREAKABLE, ["taut", "snapped"], "DEVICE_CHAINS")
	chains.max_hp = 16.0
	var lever: ArenaDeviceDef = _capture_device(&"lever", ArenaDeviceDef.Kind.SWITCH, ["off", "on"], "DEVICE_LEVER")
	var slot: ArenaDeviceDef = _capture_device(&"slot", ArenaDeviceDef.Kind.COMBINE_SLOT, ["empty", "filled"], "DEVICE_SLOT")
	var cover: ArenaDeviceDef = _capture_device(&"cover", ArenaDeviceDef.Kind.COVER, ["whole"], "")
	var ballista: ArenaDeviceDef = _capture_device(&"ballista", ArenaDeviceDef.Kind.MOUNTED_WEAPON, ["ready", "spent"], "DEVICE_BALLISTA")
	ballista.weapon = MountedWeaponDef.new()
	var cache: ArenaDeviceDef = _capture_device(&"cache", ArenaDeviceDef.Kind.SWITCH, ["off", "on"], "DEVICE_LEVER")
	cache.hidden = true
	cache.reveal = ArenaDeviceDef.Reveal.HIT
	var places: Dictionary = {
		&"sword": Vector3(0.0, 0.0, 0.0), &"chains": Vector3(2.6, 0.0, 0.0), &"lever": Vector3(-2.4, 0.0, -0.5),
		&"slot": Vector3(-3.6, 0.0, -2.5), &"cover": Vector3(3.6, 0.0, -2.8), &"ballista": Vector3(0.6, 0.0, -3.5),
		&"cache": Vector3(5.6, 0.0, 0.3),
	}
	for key: Variant in places.keys():
		var node: ArenaDevice = ArenaDevice.new()
		node.device_id = key
		node.position = places[key]
		arena.add_child(node)
		# The sword's prompt floats above it, so the sword stays in view.
		if key == &"sword":
			var anchor: Node3D = Node3D.new()
			anchor.name = "Anchor"
			anchor.position = Vector3(0.0, 2.4, 0.0)
			node.add_child(anchor)
			node.prompt_anchor = NodePath("Anchor")
	var definition: ArenaDefinition = ArenaDefinition.new()
	definition.arena_id = &"capture_devices"
	definition.devices = [sword, chains, lever, slot, cover, ballista, cache]
	var actor: EncounterActorDef = EncounterActorDef.new()
	actor.actor_key = &"keeper"
	actor.boss_id = &"sister"
	actor.spawn_offset = Vector3(-6.0, 0.0, -9.0)
	var fight: EncounterDefinition = EncounterDefinition.new()
	fight.encounter_id = &"capture_devices"
	fight.arena = definition
	fight.actors = [actor]

	var world: CombatWorld = CombatWorld.new()
	stage.add_child(world)
	var player: CombatActor = _standing_player(stage, Vector3(0.0, 0.0, 3.2))
	var brain: PlayerBrain = PlayerBrain.new(PlaceholderMoves.player_moveset(), player.combatant().defense.config)
	player.fighter.brain = brain
	look_from(stage, Vector3(2.6, 3.4, 6.4), Vector3(0.4, 0.8, -0.8))
	var presenter: EncounterPresenter = EncounterPresenter.new()
	stage.add_child(presenter)
	await frames(2)
	await presenter.load_encounter(fight, {&"sister": _sister()}, world, player, arena)
	var encounter: Encounter = presenter.encounter
	encounter.brain_of(&"keeper").held = true
	await frames(12)
	await shot("placed")
	player.teleport(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 1.2)))
	await physics(12)
	await frames(4)
	print("capture: devices in reach '%s', hud %s" % [brain.device.in_reach, str(presenter.hud.snapshot()["prompt_caption"])])
	await shot("in_reach")
	brain.intent.press(InputActions.INTERACT)
	for i: int in 200:
		await physics(1)
		if encounter.devices.progress(&"sword") >= 0.45:
			break
	await shot("half_drawn")
	print("capture: devices hold at %.2f" % encounter.devices.progress(&"sword"))
	for i: int in 240:
		await physics(1)
		if encounter.devices.state_of(&"sword") == &"drawn":
			break
	brain.intent.hold(InputActions.INTERACT, false)
	await physics(6)
	await frames(4)
	print("capture: devices sword %s" % encounter.devices.state_of(&"sword"))
	await shot("drawn")
	player.teleport(Transform3D(Basis.IDENTITY, Vector3(2.6, 0.0, 1.2)))
	await physics(10)
	await shot("chains")
	for swing: int in 2:
		brain.intent.press(InputActions.ATTACK_LIGHT)
		await physics(3)
		brain.intent.hold(InputActions.ATTACK_LIGHT, false)
		await physics(60)
	print("capture: devices chains %s hp %.0f, cache revealed %s" % [encounter.devices.state_of(&"chains"), encounter.devices.hp(&"chains"), str(encounter.devices.is_revealed(&"cache"))])
	# Out of the way of the shot.
	player.teleport(Transform3D(Basis.IDENTITY, Vector3(1.2, 0.0, 2.4)))
	await physics(10)
	await shot("chains_broken")
	player.teleport(Transform3D(Basis.IDENTITY, Vector3(5.6, 0.0, 1.5)))
	await physics(10)
	brain.intent.press(InputActions.ATTACK_LIGHT)
	await physics(3)
	brain.intent.hold(InputActions.ATTACK_LIGHT, false)
	await physics(60)
	print("capture: devices cache revealed %s" % str(encounter.devices.is_revealed(&"cache")))
	await shot("cache_shown")
	await close(stage)


func _capture_device(id: StringName, kind: ArenaDeviceDef.Kind, device_states: Array, name_key: String) -> ArenaDeviceDef:
	var def: ArenaDeviceDef = ArenaDeviceDef.new()
	def.device_id = id
	def.kind = kind
	def.states = PackedStringArray(device_states)
	def.initial_state = StringName(device_states[0])
	def.display_name_key = name_key
	return def


# Arena cover (S3.15c): a breakable pillar and a low wall between the player and
# the keeper. Its sweep stops at the pillar, the second one brings the pillar
# down, the next lands; behind the wall it stops too. Last, the device prompt in
# its default place, below the player.
func _scenario_cover() -> void:
	var stage: Node3D = Node3D.new()
	add_child(stage)
	var arena: Node3D = _plain_arena(stage)
	var pillar: ArenaDeviceDef = _capture_device(&"pillar", ArenaDeviceDef.Kind.COVER, ["whole", "broken"], "")
	pillar.max_hp = 24.0
	var wall: ArenaDeviceDef = _capture_device(&"wall", ArenaDeviceDef.Kind.COVER, ["whole"], "")
	var lever: ArenaDeviceDef = _capture_device(&"lever", ArenaDeviceDef.Kind.SWITCH, ["off", "on"], "DEVICE_LEVER")
	var places: Dictionary = {&"pillar": Vector3(0.0, 0.0, 0.0), &"wall": Vector3(4.0, 0.0, 0.0), &"lever": Vector3(-4.0, 0.0, 1.0)}
	var sizes: Dictionary = {&"pillar": Vector3(0.8, 2.8, 0.8), &"wall": Vector3(2.4, 1.25, 0.35)}
	for key: Variant in places.keys():
		var node: ArenaDevice = ArenaDevice.new()
		node.device_id = key
		node.position = places[key]
		if sizes.has(key):
			node.cover_size = sizes[key]
		arena.add_child(node)
	var definition: ArenaDefinition = ArenaDefinition.new()
	definition.arena_id = &"capture_cover"
	definition.devices = [pillar, wall, lever]
	var actor: EncounterActorDef = EncounterActorDef.new()
	actor.actor_key = &"keeper"
	actor.boss_id = &"sister"
	actor.spawn_offset = Vector3(0.0, 0.0, -9.0)
	var fight: EncounterDefinition = EncounterDefinition.new()
	fight.encounter_id = &"capture_cover"
	fight.arena = definition
	fight.actors = [actor]

	var world: CombatWorld = CombatWorld.new()
	stage.add_child(world)
	var player: CombatActor = _standing_player(stage, Vector3(0.0, 0.0, 1.4))
	player.fighter.brain = PlayerBrain.new(PlaceholderMoves.player_moveset(), player.combatant().defense.config)
	var camera: Camera3D = look_from(stage, Vector3(6.2, 3.2, 3.6), Vector3(0.2, 1.0, -0.2))
	var presenter: EncounterPresenter = EncounterPresenter.new()
	stage.add_child(presenter)
	await frames(2)
	await presenter.load_encounter(fight, {&"sister": _sister()}, world, player, arena)
	var encounter: Encounter = presenter.encounter
	encounter.brain_of(&"keeper").held = true
	var keeper: CombatActor = world.actor_by_id(&"keeper")
	keeper.teleport(Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.0, -1.4)))
	await physics(20)
	await frames(4)
	_report_cover(encounter, world, player, "behind the pillar")
	await shot("behind_pillar")
	await _capture_sweep(keeper, "swing_at_pillar")
	_report_cover(encounter, world, player, "after one sweep")
	await _capture_sweep(keeper, "pillar_breaks")
	_report_cover(encounter, world, player, "after two sweeps")
	await shot("pillar_broken")
	await _capture_sweep(keeper, "swing_with_it_gone")
	_report_cover(encounter, world, player, "after three sweeps")

	player.teleport(Transform3D(Basis.IDENTITY, Vector3(4.0, 0.0, 1.0)))
	keeper.teleport(Transform3D(Basis(Vector3.UP, PI), Vector3(4.0, 0.0, -1.3)))
	camera.look_at_from_position(Vector3(9.6, 2.8, 2.6), Vector3(4.0, 0.9, -0.2), Vector3.UP)
	await physics(40)
	await _capture_sweep(keeper, "swing_at_wall")
	_report_cover(encounter, world, player, "behind the wall")

	player.teleport(Transform3D(Basis.IDENTITY, Vector3(-4.0, 0.0, 2.2)))
	keeper.teleport(Transform3D(Basis(Vector3.UP, PI), Vector3(-4.0, 0.0, -4.0)))
	camera.look_at_from_position(Vector3(-4.0, 2.6, 6.0), Vector3(-4.0, 1.2, 0.0), Vector3.UP)
	await physics(20)
	await frames(4)
	await shot("prompt_below_player")
	await close(stage)


# One sweep of the keeper's, with a shot in the middle of its active window.
func _capture_sweep(keeper: CombatActor, label: String) -> void:
	var combatant: Combatant = keeper.combatant()
	combatant.start_action(PlaceholderMoves.dummy_sweep())
	for i: int in 120:
		await physics(1)
		if combatant.executor.time >= 0.57:
			break
	await shot(label)
	for i: int in 240:
		await physics(1)
		if not combatant.executor.is_running():
			break
	await physics(20)


func _report_cover(encounter: Encounter, world: CombatWorld, player: CombatActor, when: String) -> void:
	var boss: SimFighter = encounter.fighter(&"keeper")
	var seen: bool = encounter.brain_of(&"keeper").fairness.can_see(boss, player.fighter, world.sim.los_check)
	print("capture: cover %s: player hp %.0f, boss sees player %s, pillar %s hp %.0f" % [when, player.combatant().health.hp, str(seen), encounter.devices.state_of(&"pillar"), encounter.devices.hp(&"pillar")])


# Mounted weapons (S3.15d): a ballista against a 6 m boss with a core on its
# chest. The orbit, the view from the weapon, the aim assist taking the core's
# lock point, the bolt in flight and its hit (the core is hurt), the reload,
# the same from the side, and the orbit again after letting go.
func _scenario_ballista() -> void:
	var stage: Node3D = Node3D.new()
	add_child(stage)
	var arena: Node3D = _plain_arena(stage)
	var ballista: ArenaDeviceDef = _capture_device(&"ballista", ArenaDeviceDef.Kind.MOUNTED_WEAPON, ["ready", "spent"], "DEVICE_BALLISTA")
	ballista.weapon = MountedWeaponDef.new()
	# Slow enough to photograph in flight.
	ballista.weapon.projectile_speed = 28.0
	var node: ArenaDevice = ArenaDevice.new()
	node.device_id = &"ballista"
	node.position = Vector3(0.0, 0.0, 3.0)
	arena.add_child(node)
	var definition: ArenaDefinition = ArenaDefinition.new()
	definition.arena_id = &"capture_ballista"
	definition.devices = [ballista]

	var boss: BossDefinition = _sister()
	boss.height = 6.0
	boss.scale_tier = BossDefinition.ScaleTier.L
	var body_capsule: HurtCapsuleDef = HurtCapsuleDef.new()
	body_capsule.point_a = Vector3(0.0, 0.8, 0.0)
	body_capsule.point_b = Vector3(0.0, 4.8, 0.0)
	body_capsule.radius = 0.8
	var core_capsule: HurtCapsuleDef = HurtCapsuleDef.new()
	core_capsule.region_id = &"core"
	core_capsule.part_id = &"core"
	core_capsule.priority = 1
	core_capsule.point_a = Vector3(0.0, 3.6, -0.7)
	core_capsule.point_b = core_capsule.point_a
	core_capsule.radius = 0.45
	boss.hurt_capsules = [body_capsule, core_capsule]
	var core: BodyPartDef = BodyPartDef.new()
	core.part_id = &"core"
	core.max_hp = 200.0
	boss.parts = [core]
	boss.lock_on_sockets[0].part_id = &"core"
	var actor: EncounterActorDef = EncounterActorDef.new()
	actor.actor_key = &"keeper"
	actor.boss_id = &"sister"
	actor.spawn_offset = Vector3(3.0, 0.0, -13.0)
	var fight: EncounterDefinition = EncounterDefinition.new()
	fight.encounter_id = &"capture_ballista"
	fight.arena = definition
	fight.actors = [actor]

	var world: CombatWorld = CombatWorld.new()
	stage.add_child(world)
	var player: CombatActor = _standing_player(stage, Vector3(0.0, 0.0, 4.2))
	var brain: PlayerBrain = PlayerBrain.new(PlaceholderMoves.player_moveset(), player.combatant().defense.config)
	player.fighter.brain = brain
	var rig: CameraRig = CameraRig.new()
	rig.target_path = NodePath("../Player")
	stage.add_child(rig)
	var presenter: EncounterPresenter = EncounterPresenter.new()
	stage.add_child(presenter)
	await frames(2)
	await presenter.load_encounter(fight, {&"sister": boss}, world, player, arena)
	var encounter: Encounter = presenter.encounter
	var devices: ArenaDevices = encounter.devices
	encounter.brain_of(&"keeper").held = true
	var hits: Array[HitResult] = []
	world.hit_resolved.connect(func(r: HitResult) -> void: hits.append(r))
	await physics(15)
	await frames(4)
	await shot("orbit")
	brain.intent.press(InputActions.INTERACT)
	await physics(24)
	await frames(6)
	print("capture: ballista mounted '%s'" % brain.device.using)
	await shot("mounted")

	# Turn and raise until the assist takes the core's lock point.
	var target: Vector3 = presenter.actors[&"keeper"].socket_world(&"torso")
	var to: Vector3 = target - devices.weapons.aim_transform(&"ballista").origin
	var want: Vector2 = Vector2(rad_to_deg(atan2(to.x, -to.z)), rad_to_deg(atan2(to.y, Vector2(to.x, to.z).length())))
	for i: int in 240:
		var off: Vector2 = want - devices.weapons.aim(&"ballista")
		if off.length() < 1.5:
			break
		brain.intent.move = off.normalized()
		await physics(1)
	brain.intent.move = Vector2.ZERO
	await physics(4)
	await frames(6)
	print("capture: ballista aim %s (wanted %s), assisted %s" % [str(devices.weapons.aim(&"ballista")), str(want), str(presenter.device_stage.sight().snapshot()["assisted"])])
	await shot("assisted")
	brain.intent.press(InputActions.ATTACK_LIGHT)
	await physics(8)
	await shot("bolt")
	await physics(50)
	await frames(4)
	for r: HitResult in hits:
		print("capture: ballista hit %s region %s hp %.0f part %.0f broken %s" % [r.defender_id, r.region_id, r.hp_damage, r.part_damage, str(r.part_broken)])
	await shot("hit")

	var side: Camera3D = look_from(stage, Vector3(7.5, 2.6, 5.0), Vector3(0.0, 1.4, 0.0))
	brain.intent.press(InputActions.ATTACK_LIGHT)
	await physics(7)
	await shot("side_bolt")
	side.queue_free()
	rig.camera.make_current()
	await physics(20)
	brain.intent.press(InputActions.ATTACK_LIGHT)
	await physics(100)
	await frames(4)
	print("capture: ballista ammo %d, reload left %.2f, core broken %s, hits %d" % [devices.ammo(&"ballista"), devices.weapons.reload_left(&"ballista"), str(encounter.fighter(&"keeper").combatant.parts.is_broken(&"core")), hits.size()])
	await shot("reloading")
	brain.intent.press(InputActions.INTERACT)
	await physics(40)
	await frames(8)
	print("capture: ballista left, using '%s', body visible %s" % [brain.device.using, str(player.body.visible)])
	await shot("left")
	await close(stage)


# The five placeholder bosses (S3.10), each loaded through the encounter
# presenter into its own arena scene with its bosses held still: the game
# camera's framing, then a wide fixed camera from the side. The duelist, giant
# (and its second arena, shown as a second fixed shot), sisters, colossus
# (with its ballista and sword) and crawler.
func _scenario_bosses() -> void:
	var roster: Dictionary = PlaceholderBosses.roster()
	for definition: EncounterDefinition in PlaceholderBosses.all_encounters():
		var label: String = String(definition.encounter_id).trim_prefix("placeholder_").trim_suffix("_fight")
		var stage: Node3D = Node3D.new()
		add_child(stage)
		var world: CombatWorld = CombatWorld.new()
		stage.add_child(world)
		var player: CombatActor = _standing_player(stage, Vector3(0.0, 0.0, 4.0))
		var brain: PlayerBrain = PlayerBrain.new(PlaceholderMoves.player_moveset(), player.combatant().defense.config)
		player.fighter.brain = brain
		var rig: CameraRig = CameraRig.new()
		rig.target_path = NodePath("../Player")
		stage.add_child(rig)
		var presenter: EncounterPresenter = EncounterPresenter.new()
		stage.add_child(presenter)
		await frames(2)
		var problems: PackedStringArray = await presenter.load_encounter(definition, roster, world, player)
		print("capture: bosses %s loaded, problems %s" % [label, str(problems)])
		var tallest: float = 0.0
		var centre: Vector3 = Vector3.ZERO
		for key: StringName in presenter.encounter.spawned_actors():
			presenter.encounter.brain_of(key).held = true
			var body_node: Node3D = presenter.actors[key].body
			centre += body_node.global_position
			tallest = maxf(tallest, roster_height(roster, definition, key))
		centre /= float(presenter.encounter.spawned_actors().size())
		await physics(20)
		await frames(6)
		await shot("%s_game" % label)
		var reach: float = maxf(tallest * 1.4, 8.0)
		var wide: Camera3D = look_from(stage, centre + Vector3(reach * 0.9, tallest * 0.35 + 1.5, reach * 1.1), centre + Vector3(0.0, tallest * 0.4, 0.0))
		await frames(6)
		await shot("%s_wide" % label)
		wide.queue_free()
		await close(stage)


# The colossus in a live fight (S3.F3): it walks its patrol; the player grabs
# its left shin from the floor and rides it while it walks on. Wide fixed
# shots from the side, and the game camera on the climb.
func _scenario_bosses_live() -> void:
	var stage: Node3D = Node3D.new()
	add_child(stage)
	var world: CombatWorld = CombatWorld.new()
	stage.add_child(world)
	var player: CombatActor = _standing_player(stage, Vector3(0.0, 0.0, 4.0))
	var brain: PlayerBrain = PlayerBrain.new(PlaceholderMoves.player_moveset(), player.combatant().defense.config)
	player.fighter.brain = brain
	var rig: CameraRig = CameraRig.new()
	rig.target_path = NodePath("../Player")
	stage.add_child(rig)
	var presenter: EncounterPresenter = EncounterPresenter.new()
	stage.add_child(presenter)
	await frames(2)
	var problems: PackedStringArray = await presenter.load_encounter(PlaceholderBosses.colossus_encounter(), PlaceholderBosses.roster(), world, player)
	var colossus: CombatActor = presenter.actors[&"boss"]
	var boss_brain: BossBrain = presenter.encounter.brain_of(&"boss")
	print("capture: bosses_live loaded, problems %s" % str(problems))
	var wide: Camera3D = look_from(stage, Vector3(30.0, 14.0, 26.0), Vector3(3.0, 9.0, 6.0))
	await physics(10)
	await frames(4)
	await shot("start")
	await physics(150)
	await frames(4)
	print("capture: bosses_live walking at %s, track time %.2f, state %d" % [str(colossus.body.global_position), boss_brain.track_player.time, boss_brain.state])
	await shot("walking")
	var shin: ClimbZoneDef = null
	for z: ClimbZoneDef in colossus.climb_zones:
		if z.zone_id == &"left_shin":
			shin = z
	var zw: Transform3D = colossus.climb_zone_world(shin.zone_id)
	var face: Vector3 = zw * Vector3(0.0, -shin.half_extents.y, shin.half_extents.z)
	var out: Vector3 = zw.basis.z.normalized() * 0.3
	player.teleport(Transform3D(Basis.IDENTITY, Vector3(face.x + out.x, 0.0, face.z + out.z)))
	# The camera side-on to the shin: the rig turns behind the climber on the
	# grab by itself (S3.F3b).
	rig.yaw = atan2(out.x, out.z) + PI * 0.5
	brain.intent.press(InputActions.INTERACT)
	await physics(2)
	brain.intent.move = Vector2(0.0, 1.0)
	await physics(60)
	brain.intent.move = Vector2.ZERO
	print("capture: bosses_live climbing %s, player at %s" % [str(brain.climb.climbing), str(player.body.global_position)])
	rig.camera.make_current()
	await frames(6)
	await shot("climbing_game")
	wide.make_current()
	await frames(4)
	await shot("climbing_wide")
	var behind: Camera3D = look_from(stage, player.body.global_position + out.normalized() * 14.0 + Vector3(4.0, 5.0, 0.0), player.body.global_position + Vector3(0.0, 1.0, 0.0))
	await frames(4)
	await shot("climbing_behind")
	behind.queue_free()
	wide.make_current()
	await physics(90)
	await frames(4)
	print("capture: bosses_live riding %s, colossus at %s, player at %s" % [str(brain.climb.climbing), str(colossus.body.global_position), str(player.body.global_position)])
	await shot("riding_wide")
	rig.camera.make_current()
	await frames(6)
	await shot("riding_game")
	wide.queue_free()
	await close(stage)


# S3.F3b: the robed sisters float in their band (0.4-0.7 m) in a live fight,
# and one of them attacks a standing player.
func _scenario_bosses_live_b() -> void:
	var stage: Node3D = Node3D.new()
	add_child(stage)
	var world: CombatWorld = CombatWorld.new()
	stage.add_child(world)
	var player: CombatActor = _standing_player(stage, Vector3(0.0, 0.0, 3.0))
	var brain: PlayerBrain = PlayerBrain.new(PlaceholderMoves.player_moveset(), player.combatant().defense.config)
	player.fighter.brain = brain
	var rig: CameraRig = CameraRig.new()
	rig.target_path = NodePath("../Player")
	stage.add_child(rig)
	var presenter: EncounterPresenter = EncounterPresenter.new()
	stage.add_child(presenter)
	await frames(2)
	var problems: PackedStringArray = await presenter.load_encounter(PlaceholderBosses.trio_encounter(), PlaceholderBosses.roster(), world, player)
	print("capture: bosses_live_b loaded, problems %s" % str(problems))
	# Low and side-on, so the gap under the robes shows against the floor.
	var side: Camera3D = look_from(stage, Vector3(9.0, 0.9, 1.0), Vector3(0.0, 0.9, -1.0))
	await physics(4)
	await frames(4)
	await shot("start_side")
	await physics(90)
	await frames(4)
	var keys: Array[StringName] = [&"sister_a", &"sister_b", &"sister_c"]
	var heights: PackedStringArray = PackedStringArray()
	for key: StringName in keys:
		heights.append("%s %.2f" % [key, presenter.actors[key].body.global_position.y])
	print("capture: bosses_live_b floating: %s" % ", ".join(heights))
	await shot("floating_side")
	rig.camera.make_current()
	await frames(6)
	await shot("floating_game")
	# Wait for a sister's attack to land on the standing player.
	var hp: float = player.combatant().health.hp
	var t: int = 0
	while player.combatant().health.hp >= hp and t < 900:
		await physics(1)
		t += 1
	print("capture: bosses_live_b hit after %.1f s, player hp %.0f -> %.0f" % [float(t) / 60.0, hp, player.combatant().health.hp])
	await frames(2)
	await shot("hit_game")
	side.make_current()
	await frames(4)
	await shot("hit_side")
	side.queue_free()
	await close(stage)
	await _crawler_live()


# S3.F3e: the crawler crawls its vault path in a fight, up the west wall and
# onto the ceiling, and drops on a player standing under its run.
func _crawler_live() -> void:
	var stage: Node3D = Node3D.new()
	add_child(stage)
	var world: CombatWorld = CombatWorld.new()
	stage.add_child(world)
	var player: CombatActor = _standing_player(stage, Vector3(-3.0, 0.0, -4.5))
	var brain: PlayerBrain = PlayerBrain.new(PlaceholderMoves.player_moveset(), player.combatant().defense.config)
	player.fighter.brain = brain
	player.combatant().health.set_max(100000.0, true)
	var rig: CameraRig = CameraRig.new()
	rig.target_path = NodePath("../Player")
	stage.add_child(rig)
	var presenter: EncounterPresenter = EncounterPresenter.new()
	stage.add_child(presenter)
	await frames(2)
	var problems: PackedStringArray = await presenter.load_encounter(PlaceholderBosses.crawler_encounter(), PlaceholderBosses.roster(), world, player)
	print("capture: bosses_live_b crawler loaded, problems %s" % str(problems))
	var crawler: CombatActor = presenter.actors[&"boss"]
	var driver: SurfaceCrawlerDriver = presenter.crawler_of(&"boss")
	# From the south-east corner, low: the west wall, the ceiling and the player.
	var side: Camera3D = look_from(stage, Vector3(7.0, 2.0, 7.0), Vector3(-4.0, 4.0, -5.5))
	side.fov = 70.0
	await physics(2 * 60)
	await frames(4)
	print("capture: bosses_live_b crawler on the wall at %s" % str(crawler.body.global_position))
	await shot("crawler_wall_side")
	var t: int = 0
	while not (crawler.fighter.clinging and driver.crawler.up.y < -0.95) and t < 600:
		await physics(1)
		t += 1
	await physics(10)
	await frames(4)
	print("capture: bosses_live_b crawler on the ceiling at %s, clinging %s" % [str(crawler.body.global_position), str(crawler.fighter.clinging)])
	await shot("crawler_ceiling_side")
	rig.camera.make_current()
	await frames(6)
	await shot("crawler_ceiling_game")
	side.make_current()
	t = 0
	while not driver.is_dropping() and t < 900:
		await physics(1)
		t += 1
	await physics(18)
	await frames(2)
	print("capture: bosses_live_b crawler falling at %s after %.1f s" % [str(crawler.body.global_position), float(t) / 60.0])
	await shot("crawler_falling_side")
	var hp: float = player.combatant().health.hp
	t = 0
	while player.combatant().health.hp >= hp and t < 120:
		await physics(1)
		t += 1
	await frames(2)
	print("capture: bosses_live_b crawler landed at %s, ring hit after %.2f s, player hp %.0f -> %.0f" % [str(crawler.body.global_position), float(t) / 60.0, hp, player.combatant().health.hp])
	await shot("crawler_ring_side")
	rig.camera.make_current()
	await frames(6)
	await shot("crawler_landed_game")
	side.queue_free()
	await close(stage)


# --- Playable fights (S3.F4) ---------------------------------------------------
# The list of placeholder fights, then the colossus and the duelist staged with
# the keyboard/pad player (nobody presses anything): the HUD, the hint and the
# game camera as the owner will see them at the M3 play.
func _scenario_play_fights() -> void:
	var select: FightSelect = (load("res://scenes/sandbox/fight_select.tscn") as PackedScene).instantiate() as FightSelect
	add_child(select)
	await frames(5)
	await shot("list")
	for i: int in [3, 0]:
		var problems: PackedStringArray = await select.start_fight(i)
		print("capture: play_fights %d loaded, problems %s" % [i, str(problems)])
		await frames(40)
		await shot("fight_%d" % i)
	select.show_menu()
	await frames(3)
	await shot("list_again")
	remove_child(select)
	await close(select)


# Feel systems in a playable fight (S4.F1, gate M4): the duelist fight with
# its FightFeel. Shots at the start, during a boss telegraph (warp held down),
# after hits on the player raise tension, and with the comfort distortion
# slider at 0. Labels carry the tension (t), the warp actually drawn (w) and
# the number of open telegraphs.
func _scenario_feel_fight() -> void:
	var select: FightSelect = (load("res://scenes/sandbox/fight_select.tscn") as PackedScene).instantiate() as FightSelect
	add_child(select)
	await frames(3)
	var problems: PackedStringArray = await select.start_fight(0)
	print("capture: feel_fight loaded, problems %s" % str(problems))
	var feel: FightFeel = select.feel
	var label: Callable = func(name_: String) -> String:
		return "%s_t%02d_w%02d_open%d" % [name_, int(round(feel.dread.core.tension * 100.0)), int(round(feel.stack.output.warp * 100.0)), feel.stack.open_telegraph_count()]
	await frames(20)
	await shot(label.call("start"))
	# Raise tension: hits on the player, as the duelist would land them.
	for n: int in 4:
		var r: HitResult = HitResult.new()
		r.attacker_id = &"duelist"
		r.defender_id = &"player"
		r.outcome = HitResult.Outcome.HIT
		r.hp_damage = 1.0
		EventBus.hit_resolved.emit(r)
	EventBus.special_confirmed.emit(&"duelist", &"special")
	await frames(10)
	await shot(label.call("tense"))
	var seen: bool = false
	for f: int in 600:
		await get_tree().physics_frame
		if feel.stack.open_telegraph_count() > 0:
			seen = true
			break
	print("capture: feel_fight telegraph seen %s, open %d" % [str(seen), feel.stack.open_telegraph_count()])
	# The mask falls over 0.08 s of real time; let it settle (a lead is 0.4 s
	# or more).
	await frames(2)
	await shot(label.call("telegraph" if seen else "no_telegraph"))
	for f: int in 120:
		await get_tree().physics_frame
		if feel.stack.open_telegraph_count() == 0:
			break
	await frames(2)
	await shot(label.call("after_telegraph"))
	var distortion_before: float = SettingsService.get_float("comfort/distortion")
	SettingsService.set_value("comfort/distortion", 0.0)
	await frames(10)
	await shot(label.call("comfort_0"))
	# Put the slider back and write it now: quit() skips the delayed save, and
	# a saved 0 would switch the distortion off in later runs and tests.
	SettingsService.set_value("comfort/distortion", distortion_before)
	SettingsService.save_now()
	await _feel_motion_shots(select)
	remove_child(select)
	await close(select)


# S4.F2: the camera breath and roll and the boss's uncanny motion at high
# tension, then with their sliders at 0, then the fight with the retro look
# off. Labels carry the FOV offset (f, tenths of a degree), the roll (r, tenths
# of a degree) and the uncanny scale (u, percent) at the moment of the shot.
func _feel_motion_shots(select: FightSelect) -> void:
	await select.start_fight(0)
	var feel: FightFeel = select.feel
	var label: Callable = func(name_: String) -> String:
		var u: float = feel.uncanny_layers()[0].dread_scale if not feel.uncanny_layers().is_empty() else -1.0
		return "%s_t%02d_f%02d_r%02d_u%03d" % [name_, int(round(feel.dread.core.tension * 100.0)), int(round(feel.camera_motion.fov_deg * 10.0)), int(round(rad_to_deg(feel.camera_motion.roll) * 10.0)), int(round(u * 100.0))]
	feel.dread.core.tension = 0.95
	# Near the top of a breath.
	for f: int in 300:
		await get_tree().process_frame
		if feel.camera_motion.fov_deg > 0.9 * DreadCameraMotion.BREATH_FOV_DEG * feel.camera_motion.breathing and feel.camera_motion.breathing > 0.7:
			break
	await shot(label.call("motion_high"))
	var keys: PackedStringArray = ["comfort/fov_effects", "comfort/camera_shake", "comfort/uncanny_motion", "display/retro_look"]
	var before: Array = []
	for key: String in keys:
		before.append(SettingsService.get_value(key))
	for key: String in ["comfort/fov_effects", "comfort/camera_shake", "comfort/uncanny_motion"]:
		SettingsService.set_value(key, 0.0)
	feel.dread.core.tension = 0.95
	await frames(20)
	await shot(label.call("motion_sliders_0"))
	SettingsService.set_value("display/retro_look", false)
	await frames(5)
	await shot(label.call("retro_off"))
	for i: int in keys.size():
		SettingsService.set_value(keys[i], before[i])
	SettingsService.save_now()


# --- Bot playtests (S3.16) -----------------------------------------------------
# The S3.11 player bot fights each placeholder boss in its arena, through the
# same encounter presenter, special director and HUD the game uses, for up to
# FIGHT_SECONDS of game time. A frame is saved every FIGHT_SHOT_EVERY seconds
# (the game camera and a wide fixed camera by turns) and at key moments:
# telegraph start, special confirm, phase change, part broken, death
# (labels ev_<kind>_...). tests/output/fights/<boss_id>.json gets the numbers
# and the rule breaks (FightLog). Run these with Godot's --fixed-fps 60 (as
# tools/ci/capture.sh does for fight_ scenarios): one 60 Hz step per rendered
# frame, so slow software rendering does not skip game time. Rendering is
# switched off between frames to save, which keeps a 60 s fight to a minute or
# two. The sheet of each fight is made by contact_sheet.py.
const FIGHT_SECONDS: float = 60.0
const FIGHT_SHOT_EVERY: float = 0.5
const FIGHT_EVENT_SHOTS: int = 24
# At least this long between two event frames of the same kind.
const FIGHT_EVENT_GAP: float = 4.0
const FIGHT_DIR: String = "res://tests/output/fights"
# After the fight ends, this long again so the end is seen.
const FIGHT_AFTERMATH: float = 1.5

var _fight_events: Array[Dictionary] = []


func _scenario_fight_duelist() -> void:
	await _bot_fight(PlaceholderBosses.duelist_encounter())


func _scenario_fight_giant() -> void:
	await _bot_fight(PlaceholderBosses.giant_encounter())


func _scenario_fight_sister() -> void:
	await _bot_fight(PlaceholderBosses.trio_encounter())


func _scenario_fight_colossus() -> void:
	await _bot_fight(PlaceholderBosses.colossus_encounter())


func _scenario_fight_crawler() -> void:
	await _bot_fight(PlaceholderBosses.crawler_encounter())


func _on_fight_event(kind: StringName, label: String) -> void:
	_fight_events.append({"kind": kind, "label": label})


func _bot_fight(definition: EncounterDefinition) -> void:
	var roster: Dictionary = PlaceholderBosses.roster()
	var stage: Node3D = Node3D.new()
	add_child(stage)
	var world: CombatWorld = CombatWorld.new()
	stage.add_child(world)
	var player: CombatActor = _standing_player(stage, Vector3(0.0, 0.0, 4.0))
	var brain: PlayerBrain = PlayerBrain.new(PlaceholderMoves.player_moveset(), player.combatant().defense.config)
	player.fighter.brain = brain
	var rig: CameraRig = CameraRig.new()
	rig.target_path = NodePath("../Player")
	stage.add_child(rig)
	var director: SpecialDirector = SpecialDirector.new()
	director.read_input = false
	stage.add_child(director)
	var view: SpecialPresentation = SpecialPresentation.new()
	stage.add_child(view)
	var presenter: EncounterPresenter = EncounterPresenter.new()
	stage.add_child(presenter)
	view.follow(director, presenter, rig)
	await frames(2)
	var problems: PackedStringArray = await presenter.load_encounter(definition, roster, world, player)
	var boss_id: StringName = presenter.encounter.main_boss_id()
	var label: String = _scenario.trim_prefix("fight_")
	print("capture: fight_%s loaded, problems %s" % [label, str(problems)])
	if not problems.is_empty():
		await close(stage)
		return
	# What a player sees (S4.F2): the fight's feel, without its sound.
	var feel: FightFeel = FightFeel.new()
	feel.with_sound = false
	feel.camera_rig = rig
	stage.add_child(feel)
	feel.bind(presenter, rig.camera)
	var driver: BotFightDriver = BotFightDriver.new()
	stage.add_child(driver)
	driver.bind(world, presenter.encounter, director, player)
	var fight_log: FightLog = driver.fight_log
	_fight_events.clear()
	fight_log.event_raised.connect(_on_fight_event)
	var tallest: float = 0.0
	for key: StringName in presenter.encounter.spawned_actors():
		tallest = maxf(tallest, roster_height(roster, definition, key))
	var reach: float = maxf(tallest * 1.4, 5.5)
	# A closed room (the crawler's vault) gets a camera in its south-east corner,
	# since the side-on one would end up behind a wall.
	var corner: Vector3 = Vector3.INF
	for key: StringName in presenter.encounter.spawned_actors():
		if presenter.encounter.boss_of(key).crawl_path != &"":
			corner = Vector3(7.0, 2.5, 7.0)
	var wide: Camera3D = look_from(stage, Vector3(0.0, 8.0, 20.0), Vector3.ZERO)
	wide.fov = 70.0 if corner != Vector3.INF else 75.0
	rig.camera.make_current()
	RenderingServer.render_loop_enabled = false
	var timed: int = 0
	var event_frames: int = 0
	var next_timed: float = 0.0
	var last_event: Dictionary = {}
	var queued: Array[Dictionary] = []
	var over_at: float = -1.0
	while fight_log.clock < FIGHT_SECONDS + FIGHT_AFTERMATH:
		await physics(1)
		if presenter.encounter.is_over() and over_at < 0.0:
			over_at = fight_log.clock
		if over_at >= 0.0 and fight_log.clock >= over_at + FIGHT_AFTERMATH:
			break
		if over_at < 0.0 and fight_log.clock >= FIGHT_SECONDS:
			break
		# New moments wait a moment so the frame shows them: a wind-up a little
		# way in, a special once its camera is on.
		for e: Dictionary in _fight_events:
			var kind: StringName = e["kind"]
			var gap_ok: bool = not last_event.has(kind) or fight_log.clock - float(last_event[kind]) >= FIGHT_EVENT_GAP
			var rare: bool = kind != FightLog.KIND_TELEGRAPH and kind != FightLog.KIND_SPECIAL
			if (gap_ok or rare) and event_frames + queued.size() < FIGHT_EVENT_SHOTS:
				var delay: float = 0.25 if kind == FightLog.KIND_TELEGRAPH else (0.3 if kind == FightLog.KIND_SPECIAL else 0.05)
				queued.append({"due": fight_log.clock + delay, "label": "ev_%s_%s" % [kind, e["label"]]})
				last_event[kind] = fight_log.clock
		_fight_events.clear()
		var name_: String = ""
		if not queued.is_empty() and float(queued[0]["due"]) <= fight_log.clock:
			var next: Dictionary = queued.pop_front()
			name_ = next["label"]
			event_frames += 1
		elif fight_log.clock >= next_timed and over_at < 0.0:
			next_timed = fight_log.clock + FIGHT_SHOT_EVERY
			name_ = "t%05.1f_%s" % [fight_log.clock, "game" if timed % 2 == 0 else "wide"]
			timed += 1
		if name_ != "":
			var use_wide: bool = name_.ends_with("_wide") or (name_.begins_with("ev_") and event_frames % 2 == 0)
			if use_wide:
				_aim_wide(wide, presenter, player, reach, tallest, corner)
				wide.make_current()
			else:
				rig.camera.make_current()
			# The telegraph ring is placed by the camera in use.
			feel.camera = wide if use_wide else rig.camera
			RenderingServer.render_loop_enabled = true
			await frames(1)
			await shot(name_)
			RenderingServer.render_loop_enabled = false
	RenderingServer.render_loop_enabled = true
	driver.finish()
	var report: Dictionary = fight_log.report({"timed_frames": timed, "event_frames": event_frames, "frames": timed + event_frames})
	fight_log.detach()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FIGHT_DIR))
	var file: FileAccess = FileAccess.open(ProjectSettings.globalize_path("%s/%s.json" % [FIGHT_DIR, boss_id]), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(report, "\t", true))
		file.close()
	print("capture: fight_%s %s after %.1f s, ttk %.1f, damage taken %.0f%%, specials %s, %d frame(s), %d rule break(s)" % [label, report["outcome"], report["seconds"], report["time_to_kill"], float(report["damage_taken_ratio"]) * 100.0, str(report["specials"]), int(report["frames"]), fight_log.rule_break_count()])
	for row: Dictionary in report["rule_breaks"]:
		print("capture: fight_%s RULE BREAK %s x%d: %s" % [label, row["kind"], int(row["count"]), row["detail"]])
	await close(stage)


# The wide camera looks at the middle of the player and the bosses from the
# side, far enough back for the tallest of them.
func _aim_wide(cam: Camera3D, presenter: EncounterPresenter, player: CombatActor, reach: float, tallest: float, corner: Vector3) -> void:
	var centre: Vector3 = player.body.global_position
	var count: float = 1.0
	for key: StringName in presenter.encounter.spawned_actors():
		centre += presenter.actors[key].body.global_position
		count += 1.0
	centre /= count
	if corner != Vector3.INF:
		cam.look_at_from_position(corner, centre + Vector3(0.0, 2.0, 0.0), Vector3.UP)
		return
	var toward: Vector3 = Vector3(centre.x, 0.0, centre.z).normalized()
	if toward.length() < 0.1:
		toward = Vector3.BACK
	var side: Vector3 = Vector3.UP.cross(toward).normalized()
	cam.look_at_from_position(centre + side * reach * 0.9 + toward * reach * 0.7 + Vector3(0.0, tallest * 0.35 + 2.0, 0.0), centre + Vector3(0.0, tallest * 0.35, 0.0), Vector3.UP)


# The standing height of an encounter actor's boss.
func roster_height(roster: Dictionary, definition: EncounterDefinition, key: StringName) -> float:
	var boss: BossDefinition = roster[definition.actor(key).boss_id]
	return boss.height


# Retro look (S4.5): the retro material on a checkered floor and mannequins,
# with the 3D view at half resolution (nearest). Shots: the look on at the
# default strength; the same with strong dithering, few colours and a coarse
# snap grid so the effects can be judged; the look turned off; the glow term
# at 0 and 1; and the distance fade.
func _scenario_retro() -> void:
	var stage: Node3D = Node3D.new()
	add_child(stage)
	stage.add_child(_sky(Color(0.05, 0.06, 0.09), false))
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, -30.0, 0.0)
	stage.add_child(sun)
	var checker: Image = Image.create(8, 8, false, Image.FORMAT_RGB8)
	for y: int in 8:
		for x: int in 8:
			checker.set_pixel(x, y, Color(0.75, 0.7, 0.62) if (x + y) % 2 == 0 else Color(0.18, 0.16, 0.2))
	var floor_material: ShaderMaterial = PsxMaterial.create(Color.WHITE, ImageTexture.create_from_image(checker))
	var floor_mesh: MeshInstance3D = MeshInstance3D.new()
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(60.0, 60.0)
	plane.subdivide_width = 24
	plane.subdivide_depth = 24
	floor_mesh.mesh = plane
	floor_mesh.material_override = floor_material
	stage.add_child(floor_mesh)
	var materials: Array[ShaderMaterial] = [floor_material]
	var body_materials: Array[ShaderMaterial] = []
	for entry: Array in [[-3.0, Color(0.55, 0.5, 0.45)], [0.0, Color(0.5, 0.1, 0.12)], [3.0, Color(0.4, 0.45, 0.55)]]:
		var rig: Node3D = MannequinFactory.humanoid()
		rig.position = Vector3(float(entry[0]), 0.0, 0.0)
		stage.add_child(rig)
		var material: ShaderMaterial = PsxMaterial.create(entry[1] as Color)
		PsxMaterial.apply_to_tree(rig, material)
		body_materials.append(material)
	materials.append_array(body_materials)
	var giant: Node3D = MannequinFactory.giant(9.0)
	giant.position = Vector3(0.0, 0.0, -14.0)
	stage.add_child(giant)
	var giant_material: ShaderMaterial = PsxMaterial.create(Color(0.45, 0.4, 0.38))
	PsxMaterial.apply_to_tree(giant, giant_material)
	materials.append(giant_material)
	var camera: Camera3D = look_from(stage, Vector3(0.0, 2.4, 9.0), Vector3(0.0, 1.6, 0.0))
	var viewport: Viewport = get_viewport()
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_NEAREST
	viewport.scaling_3d_scale = 0.5
	for material: ShaderMaterial in materials:
		PsxMaterial.apply_params(material, RenderSettings.psx_params_for(true, 1.0))
		PsxMaterial.apply_params(material, {PsxMaterial.AFFINE: true, PsxMaterial.FADE_START: 30.0, PsxMaterial.FADE_END: 60.0})
	await frames(4)
	await shot("look_on")
	for material: ShaderMaterial in materials:
		PsxMaterial.apply_params(material, {
			PsxMaterial.SNAP_RESOLUTION: Vector2(96.0, 54.0),
			PsxMaterial.DITHER: 1.0,
			PsxMaterial.COLOR_LEVELS: 5.0,
		})
	await frames(4)
	await shot("look_strong")
	for material: ShaderMaterial in materials:
		PsxMaterial.apply_params(material, RenderSettings.psx_params_for(false, 1.0))
		PsxMaterial.apply_params(material, {PsxMaterial.AFFINE: false, PsxMaterial.SNAP_RESOLUTION: RenderSettings.SNAP_RESOLUTION})
	viewport.scaling_3d_scale = 1.0
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	await frames(4)
	await shot("look_off")
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_NEAREST
	viewport.scaling_3d_scale = 0.5
	for material: ShaderMaterial in materials:
		PsxMaterial.apply_params(material, RenderSettings.psx_params_for(true, 1.0))
	PsxMaterial.set_glow(body_materials[0], 0.0)
	PsxMaterial.set_glow(body_materials[1], 0.5)
	PsxMaterial.set_glow(body_materials[2], 1.0)
	await frames(4)
	await shot("glow_0_half_1")
	PsxMaterial.set_glow(body_materials[0], 0.0)
	PsxMaterial.set_glow(body_materials[1], 0.0)
	PsxMaterial.set_glow(body_materials[2], 0.0)
	for material: ShaderMaterial in materials:
		PsxMaterial.apply_params(material, {PsxMaterial.FADE_START: 6.0, PsxMaterial.FADE_END: 22.0})
	await frames(4)
	await shot("distance_fade")
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale = 1.0
	camera.queue_free()
	await close(stage)



# The stage the distortion and dread scenarios share: a dark sky, a sun, a
# checkered retro floor and three figures (grey, red, blue).
func _build_feel_stage(stage: Node3D) -> void:
	stage.add_child(_sky(Color(0.05, 0.06, 0.09), false))
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, -30.0, 0.0)
	stage.add_child(sun)
	var checker: Image = Image.create(8, 8, false, Image.FORMAT_RGB8)
	for y: int in 8:
		for x: int in 8:
			checker.set_pixel(x, y, Color(0.75, 0.7, 0.62) if (x + y) % 2 == 0 else Color(0.18, 0.16, 0.2))
	var floor_material: ShaderMaterial = PsxMaterial.create(Color.WHITE, ImageTexture.create_from_image(checker))
	var floor_mesh: MeshInstance3D = MeshInstance3D.new()
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(60.0, 60.0)
	floor_mesh.mesh = plane
	floor_mesh.material_override = floor_material
	stage.add_child(floor_mesh)
	for entry: Array in [[-3.0, Color(0.55, 0.5, 0.45)], [0.0, Color(0.7, 0.12, 0.12)], [3.0, Color(0.35, 0.5, 0.75)]]:
		var rig: Node3D = MannequinFactory.humanoid()
		rig.position = Vector3(float(entry[0]), 0.0, 0.0)
		stage.add_child(rig)
		PsxMaterial.apply_to_tree(rig, PsxMaterial.create(entry[1] as Color))


# Distortion stack and telegraph overlay (S4.6): the same three figures and a
# checkered floor, then the full-screen distortion at several settings. Shots:
# every channel off; each channel on its own at full (chromatic, warp,
# vignette, desaturation, grain with scan lines); the whole stack at once; the
# same with a telegraph open (warp drops to 20 %); the telegraph highlights
# (a ring, a heavy double ring, a perilous sigil) drawn above the distortion;
# and the photosensitivity level.
func _scenario_distortion() -> void:
	var stage: Node3D = Node3D.new()
	add_child(stage)
	_build_feel_stage(stage)
	var camera: Camera3D = look_from(stage, Vector3(0.0, 2.2, 8.0), Vector3(0.0, 1.5, 0.0))
	var stack: DistortionStack = DistortionStack.new()
	add_child(stack)
	var overlay: TelegraphOverlay = TelegraphOverlay.new()
	add_child(overlay)
	# Held still: the pulse and the grain are advanced by hand.
	stack.set_process(false)
	overlay.set_process(false)
	var settle: Callable = func(seconds: float) -> void:
		for i: int in int(seconds * 60.0):
			stack.step(1.0 / 60.0)
	await frames(3)
	stack.set_channels(DistortionParams.new())
	settle.call(0.1)
	await frames(2)
	await shot("off")
	for channel: StringName in [&"chromatic", &"warp", &"vignette", &"desaturation"]:
		stack.set_channels(DistortionParams.from_dict({channel: 1.0}))
		settle.call(1.0)
		await frames(2)
		await shot(String(channel))
	stack.set_channels(DistortionParams.from_dict({&"grain": 1.0, &"scanlines": 1.0}))
	settle.call(0.2)
	await frames(2)
	await shot("grain_scanlines")
	var everything: DistortionParams = DistortionParams.from_dict({
		&"chromatic": 0.8, &"warp": 1.0, &"vignette": 0.9, &"desaturation": 0.5,
		&"grain": 0.6, &"scanlines": 0.3, &"pulse_rate": 1.2,
	})
	stack.set_channels(everything)
	settle.call(1.0)
	await frames(2)
	await shot("stack_full")
	stack.open_telegraph(&"boss")
	settle.call(0.5)
	await frames(2)
	await shot("stack_telegraph_open")
	var ring: TelegraphCue = TelegraphCue.new()
	ring.glow = true
	ring.lead_time = 0.5
	var heavy: TelegraphCue = TelegraphCue.new()
	heavy.glow = true
	heavy.lead_time = 0.5
	heavy.danger = TelegraphCue.Danger.HEAVY
	var perilous: TelegraphCue = TelegraphCue.new()
	perilous.glow = true
	perilous.lead_time = 0.5
	perilous.danger = TelegraphCue.Danger.PERILOUS
	overlay.open(&"left", ring, TelegraphOverlay.screen_point_of(camera, Vector3(-3.0, 1.2, 0.0)))
	overlay.open(&"mid", heavy, TelegraphOverlay.screen_point_of(camera, Vector3(0.0, 1.2, 0.0)))
	overlay.open(&"right", perilous, TelegraphOverlay.screen_point_of(camera, Vector3(3.0, 1.2, 0.0)))
	overlay.advance(0.3)
	await frames(2)
	await shot("telegraph_highlights_closing")
	overlay.advance(0.2)
	await frames(2)
	await shot("telegraph_highlights_at_hit")
	var settings: GameSettings = GameSettings.new()
	settings.set_value("comfort/photosensitivity_mode", true)
	stack.mixer.apply_settings(settings)
	stack.close_telegraph(&"boss")
	settle.call(1.0)
	await frames(2)
	await shot("photosensitivity")
	stack.queue_free()
	overlay.queue_free()
	camera.queue_free()
	await close(stage)


# Dread Director (S4.1): the distortion stage driven by a DreadDirector from
# bus events instead of fixed channels, with the default profile. Shots: the
# calm start (phase 1 baseline); after three hits on the player; after two
# boss specials; the same with a boss telegraph open (warp drops to 20 %);
# phase 2 (the change peaks at 1.0 and starts the refractory period) 4 s on;
# and 20 s later, back near the phase 2 baseline. Each label carries the tension.
func _scenario_dread() -> void:
	var stage: Node3D = Node3D.new()
	add_child(stage)
	_build_feel_stage(stage)
	var camera: Camera3D = look_from(stage, Vector3(0.0, 2.2, 8.0), Vector3(0.0, 1.5, 0.0))
	var stack: DistortionStack = DistortionStack.new()
	add_child(stack)
	var director: DreadDirector = DreadDirector.new()
	add_child(director)
	director.distortion_stack = stack
	# Held still: time is advanced by hand.
	stack.set_process(false)
	director.set_process(false)
	director.start_for(&"")
	var settle: Callable = func(seconds: float) -> void:
		for i: int in int(seconds * 60.0):
			director.step(1.0 / 60.0)
			stack.step(1.0 / 60.0)
	var label: Callable = func(name_: String) -> String:
		return "%s_t%02d" % [name_, int(round(director.core.tension * 100.0))]
	await frames(3)
	settle.call(0.5)
	await frames(2)
	await shot(label.call("calm"))
	for n: int in 3:
		var r: HitResult = HitResult.new()
		r.attacker_id = &"boss"
		r.defender_id = director.player_id
		r.outcome = HitResult.Outcome.HIT
		r.hp_damage = 12.0
		EventBus.hit_resolved.emit(r)
		settle.call(0.3)
	await frames(2)
	await shot(label.call("three_hits"))
	EventBus.special_confirmed.emit(&"boss", &"special")
	EventBus.special_confirmed.emit(&"boss", &"special")
	settle.call(0.5)
	await frames(2)
	await shot(label.call("two_specials"))
	EventBus.telegraph_started.emit(&"boss", {"strength": 1.0, "lead_time": 2.0})
	settle.call(0.5)
	await frames(2)
	await shot(label.call("telegraph_open"))
	settle.call(2.0)
	EventBus.boss_phase_changed.emit(&"boss", 1)
	settle.call(4.0)
	await frames(2)
	await shot(label.call("phase2_4s"))
	settle.call(20.0)
	await frames(2)
	await shot(label.call("phase2_24s"))
	director.queue_free()
	stack.queue_free()
	camera.queue_free()
	await close(stage)


# Presentation modes (S5.8): the same three figures under each preset, drawn
# by a PresentationModeDirector through the distortion stack. Shots: no mode;
# flashback, dream, hallucination and delusion at full strength; dream and
# flashback on together (the larger image value of each channel shows); and
# hallucination with a telegraph open (warp and ghosting drop to 20 %).
# Panel tint, UI tint and the audio low-pass are numbers only for now: the
# comic presenter and the UI read them later (S5.6), so there is nothing to see.
func _scenario_presentation_modes() -> void:
	var stage: Node3D = Node3D.new()
	add_child(stage)
	_build_feel_stage(stage)
	var camera: Camera3D = look_from(stage, Vector3(0.0, 2.2, 8.0), Vector3(0.0, 1.5, 0.0))
	var stack: DistortionStack = DistortionStack.new()
	add_child(stack)
	var director: PresentationModeDirector = PresentationModeDirector.new()
	add_child(director)
	director.distortion_stack = stack
	director.drive_audio = false
	# Held still: time is advanced by hand.
	stack.set_process(false)
	director.set_process(false)
	var settle: Callable = func(seconds: float) -> void:
		for i: int in int(seconds * 60.0):
			director.step(1.0 / 60.0)
			stack.step(1.0 / 60.0)
	await frames(3)
	settle.call(0.2)
	await frames(2)
	await shot("off")
	for id: StringName in PlaceholderPresentationModes.ids():
		director.set_mode(id, true, 0.5)
		settle.call(1.0)
		await frames(2)
		await shot(String(id))
		director.set_mode(id, false, 0.0)
		settle.call(0.1)
	director.set_mode(&"dream", true, 0.0)
	director.set_mode(&"flashback", true, 0.0)
	settle.call(1.0)
	await frames(2)
	await shot("dream_and_flashback")
	director.controller.clear(0.0)
	settle.call(0.1)
	director.set_mode(&"hallucination", true, 0.0)
	settle.call(1.0)
	stack.open_telegraph(&"boss")
	settle.call(0.5)
	await frames(2)
	await shot("hallucination_telegraph_open")
	stack.close_telegraph(&"boss")
	director.queue_free()
	stack.queue_free()
	camera.queue_free()
	await close(stage)


# Settings menu (S4.10) over the sandbox: the audio, display, comfort,
# captions (with a big caption size and no background, to see the preview)
# and controls tabs, then the controls tab after a swap and scrolled down.
func _scenario_settings_menu() -> void:
	var sb: Node = await open_sandbox()
	var saved: Dictionary = SettingsService.settings.to_dict()
	var menu: SettingsMenu = SettingsMenu.new()
	menu.pause_game = false
	sb.add_child(menu)
	await frames(3)
	menu.open()
	await frames(5)
	await shot("audio")
	menu.show_tab(SettingsMenuModel.TAB_DISPLAY)
	await frames(3)
	await shot("display")
	menu.show_tab(SettingsMenuModel.TAB_COMFORT)
	var photo: Control = menu.control_for("comfort/photosensitivity_mode")
	photo.focus_entered.emit()
	await frames(3)
	await shot("comfort")
	menu.show_tab(SettingsMenuModel.TAB_CAPTIONS)
	SettingsService.set_value("captions/size", 1.5)
	SettingsService.set_value("captions/background_opacity", 0.3)
	await frames(3)
	print("capture: settings_menu caption preview %s" % str(menu.caption_preview()))
	await shot("captions")
	menu.show_tab(SettingsMenuModel.TAB_CONTROLS)
	await frames(3)
	await shot("controls")
	menu.start_listening("jump", RebindModel.FAMILY_PAD)
	menu.bind_input("dodge", {"type": "key", "code": int(KEY_Q)})
	await frames(3)
	for scroll: Node in menu.find_children("*", "ScrollContainer", true, false):
		var container: ScrollContainer = scroll as ScrollContainer
		if container.is_visible_in_tree():
			container.scroll_vertical = 100000
	await frames(3)
	print("capture: settings_menu status '%s'" % menu.status_text())
	await shot("controls_scrolled")
	menu.close()
	for key: String in saved.keys():
		SettingsService.set_value(key, saved[key])
	# quit() skips the delayed save; write the restored values now.
	SettingsService.save_now()
	await close(sb)


# Comic presenter (S5.6): the placeholder comic played through a Sequencer and
# ComicStage over an empty scene. Shots: the first panel fading in; its narration
# box; the live 3D panel sliding in; its speech balloon; the eye bleeding over
# the page (halfway, then full, with a found collectible and a glint); the
# choice; the page turning; the new page; then a long line, a shout and a
# thought balloon with a larger caption size.
func _scenario_comic() -> void:
	var sb: Node = Node.new()
	add_child(sb)
	var saved_size: float = SettingsService.settings.get_float("captions/size")
	SettingsService.set_value("captions/size", 1.0)
	var presenter: ComicPresenter = ComicPresenter.new()
	for page: ComicPageDef in PlaceholderComic.pages():
		presenter.add_page(page)
	sb.add_child(presenter)
	# Time is advanced by hand, so the transitions can be caught halfway.
	presenter.set_process(false)
	var sequencer: Sequencer = Sequencer.new()
	var roll: Callable = func(seconds: float) -> void:
		for i: int in int(round(seconds * 60.0)):
			sequencer.tick(1.0 / 60.0)
			presenter.advance(1.0 / 60.0)
	var read_on: Callable = func() -> void:
		sequencer.press(InputActions.INTERACT)
		sequencer.tick(1.0 / 60.0)
	sequencer.play(PlaceholderComic.sequence(), ComicStage.new(presenter, sequencer))
	roll.call(0.17)
	await frames(3)
	await shot("fade_halfway")
	roll.call(0.4)
	read_on.call()
	await frames(3)
	await shot("narration")
	read_on.call()
	roll.call(0.15)
	await frames(3)
	await shot("slide_halfway")
	roll.call(1.0)
	read_on.call()
	await frames(5)
	await shot("speech_live_panel")
	read_on.call()
	roll.call(0.25)
	await frames(3)
	await shot("bleed_halfway")
	roll.call(1.0)
	var view: ComicPanelView = presenter.panel_view(&"eye")
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = view.position + view.def.hotspots[0].rect.get_center() * view.size
	presenter._unhandled_input(motion)
	roll.call(0.1)
	await frames(3)
	await shot("bleed_full_glint")
	print("capture: comic examine %s" % presenter.examine_at(motion.position))
	await frames(3)
	await shot("found_mark")
	read_on.call()
	await frames(5)
	await shot("choice")
	presenter.choice_buttons()[0].pressed.emit()
	sequencer.tick(1.0 / 60.0)
	roll.call(0.3)
	await frames(3)
	await shot("page_turning")
	roll.call(1.0)
	await frames(3)
	await shot("page_two")
	sequencer.abort(&"capture")
	presenter.show_panel(PlaceholderComic.PAGE_ONE, &"corridor", ComicReveal.FADE)
	presenter.show_panel(PlaceholderComic.PAGE_ONE, &"keeper", ComicReveal.FADE)
	presenter.complete_reveals()
	SettingsService.set_value("captions/size", 1.5)
	presenter.show_line(PlaceholderComic.SPEAKER, "COMIC_DEMO_LONG")
	await frames(5)
	await shot("long_line_size_150")
	print("capture: comic long line font %d fits %s" % [presenter.balloon().fitted.font_size, str(presenter.balloon().fitted.fits)])
	var slot: ComicBalloonSlot = presenter.panel_view(&"keeper").def.balloons[0]
	slot.style = ComicBalloonSlot.BalloonStyle.SHOUT
	presenter.show_line(PlaceholderComic.SPEAKER, "COMIC_DEMO_SHOUT")
	await frames(3)
	await shot("shout")
	slot.style = ComicBalloonSlot.BalloonStyle.THOUGHT
	presenter.show_line(PlaceholderComic.SPEAKER, "COMIC_DEMO_THOUGHT")
	presenter.show_input_hint(InputActions.INTERACT)
	await frames(3)
	await shot("thought_and_hint")
	SettingsService.set_value("captions/size", saved_size)
	# quit() skips the delayed save; write the restored value now.
	SettingsService.save_now()
	await close(sb)


# The placeholder run (S5.10): menu, opening, choices, a bridge between two
# stubs, their fights in their own colours, the halfway path scene, the ending
# and the end screen, on a save store of its own. Fights are won by the debug
# key; the stretches between are played headless.
func _scenario_run() -> void:
	var dir: String = "user://capture_run_%d" % Time.get_ticks_usec()
	var previous: RunSession = RunService.session
	RunService.use_session(RunSession.new(SaveStore.new(dir)))
	var demo: RunDemo = (load("res://scenes/sandbox/run_demo.tscn") as PackedScene).instantiate() as RunDemo
	demo.seed_override = 21
	add_child(demo)
	await frames(5)
	await shot("menu")
	demo.start_run(13)
	await _run_settle(demo)
	await shot("opening")
	await _run_read(demo, RunDemo.Screen.CHOICE)
	await _run_settle(demo)
	await shot("first_choice")
	demo.sequencer.choose(0)
	await _run_read(demo, RunDemo.Screen.STORY)
	await _run_settle(demo)
	await shot("introduction")
	await _run_to_fight(demo)
	await shot("first_stub")
	demo.debug_win()
	await frames(3)
	await shot("victory")
	demo._process(RunDemo.RESULT_DELAY)
	demo.press_on()
	await _run_settle(demo)
	await shot("resolution")
	await _run_read(demo, RunDemo.Screen.CHOICE)
	await _run_settle(demo)
	await shot("choice_by_clue")
	demo.sequencer.choose(0)
	await _run_read(demo, RunDemo.Screen.STORY)
	await _run_settle(demo)
	await shot("bridge")
	await _run_to_fight(demo)
	await shot("second_stub")

	# Half way: the path scene.
	demo.show_menu()
	await frames(3)
	await shot("menu_continue")
	_run_play_headless(demo.flow, 7)
	demo.continue_run()
	for i: int in 300:
		if demo.rail != null:
			break
		demo.sequencer.press(InputActions.INTERACT)
		await frames(1)
	await physics(60)
	await frames(3)
	await shot("halfway_path")
	await _run_read(demo, RunDemo.Screen.CHOICE)

	# The last fight and the ending.
	demo.show_menu()
	_run_play_headless(demo.flow, 12)
	demo.continue_run()
	await _run_to_fight(demo)
	await shot("last_stub")
	demo.debug_win()
	demo._process(RunDemo.RESULT_DELAY)
	demo.press_on()
	for i: int in 300:
		if demo.sequencer.sequence != null and demo.sequencer.sequence.sequence_id == PlaceholderStory.ENDING_FIRST:
			break
		demo.sequencer.press(InputActions.INTERACT)
		await frames(1)
	await _run_settle(demo)
	await shot("ending")
	await _run_read(demo, RunDemo.Screen.END)
	await frames(3)
	await shot("end_screen")

	await close(demo)
	RunService.use_session(previous)
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)


# Waits for a line or a choice on the comic page, its panels revealed.
func _run_settle(demo: RunDemo) -> void:
	for i: int in 200:
		if demo.comic.balloon().visible or not demo.comic.choice_buttons().is_empty():
			break
		await frames(1)
	demo.comic.complete_reveals()
	await frames(3)


# Presses through the story until the screen is `wanted` (or a fight begins).
func _run_read(demo: RunDemo, wanted: RunDemo.Screen) -> void:
	for i: int in 600:
		await frames(1)
		if demo.screen == wanted or demo.screen == RunDemo.Screen.LOADING or demo.screen == RunDemo.Screen.FIGHT:
			return
		if demo.rail != null:
			demo.rail.sequencer.press(InputActions.INTERACT)
			demo.rail.sequencer.skip()
			demo.rail.sequencer.choose(0)
		elif demo.comic.choice_buttons().is_empty():
			demo.sequencer.press(InputActions.INTERACT)
		else:
			demo.sequencer.choose(0)


func _run_to_fight(demo: RunDemo) -> void:
	await _run_read(demo, RunDemo.Screen.FIGHT)
	for i: int in 600:
		if demo.screen == RunDemo.Screen.FIGHT:
			break
		await frames(1)
	await physics(50)
	await frames(3)
	print("capture: run fights %s (attempt %d)" % [demo.flow.next_boss, demo.stage.presenter.attempt])


# Plays the run on without showing it, until `bosses` are beaten.
func _run_play_headless(flow: RunFlow, bosses: int) -> void:
	flow.resume()
	while flow.session.boss_index() < bosses:
		if flow.step() == RunFlow.Step.AFTERMATH:
			for beat: RunBeat in flow.aftermath():
				flow.beat_played(beat)
			flow.finish_aftermath()
		if flow.step() == RunFlow.Step.CHOOSE:
			flow.choose(flow.candidates()[0].boss_id)
		flow.finish_approach()
		flow.begin_fight()
		flow.finish_fight(Encounter.OUTCOME_VICTORY)
