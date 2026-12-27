shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, unshaded;

uniform vec4 shadow_color : source_color = vec4(0.05, 0.03, 0.08, 0.55); // Slight purple/navy tint looks great on sunset floors
uniform float radius : hint_range(0.1, 0.5) = 0.48;
uniform float softness : hint_range(0.05, 0.5) = 0.35; // Higher = more feather

void fragment() {
	// Center UVs at (0, 0), range -0.5 to 0.5
	vec2 p = UV - vec2(0.5);
	float dist = length(p);

	// Smooth feathered falloff from center to edge
	float alpha = 1.0 - smoothstep(radius - softness, radius, dist);

	ALBEDO = shadow_color.rgb;
	ALPHA = alpha * shadow_color.a;
}
