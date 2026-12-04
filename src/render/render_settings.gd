class_name RenderSettings
extends RefCounted
# Applies the retro render scale (technical design §10.3): the 3D scene is
# drawn at a fraction of the window resolution with nearest-neighbour
# upscaling, while the UI stays sharp. The fraction comes from the
# display/retro_scale setting; integer divisors (1/2, 1/3, 1/4) look best.


static func apply_to(viewport: Viewport) -> void:
	if viewport == null:
		return
	var scale: float = SettingsService.get_float("display/retro_scale")
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_NEAREST
	viewport.scaling_3d_scale = clampf(scale, 0.2, 1.0)
