shader_type spatial;
// Retro surface look (S4.5, technical design 10.3): vertex snapping to a
// virtual screen grid, optional affine texture mapping, ordered dithering,
// colour quantisation, distance fade to black, and an optional emissive glow
// term that stays at 0 unless a move or a boss asks for it.
//
// Vertex snapping follows the clip-space method of the CC0 "PS1/PSX Model"
// shader (https://godotshaders.com/shader/ps1-psx-model/): divide by w,
// snap x and y to the grid, multiply w back so depth is not snapped.
// Affine mapping uses the interpolation identity below instead of dividing
// POSITION by w (which would also warp depth).
//
// Dithering and quantisation work on the surface colour before lighting;
// the screen-wide posterise belongs to the distortion stack (S4.6).

// The material is opaque: writing ALPHA would move it to the transparent
// pass, which sorts whole objects by distance and writes no depth (a large
// floor then draws over figures standing beside its centre).
render_mode blend_mix, depth_draw_opaque, cull_back, specular_disabled;

uniform vec4 albedo_color : source_color = vec4(1.0);
uniform sampler2D albedo_texture : source_color, filter_nearest, repeat_enable;
uniform bool use_texture = false;

// Snap grid in virtual pixels. snap_amount 0 turns snapping off, 1 is the
// full grid (comfort setting display/vertex_snap).
uniform vec2 snap_resolution = vec2(320.0, 180.0);
uniform float snap_amount : hint_range(0.0, 1.0) = 1.0;
uniform bool affine_mapping = false;

// Ordered (Bayer 4x4) dithering strength and colour levels per channel.
// color_levels <= 1 turns quantisation off.
uniform float dither_strength : hint_range(0.0, 1.0) = 0.5;
uniform float color_levels : hint_range(0.0, 64.0) = 32.0;

// Melting into the dark: the surface is fully faded at fade_end metres.
uniform float fade_start = 40.0;
uniform float fade_end = 80.0;
uniform vec3 fade_color : source_color = vec3(0.0);

// Emissive term (D-33). glow is 0 to 1; 0 adds nothing.
uniform vec3 glow_color : source_color = vec3(1.0, 0.75, 0.2);
uniform float glow_energy = 2.0;
uniform float glow : hint_range(0.0, 1.0) = 0.0;

varying vec3 affine_uv;

const mat4 BAYER4 = mat4(
	vec4(0.0, 8.0, 2.0, 10.0),
	vec4(12.0, 4.0, 14.0, 6.0),
	vec4(3.0, 11.0, 1.0, 9.0),
	vec4(15.0, 7.0, 13.0, 5.0));


void vertex() {
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	// POSITION must be written on every path: once a shader writes it, a
	// vertex that does not gets clip position 0 and the triangle vanishes.
	vec4 final_position = clip;
	// Not in the shadow map (S4.F2): snapping there moves the caster on a
	// grid as coarse as the whole shadow distance, which tears the shadows.
	// https://docs.godotengine.org/en/4.7/tutorials/shaders/shader_reference/spatial_shader.html
	if (!IN_SHADOW_PASS && snap_amount > 0.0 && clip.w > 0.0001) {
		vec4 snapped = clip;
		snapped.xyz = clip.xyz / clip.w;
		vec2 grid = max(snap_resolution * 0.5, vec2(1.0));
		snapped.xy = floor(snapped.xy * grid + 0.5) / grid;
		snapped.xyz *= clip.w;
		final_position = mix(clip, snapped, snap_amount);
	}
	POSITION = final_position;
	// Hardware interpolation of (uv * w, w) divided back gives the
	// screen-space linear (affine) uv: sum(l_i * uv_i * w_i / w_i) over
	// sum(l_i / w_i), divided by 1 over sum(l_i / w_i).
	affine_uv = vec3(UV * clip.w, clip.w);
}


float bayer(vec2 pixel) {
	int x = int(mod(pixel.x, 4.0));
	int y = int(mod(pixel.y, 4.0));
	return (BAYER4[x][y] + 0.5) / 16.0 - 0.5;
}


void fragment() {
	vec2 uv = affine_mapping ? affine_uv.xy / max(affine_uv.z, 0.0001) : UV;
	vec4 base = albedo_color;
	if (use_texture) {
		base *= texture(albedo_texture, uv);
	}
	vec3 color = base.rgb;
	if (color_levels > 1.0) {
		float steps = color_levels - 1.0;
		color += vec3(bayer(FRAGCOORD.xy) * dither_strength / steps);
		color = floor(color * steps + 0.5) / steps;
	}
	float dist = length(VERTEX);
	float fade = smoothstep(fade_start, max(fade_end, fade_start + 0.001), dist);
	ALBEDO = mix(clamp(color, 0.0, 1.0), vec3(0.0), fade);
	ROUGHNESS = 1.0;
	EMISSION = glow_color * glow_energy * glow * (1.0 - fade) + fade_color * fade;
}
