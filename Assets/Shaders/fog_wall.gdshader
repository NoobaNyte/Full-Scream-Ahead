shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

uniform vec4 fog_color : source_color = vec4(0.95, 0.80, 0.65, 1.0);
uniform float density : hint_range(0.0, 1.0) = 1.0;
uniform float noise_speed = 0.08;
uniform float edge_softness : hint_range(0.01, 0.5) = 0.25;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

void fragment() {
	vec2 uv = UV;
	float n = noise(uv * 5.0 + vec2(TIME * noise_speed, -TIME * noise_speed * 0.6));
	float n2 = noise(uv * 10.0 - vec2(TIME * noise_speed * 0.4, TIME * noise_speed));
	float cloud = mix(n, n2, 0.5);

	// Softly fade the very bottom and top edges so the wall blends into terrain/sky
	float v_fade = smoothstep(0.0, edge_softness, uv.y) * smoothstep(1.0, 1.0 - edge_softness, uv.y);
	float alpha = clamp(density * (0.75 + 0.35 * cloud) * v_fade, 0.0, 1.0);

	ALBEDO = fog_color.rgb;
	ALPHA = alpha;
}
