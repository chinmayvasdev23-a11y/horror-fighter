// Line boil (S5.6, technical design §11.4): hand-drawn lines wobble at 8 to 12
// frames a second. Shapes move their vertices (vertex_amplitude, pixels), so
// flat colour and ink lines boil without a texture; textures jitter their UVs
// (uv_amplitude, texels). The noise follows position, so neighbouring points
// move together and lines keep their width. Both amplitudes are 0 when the
// comfort settings turn distortion off.
shader_type canvas_item;

uniform float vertex_amplitude = 0.0;
uniform float uv_amplitude = 0.0;
uniform float boil_fps : hint_range(8.0, 12.0) = 10.0;

// The vertex colour with the node's modulate, to re-apply after resampling.
varying vec4 tint;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

vec2 noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float x = mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
	vec2 j = i + vec2(41.0, 17.0);
	float y = mix(mix(hash(j), hash(j + vec2(1.0, 0.0)), u.x), mix(hash(j + vec2(0.0, 1.0)), hash(j + vec2(1.0, 1.0)), u.x), u.y);
	return vec2(x, y) * 2.0 - 1.0;
}

void vertex() {
	float step_index = mod(floor(TIME * boil_fps), 64.0);
	VERTEX += noise2(VERTEX * 0.035 + step_index * vec2(7.31, 3.17)) * vertex_amplitude;
	tint = COLOR;
}

void fragment() {
	if (uv_amplitude > 0.0) {
		float step_index = mod(floor(TIME * boil_fps), 64.0);
		vec2 offset = noise2(UV * 24.0 + step_index * vec2(3.7, 9.1)) * uv_amplitude * TEXTURE_PIXEL_SIZE;
		COLOR = texture(TEXTURE, UV + offset) * tint;
	}
}
