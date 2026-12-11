shader_type canvas_item;
// Full-screen distortion stack (S4.6, D-22, technical design 10.3): chromatic
// aberration, barrel and wave warp, vignette pulse, desaturation, grain and
// scan lines, drawn over a ColorRect that covers the screen. Every channel is
// 0 to 1 and already comfort-scaled and telegraph-masked on the CPU
// (DistortionMixer); this file only draws. Ghosting needs a feedback buffer
// and comes later.
//
// Canvas-item shaders read the screen with hint_screen_texture, which works
// on every renderer including Compatibility:
// https://docs.godotengine.org/en/4.7/tutorials/shaders/screen-reading_shaders.html
// A canvas layer sees what lower layers drew, so the HUD (layer 20) and the
// telegraph overlay (layer 15) stay sharp above this one (layer 10).

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;

uniform float chromatic : hint_range(0.0, 1.0) = 0.0;
uniform float warp : hint_range(0.0, 1.0) = 0.0;
uniform float vignette : hint_range(0.0, 1.0) = 0.0;
uniform float desaturation : hint_range(0.0, 1.0) = 0.0;
uniform float grain : hint_range(0.0, 1.0) = 0.0;
uniform float scanlines : hint_range(0.0, 1.0) = 0.0;

// The vignette breathes: pulse (0 to 1, set from the CPU at the pulse rate)
// moves its strength between (1 - pulse_depth) and 1 of its depth.
uniform float pulse : hint_range(0.0, 1.0) = 0.0;
uniform float pulse_depth : hint_range(0.0, 1.0) = 0.45;
// Slow phase of the warp wave, advanced on the CPU in real time.
uniform float wave_phase = 0.0;
// Changes at the grain's frame rate (CPU), so the grain does not shimmer at
// the display rate.
uniform float grain_seed = 0.0;
// Rows per scan line.
uniform float scanline_pitch = 3.0;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = uv - 0.5;
	float r2 = dot(c, c);

	// Warp: sample slightly inside the picture towards its edge (a barrel
	// squeeze that never reads outside the screen) plus a slow side-to-side
	// wave. Amounts are small on purpose; the fairness mask lowers them
	// further while a telegraph is open.
	vec2 p = c * (1.0 - warp * 0.3 * r2) + 0.5;
	p.x += warp * 0.006 * sin(uv.y * 14.0 + wave_phase);
	p.y += warp * 0.004 * sin(uv.x * 11.0 - wave_phase * 0.7);

	// Chromatic aberration: red and blue pulled apart along the radius, more
	// at the edge, none at the centre.
	vec2 fringe = c * (0.02 * chromatic) * (0.4 + 2.0 * r2);
	vec3 col;
	col.r = texture(screen_tex, p + fringe).r;
	col.g = texture(screen_tex, p).g;
	col.b = texture(screen_tex, p - fringe).b;

	float luma = dot(col, vec3(0.2126, 0.7152, 0.0722));
	col = mix(col, vec3(luma), desaturation);

	// Vignette: darkness grows from the middle out, breathing with the pulse.
	float edge = smoothstep(0.12, 0.5, r2);
	float breath = 1.0 - pulse_depth + pulse_depth * pulse;
	col *= 1.0 - vignette * breath * edge * 0.85;

	// Grain: monochrome noise, strongest in the mid-tones.
	float n = hash(floor(FRAGCOORD.xy) + vec2(grain_seed * 37.0, grain_seed * 91.0)) - 0.5;
	col += n * grain * 0.16 * (1.0 - abs(luma - 0.5));

	// Scan lines: every few rows a little darker.
	float line = step(0.5, fract(FRAGCOORD.y / max(scanline_pitch, 1.0)));
	col *= 1.0 - scanlines * 0.3 * line;

	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
