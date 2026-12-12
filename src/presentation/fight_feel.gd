class_name FightFeel
extends Node
# The stage 4 feel systems in a staged fight (S4.F1, found in the M4 gate
# check): a Dread Director with its DistortionStack, the TelegraphOverlay, the
# synthesised dread bed (SynthBed) and the placeholder music (MusicPlayer).
# The scene that runs a fight adds one beside its EncounterPresenter and calls
# bind() once the encounter has loaded; one FightFeel serves one fight.
#
# Telegraphs: a TelegraphTracker reads every boss fighter's running action and
# emits `EventBus.telegraph_started` (marked "tracked") at `lead_time` before
# the first active frame and `EventBus.telegraph_ended` at that frame, or when
# the move ends first, on the action's own clock. The director keeps the
# image readable meanwhile (D-22); a glowing move (D-33) also gets the
# overlay ring, whose progress follows the same action time, so a slowed boss
# closes its ring on the hit, not before.
#
# The rest of stage 4 (S4.F2): a HapticsDirector on the player's health; the
# director's camera channels as FOV breathing and roll on `camera_rig`, and its
# uncanny channel on every boss mannequin's uncanny layers
# (`EventBus.dread_changed`); the retro look on the fight's meshes
# (RetroDresser on this node's parent); and the director switched off while
# `in_cutscene()`.

var dread: DreadDirector = null
var stack: DistortionStack = null
var overlay: TelegraphOverlay = null
var synth: SynthBed = null
var music: MusicPlayer = null
var haptics: HapticsDirector = null
var retro: RetroDresser = null
var camera_motion: DreadCameraMotion = DreadCameraMotion.new()
var tracker: TelegraphTracker = TelegraphTracker.new()
# Set before adding to skip the sound (tests that only look at the image).
var with_sound: bool = true
var camera: Camera3D = null
# The rig that breathes and rolls with the dread (the scene sets it; no rig,
# no camera motion).
var camera_rig: CameraRig = null
# The fight's music and the section it starts in (the scene sets them; no
# track, no music).
var music_track: MusicTrackDefinition = null
var music_section: StringName = &""

var _encounter: Encounter = null
var _presenter: EncounterPresenter = null
# actor_id -> actor key in the encounter.
var _keys: Dictionary = {}
# The bosses' uncanny layers, and the director's last channels.
var _uncanny: Array[UncannyModifier] = []
var _channels: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	stack = DistortionStack.new()
	stack.name = "DistortionStack"
	add_child(stack)
	overlay = TelegraphOverlay.new()
	overlay.name = "TelegraphOverlay"
	add_child(overlay)
	dread = DreadDirector.new()
	dread.name = "DreadDirector"
	dread.distortion_stack = stack
	add_child(dread)
	haptics = HapticsDirector.new()
	haptics.name = "Haptics"
	add_child(haptics)
	retro = RetroDresser.new()
	retro.name = "RetroDresser"
	add_child(retro)
	EventBus.dread_changed.connect(_on_dread_changed)
	if with_sound:
		synth = SynthBed.new()
		synth.name = "SynthBed"
		add_child(synth)
		music = MusicPlayer.new()
		music.name = "MusicPlayer"
		add_child(music)


func _exit_tree() -> void:
	for actor_id: StringName in tracker.open_ids():
		EventBus.telegraph_ended.emit(actor_id)
	if EventBus.dread_changed.is_connected(_on_dread_changed):
		EventBus.dread_changed.disconnect(_on_dread_changed)
	# Whatever stays behind moves as authored again.
	for m: UncannyModifier in _uncanny:
		if is_instance_valid(m):
			m.dread_scale = 1.0
	_uncanny.clear()
	if camera_rig != null and is_instance_valid(camera_rig):
		camera_rig.dread_fov_deg = 0.0
		camera_rig.dread_roll = 0.0
	if _encounter != null and _encounter.actor_spawned.is_connected(_on_actor_spawned):
		_encounter.actor_spawned.disconnect(_on_actor_spawned)
	if synth != null:
		synth.stop()
	if music != null:
		music.stop(0.0)


