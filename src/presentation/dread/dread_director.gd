class_name DreadDirector
extends Node
# The Dread Director node (technical design 10.1, S4.1): a thin wrapper round
# `DreadDirectorCore`. Not an autoload: the scene that runs a fight adds one.
#
# Listens to `EventBus` (encounter start, boss phase, hits on the player,
# special confirms by the boss, telegraphs) and polls the bound health pools.
# Every frame it sends the channels on:
# - to `AudioDirector` parameters (`SynthParams`, `MusicParams.INTENSITY`) and
#   the music section state (`phase_<n>` on a phase change, if
#   `drive_music_section`);
# - to `distortion_stack` (raw image channels; its mixer applies comfort and
#   the warp and ghosting mask, and it learns of telegraphs from here);
# - to `EventBus.dread_changed` (camera, animation and UI listen there).
# Real seconds: hit-stop and slow motion do not stretch tension.

const PROFILE_DIR: String = "res://content/dread"
# Telegraph left open this long at most if its cue gives no lead time.
const DEFAULT_TELEGRAPH_TIME: float = 0.6
const WHISPER_MAX_DENSITY: float = 3.0
# A cue marked "tracked" (S4.F1) is closed by `EventBus.telegraph_ended` at the
# action's first active frame, however slow its clock runs; the timer is only a
# safety net for a close that never comes.
const TRACKED_TELEGRAPH_MAX: float = 5.0

@export var player_id: StringName = &"player"
@export var drive_music_section: bool = false

var core: DreadDirectorCore = DreadDirectorCore.new()
var distortion_stack: DistortionStack = null
# Profiles by id; `encounter_started` picks the boss's (BossDefinition
# `dread_profile_id`, passed to `start_for`), or the default.
var profiles: Dictionary = {}

var _player_health: HealthPool = null
var _boss_health: HealthPool = null
var _last_player_hp: float = -1.0
# Telegraph key -> seconds left open.
var _telegraph_timers: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_load_profiles()
	core.apply_settings(SettingsService.settings)
	SettingsService.changed.connect(_on_setting_changed)
	EventBus.boss_phase_changed.connect(_on_boss_phase_changed)
	EventBus.hit_resolved.connect(_on_hit_resolved)
	EventBus.special_confirmed.connect(_on_special_confirmed)
	EventBus.telegraph_started.connect(_on_telegraph_started)
	EventBus.telegraph_ended.connect(_on_telegraph_ended)


func _exit_tree() -> void:
	if SettingsService.changed.is_connected(_on_setting_changed):
		SettingsService.changed.disconnect(_on_setting_changed)
	if EventBus.boss_phase_changed.is_connected(_on_boss_phase_changed):
		EventBus.boss_phase_changed.disconnect(_on_boss_phase_changed)
	if EventBus.hit_resolved.is_connected(_on_hit_resolved):
		EventBus.hit_resolved.disconnect(_on_hit_resolved)
	if EventBus.special_confirmed.is_connected(_on_special_confirmed):
		EventBus.special_confirmed.disconnect(_on_special_confirmed)
	if EventBus.telegraph_started.is_connected(_on_telegraph_started):
		EventBus.telegraph_started.disconnect(_on_telegraph_started)
	if EventBus.telegraph_ended.is_connected(_on_telegraph_ended):
		EventBus.telegraph_ended.disconnect(_on_telegraph_ended)


func _process(delta: float) -> void:
	step(delta)


func bind_health(player_pool: HealthPool, boss_pool: HealthPool) -> void:
	_player_health = player_pool
	_boss_health = boss_pool
	_last_player_hp = player_pool.hp if player_pool != null else -1.0


func register_profile(p: DreadProfile) -> void:
	if p != null and p.validate().is_empty():
		profiles[p.profile_id] = p


# Starts a fight with the named profile (unknown or empty: the default).
func start_for(profile_id: StringName) -> void:
	var p: DreadProfile = profiles.get(profile_id, null) as DreadProfile
	core.start_encounter(p if p != null else DreadProfile.new())
	if distortion_stack != null:
		for key: StringName in _telegraph_timers.keys():
			distortion_stack.close_telegraph(key)
	_telegraph_timers.clear()


# Cutscenes and menus switch the director off; tension holds meanwhile.
func set_active(on: bool) -> void:
	core.active = on


func step(delta: float) -> void:
	_poll_health()
	_advance_telegraphs(delta)
	core.advance(delta)
	_send()


