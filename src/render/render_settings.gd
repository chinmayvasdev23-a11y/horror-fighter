class_name RenderSettings
extends RefCounted
# Applies the retro render setup (technical design §10.3, S4.5) from the
# settings: the 3D scene is drawn at a fraction of the window resolution with
# nearest-neighbour upscaling while the UI stays sharp, and the retro material
# (psx_material.gdshader) gets its parameters. The fraction comes from
# display/retro_scale; integer divisors (1/2, 1/3, 1/4) look best.
# display/retro_look turns the whole look off (full resolution, no snapping,
# dithering or quantisation); display/vertex_snap scales the vertex snapping
# on its own, because the wobble can bother some players.

# Defaults of the retro look, used by psx_params_for().
const SNAP_RESOLUTION := Vector2(320.0, 180.0)
const DITHER_STRENGTH: float = 0.5
const COLOR_LEVELS: float = 32.0


static func apply_to(viewport: Viewport) -> void:
	if viewport == null:
		return
	var look: bool = SettingsService.get_bool("display/retro_look")
	var fraction: float = SettingsService.get_float("display/retro_scale")
	viewport.scaling_3d_scale = scale_for(look, fraction)
	if look and viewport.scaling_3d_scale < 1.0:
		viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_NEAREST
	else:
		viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR


# The fraction of the window the 3D scene is drawn at.
static func scale_for(look: bool, fraction: float) -> float:
	if not look:
		return 1.0
	return clampf(fraction, 0.2, 1.0)


# Parameters for PsxMaterial.apply_params() from the settings.
static func psx_params() -> Dictionary:
	return psx_params_for(SettingsService.get_bool("display/retro_look"), SettingsService.get_float("display/vertex_snap"))


# The same from plain values, so tests need no settings service.
static func psx_params_for(look: bool, vertex_snap: float) -> Dictionary:
	if not look:
		return {
			PsxMaterial.SNAP_AMOUNT: 0.0,
			PsxMaterial.DITHER: 0.0,
			PsxMaterial.COLOR_LEVELS: 0.0,
		}
	return {
		PsxMaterial.SNAP_RESOLUTION: SNAP_RESOLUTION,
		PsxMaterial.SNAP_AMOUNT: clampf(vertex_snap, 0.0, 1.0),
		PsxMaterial.DITHER: DITHER_STRENGTH,
		PsxMaterial.COLOR_LEVELS: COLOR_LEVELS,
	}