# Starts the feel for the presenter's loaded encounter, seen through `view`.
func bind(presenter: EncounterPresenter, view: Camera3D) -> void:
	_presenter = presenter
	_encounter = presenter.encounter
	camera = view
	tracker = TelegraphTracker.new()
	_keys.clear()
	_uncanny.clear()
	var main_pool: HealthPool = null
	var main_key: StringName = &""
	for key: StringName in _encounter.spawned_actors():
		_watch(key, _encounter.fighter(key))
		var def: EncounterActorDef = _encounter.definition.actor(key)
		var f: SimFighter = _encounter.fighter(key)
		if main_pool == null and def != null and def.role == EncounterActorDef.Role.MAIN and f != null:
			main_pool = f.combatant.health
			main_key = key
	_encounter.actor_spawned.connect(_on_actor_spawned)
	var player_pool: HealthPool = presenter.player.combatant().health if presenter.player != null else null
	dread.bind_health(player_pool, main_pool)
	haptics.bind_health(player_pool)
	var render: Dictionary = presenter.arena_stage.render_values if presenter.arena_stage != null else {}
	var far_fade: float = render.get(ArenaRenderSettings.FOG_DEPTH, retro.fade_end)
	retro.setup(get_parent(), far_fade)
	var boss: BossDefinition = _encounter.boss_of(main_key) if main_key != &"" else null
	dread.start_for(boss.dread_profile_id if boss != null else &"")
	if synth != null:
		synth.start()
	if music != null and music_track != null and music.setup(music_track):
		music.start(music_section)


# True while an intro, a phase transition or a special (the player locked in
# it) plays; a cutscene arena swap holds the player too. Walking between
# arenas is play.
func in_cutscene() -> bool:
	if _encounter == null or _presenter == null:
		return false
	if _encounter.state == Encounter.State.INTRO:
		return true
	if _presenter.player != null and _presenter.player.combatant().in_cinematic:
		return true
	for key: StringName in _encounter.spawned_actors():
		var brain: BossBrain = _encounter.brain_of(key)
		if brain != null and brain.is_awaiting_transition():
			return true
	return false


func _physics_process(_delta: float) -> void:
	dread.set_active(not in_cutscene())
	for e: Dictionary in tracker.poll():
		var actor_id: StringName = e["actor_id"]
		var cue: TelegraphCue = e["cue"]
		if StringName(e["kind"]) == TelegraphTracker.KIND_OPEN:
			var action_id: StringName = e["action_id"]
			EventBus.telegraph_started.emit(actor_id, TelegraphTracker.cue_payload(cue, action_id, tracker.lead_left(actor_id)))
			overlay.open(actor_id, cue, _screen_point(actor_id))
		else:
			EventBus.telegraph_ended.emit(actor_id)
			overlay.close(actor_id)


func _process(delta: float) -> void:
	if camera_rig != null and is_instance_valid(camera_rig):
		camera_motion.step(delta, _channels.get(&"fov_breathing", 0.0), _channels.get(&"roll_drift", 0.0))
		camera_rig.dread_fov_deg = camera_motion.fov_deg
		camera_rig.dread_roll = camera_motion.roll
	# The ring follows the action's own time while the telegraph is open; after
	# it closes, the overlay fades it out by itself.
	for actor_id: StringName in tracker.open_ids():
		var h: TelegraphHighlight = overlay.get_highlight(actor_id)
		if h == null:
			continue
		h.elapsed = minf(tracker.seconds_open(actor_id), maxf(h.lead_time - 0.001, 0.0))
		overlay.move_to(actor_id, _screen_point(actor_id))


func _watch(key: StringName, f: SimFighter) -> void:
	if f == null or f.combatant == null:
		return
	_keys[f.combatant.actor_id] = key
	tracker.track(f.combatant.actor_id, f.combatant.executor)
	var actor: CombatActor = _presenter.actors.get(key, null) as CombatActor
	if actor == null or actor.body == null:
		return
	for node: Node in actor.body.find_children("*", "SkeletonModifier3D", true, false):
		if node is UncannyModifier:
			_uncanny.append(node as UncannyModifier)


# The boss layers this fight scales.
func uncanny_layers() -> Array[UncannyModifier]:
	return _uncanny


func _on_dread_changed(channels: Dictionary) -> void:
	_channels = channels
	var amount: float = channels.get(&"uncanny", 1.0)
	for m: UncannyModifier in _uncanny:
		if is_instance_valid(m):
			m.dread_scale = amount


func _on_actor_spawned(key: StringName, f: SimFighter) -> void:
	_watch(key, f)


func _screen_point(actor_id: StringName) -> Vector2:
	if _presenter == null or not _keys.has(actor_id):
		return Vector2.ZERO
	var key: StringName = _keys[actor_id]
	var actor: CombatActor = _presenter.actors.get(key, null) as CombatActor
	var body: Node3D = actor.get_parent() as Node3D if actor != null else null
	if body == null:
		return Vector2.ZERO
	var boss: BossDefinition = _encounter.boss_of(key)
	var height: float = boss.height if boss != null else 1.8
	return TelegraphOverlay.screen_point_of(camera, body.global_position + Vector3.UP * height * 0.75)
