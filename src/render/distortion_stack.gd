class_name DistortionStack
extends CanvasLayer
# The full-screen distortion stack (S4.6, D-22, technical design 10.3). Add one
# to the scene; the Dread Director (S4.1) sets `channels` from its tension
# model, and whoever knows when a telegraph opens and closes calls
# open_telegraph() and close_telegraph() with a key for it (the actor id).
# The stack draws one ColorRect with distortion.gdshader. The mixer applies
# the comfort scales and the fairness mask (warp and ghosting drop to 20 %
# while any telegraph is open, for every move); this node paces the pulse, the
# warp wave and the grain in real seconds, so hit-stop and slow motion do not
# stretch them, and hides the rect while nothing would be drawn (the screen
# copy a screen-reading shader needs costs a frame on weak GPUs).
# A telegraph that is never closed leaves warp and ghosting low, which errs
# on the side of readability.
# A presentation mode's image values come in through `overlay` and pass the
# same comfort scales and telegraph mask as the director's.
# Layers: this is 10, the telegraph overlay 15 and the HUD 20, so highlights
# and the HUD are drawn over the distortion, not through it.

const LAYER_INDEX: int = 10
const SHADER_PATH: String = "res://src/render/distortion.gdshader"
const GRAIN_FPS: float = 24.0
const WAVE_SPEED: float = 0.9
const WAVE_WRAP: float = TAU * 10.0

# What the director asks for (before comfort and the mask).
var channels: DistortionParams = DistortionParams.new()
# What a presentation mode adds (S5.8): combined with `channels` by taking the
# larger of each, then comfort and the mask apply to the sum. Its pulse rate is
# 0 so it never speeds up the director's.
var overlay: DistortionParams = _no_overlay()
# What was drawn in the last step.
var output: DistortionParams = DistortionParams.new()
var mixer: DistortionMixer = DistortionMixer.new()
var shader_material: ShaderMaterial = null

var _rect: ColorRect = null
var _open_telegraphs: Dictionary = {}
var _pulse_phase: float = 0.0
var _wave_phase: float = 0.0
var _grain_clock: float = 0.0
var _grain_seed: float = 0.0


func _init() -> void:
	layer = LAYER_INDEX
	process_mode = Node.PROCESS_MODE_ALWAYS
	shader_material = ShaderMaterial.new()
	shader_material.shader = load(SHADER_PATH) as Shader
	_rect = ColorRect.new()
	_rect.name = "DistortionRect"
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.material = shader_material
	_rect.visible = false
	add_child(_rect)
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	mixer.apply_settings(SettingsService.settings)
	SettingsService.changed.connect(_on_setting_changed)


func _on_setting_changed(key: String, _value: Variant) -> void:
	if key.begins_with("comfort/"):
		mixer.apply_settings(SettingsService.settings)


func _process(delta: float) -> void:
	# Real seconds: undo the global time scale that slow motion may set.
	step(delta / maxf(Engine.time_scale, 0.001))


func set_channels(values: DistortionParams) -> void:
	channels = values if values != null else DistortionParams.new()


func set_overlay(values: DistortionParams) -> void:
	overlay = values if values != null else _no_overlay()


static func _no_overlay() -> DistortionParams:
	var p: DistortionParams = DistortionParams.new()
	p.pulse_rate = 0.0
	return p


func open_telegraph(key: StringName) -> void:
	_open_telegraphs[key] = true


func close_telegraph(key: StringName) -> void:
	_open_telegraphs.erase(key)


func open_telegraph_count() -> int:
	return _open_telegraphs.size()


func is_drawing() -> bool:
	return _rect != null and _rect.visible


# One frame of `delta` real seconds: mix, pace the animated terms, update the
# shader. _process calls it; tests call it directly.
func step(delta: float) -> void:
	mixer.set_telegraph_open(not _open_telegraphs.is_empty())
	mixer.advance(delta)
	output = mixer.mix(channels.max_with(overlay))
	_pulse_phase = fposmod(_pulse_phase + delta * output.pulse_rate, 1.0)
	_wave_phase = fposmod(_wave_phase + delta * WAVE_SPEED, WAVE_WRAP)
	_grain_clock += delta
	if _grain_clock >= 1.0 / GRAIN_FPS:
		_grain_clock = fposmod(_grain_clock, 1.0 / GRAIN_FPS)
		_grain_seed = fposmod(_grain_seed + 0.137, 1.0)
	_apply()


# The vignette pulse (0 to 1) now.
func pulse_value() -> float:
	return 0.5 - 0.5 * cos(_pulse_phase * TAU)


func _apply() -> void:
	var drawing: bool = not output.is_idle()
	_rect.visible = drawing
	if not drawing:
		return
	shader_material.set_shader_parameter(&"chromatic", output.chromatic)
	shader_material.set_shader_parameter(&"warp", output.warp)
	shader_material.set_shader_parameter(&"vignette", output.vignette)
	shader_material.set_shader_parameter(&"desaturation", output.desaturation)
	shader_material.set_shader_parameter(&"grain", output.grain)
	shader_material.set_shader_parameter(&"scanlines", output.scanlines)
	shader_material.set_shader_parameter(&"pulse", pulse_value())
	shader_material.set_shader_parameter(&"pulse_depth", mixer.pulse_depth())
	shader_material.set_shader_parameter(&"wave_phase", _wave_phase)
	shader_material.set_shader_parameter(&"grain_seed", _grain_seed)
