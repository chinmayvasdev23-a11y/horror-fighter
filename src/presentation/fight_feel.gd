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

var dread: DreadDirector = null
var stack: DistortionStack = null
var overlay: TelegraphOverlay = null
var synth: SynthBed = null
var music: MusicPlayer = null
var tracker: TelegraphTracker = TelegraphTracker.new()
# Set before adding to skip the sound (tests that only look at the image).
var with_sound: bool = true
var camera: Camera3D = null
# The fight's music and the section it starts in (the scene sets them; no
# track, no music).
var music_track: MusicTrackDefinition = null
var music_section: StringName = &""

var _encounter: Encounter = null
var _presenter: EncounterPresenter = null
# actor_id -> actor key in the encounter.
var _keys: Dictionary = {}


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
	var boss: BossDefinition = _encounter.boss_of(main_key) if main_key != &"" else null
	dread.start_for(boss.dread_profile_id if boss != null else &"")
	if synth != null:
		synth.start()
	if music != null and music_track != null and music.setup(music_track):
		music.start(music_section)


func _physics_process(_delta: float) -> void:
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


func _process(_delta: float) -> void:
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