func _poll_health() -> void:
	if _boss_health != null:
		core.set_boss_hp(_boss_health.ratio())
	if _player_health != null:
		var hp: float = _player_health.hp
		if _last_player_hp >= 0.0 and hp > _last_player_hp + 0.001:
			core.on_heal()
		_last_player_hp = hp
		core.set_player_hp(_player_health.ratio())


func _advance_telegraphs(delta: float) -> void:
	for key: StringName in _telegraph_timers.keys():
		var left: float = float(_telegraph_timers[key]) - delta
		if left <= 0.0:
			_telegraph_timers.erase(key)
			core.close_telegraph(key)
			if distortion_stack != null:
				distortion_stack.close_telegraph(key)
		else:
			_telegraph_timers[key] = left


func _send() -> void:
	var c: Dictionary = core.channels()
	AudioDirector.set_param(SynthParams.DRONE_GAIN, float(c[&"drone_gain"]))
	AudioDirector.set_param(SynthParams.DRONE_DEPTH, float(c[&"drone_depth"]))
	AudioDirector.set_param(SynthParams.HEARTBEAT_GAIN, float(c[&"heartbeat_gain"]))
	AudioDirector.set_param(SynthParams.HEARTBEAT_RATE, float(c[&"heartbeat_rate"]))
	AudioDirector.set_param(SynthParams.WHISPER_GAIN, float(c[&"whisper_gain"]))
	AudioDirector.set_param(SynthParams.WHISPER_DENSITY, float(c[&"whisper_density"]) * WHISPER_MAX_DENSITY)
	AudioDirector.set_param(SynthParams.WIND_GAIN, float(c[&"wind_gain"]))
	AudioDirector.set_param(MusicParams.INTENSITY, float(c[&"music_intensity"]))
	if distortion_stack != null:
		distortion_stack.set_channels(core.distortion_params())
	EventBus.dread_changed.emit(c)


func _load_profiles() -> void:
	if not DirAccess.dir_exists_absolute(PROFILE_DIR):
		return
	for file_name: String in DirAccess.get_files_at(PROFILE_DIR):
		if file_name.ends_with(".tres") or file_name.ends_with(".res"):
			var p: DreadProfile = load(PROFILE_DIR.path_join(file_name)) as DreadProfile
			register_profile(p)


func _on_setting_changed(key: String, _value: Variant) -> void:
	if key.begins_with("comfort/"):
		core.apply_settings(SettingsService.settings)


func _on_boss_phase_changed(_boss_id: StringName, phase_index: int) -> void:
	var before: int = core.phase_index
	core.on_phase_changed(phase_index)
	if drive_music_section and core.phase_index != before:
		AudioDirector.set_state(MusicParams.SECTION_GROUP, StringName("phase_%d" % (core.phase_index + 1)))


func _on_hit_resolved(r: HitResult) -> void:
	if r.defender_id != player_id:
		return
	match r.outcome:
		HitResult.Outcome.HIT, HitResult.Outcome.GUARD_BROKEN, HitResult.Outcome.POSTURE_BROKEN, HitResult.Outcome.KILLED:
			if r.hp_damage > 0.0:
				core.on_player_hit()
		HitResult.Outcome.EVADED, HitResult.Outcome.PERFECT_EVADE, HitResult.Outcome.DEFLECTED:
			core.on_near_miss()


func _on_special_confirmed(attacker_id: StringName, _special_id: StringName) -> void:
	if attacker_id != player_id:
		core.on_special_windup()


func _on_telegraph_started(actor_id: StringName, cue: Dictionary) -> void:
	if actor_id == player_id:
		return
	var strength: float = float(cue.get("strength", 1.0))
	var lead: float = float(cue.get("lead_time", DEFAULT_TELEGRAPH_TIME))
	if bool(cue.get("tracked", false)):
		lead = TRACKED_TELEGRAPH_MAX
	core.open_telegraph(actor_id, strength)
	_telegraph_timers[actor_id] = maxf(lead, 0.0)
	if distortion_stack != null:
		distortion_stack.open_telegraph(actor_id)


# Sent by whoever tracks the action's own time (S4.F1 `FightFeel`): closes the
# mask at the first active frame, or when the move ends early. The lead-time
# timer above stays as the fallback for a sender that never closes.
func _on_telegraph_ended(actor_id: StringName) -> void:
	if not _telegraph_timers.has(actor_id):
		return
	_telegraph_timers.erase(actor_id)
	core.close_telegraph(actor_id)
	if distortion_stack != null:
		distortion_stack.close_telegraph(actor_id)
