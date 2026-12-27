shader_type sky;

group_uniforms Sky_Gradient;
uniform vec3 zenith_color : source_color = vec3(0.54, 0.42, 0.67);   // Soft dusty lavender/purple
uniform vec3 pink_color : source_color = vec3(0.89, 0.56, 0.56);     // Pastel coral/pink
uniform vec3 peach_color : source_color = vec3(0.98, 0.72, 0.45);    // Warm peach
uniform vec3 horizon_color : source_color = vec3(1.0, 0.94, 0.65);   // Creamy pale yellow
uniform vec3 ground_color : source_color = vec3(0.55, 0.40, 0.35);   // Soft muted ground bounce

group_uniforms Gradient_Stops;
uniform float horizon_offset : hint_range(-0.5, 0.5) = 0.0;          // Negative = lower horizon/ground
uniform float fov_scale : hint_range(0.25, 4.0) = 1.0;               // < 1.0 stretches gradient, > 1.0 compresses it
uniform float ground_fade_distance : hint_range(0.01, 0.8) = 0.25;   // How far below the horizon it blends to ground
uniform float horizon_to_peach : hint_range(0.01, 1.0) = 0.12;
uniform float peach_to_pink : hint_range(0.02, 1.0) = 0.32;
uniform float pink_to_zenith : hint_range(0.03, 1.0) = 0.62;

group_uniforms Optional_Sun_Glow;
uniform bool enable_sun = true;
uniform vec3 sun_direction = vec3(0.0, 0.1, -0.99);
uniform vec3 sun_color : source_color = vec3(1.0, 0.97, 0.80);
uniform float sun_size : hint_range(0.01, 0.2) = 0.05;
uniform float sun_glow_strength : hint_range(0.0, 1.0) = 0.25;

void sky() {
	// Shift by horizon_offset first, then scale vertically by fov_scale
	float y = (EYEDIR.y - horizon_offset) * fov_scale;
	vec3 sky_col = horizon_color;

	if (y < 0.0) {
		float t_ground = clamp(-y / max(ground_fade_distance, 0.001), 0.0, 1.0);
		sky_col = mix(horizon_color, ground_color, t_ground);
	} else {
		float t1 = clamp(y / max(horizon_to_peach, 0.001), 0.0, 1.0);
		float t2 = clamp((y - horizon_to_peach) / max(peach_to_pink - horizon_to_peach, 0.001), 0.0, 1.0);
		float t3 = clamp((y - peach_to_pink) / max(pink_to_zenith - peach_to_pink, 0.001), 0.0, 1.0);

		sky_col = mix(horizon_color, peach_color, t1);
		sky_col = mix(sky_col, pink_color, t2);
		sky_col = mix(sky_col, zenith_color, t3);
	}

	if (enable_sun) {
		vec3 norm_sun = normalize(sun_direction);
		float sun_dot = clamp(dot(EYEDIR, norm_sun), 0.0001, 1.0);
		
		float glow = pow(sun_dot, 12.0) * sun_glow_strength;
		sky_col = mix(sky_col, sun_color, clamp(glow, 0.0, 1.0));
		
		float angle = acos(sun_dot);
		float disk = 1.0 - smoothstep(sun_size, sun_size + 0.02, angle);
		sky_col = mix(sky_col, sun_color, clamp(disk * 0.85, 0.0, 1.0));
	}

	COLOR = clamp(sky_col, vec3(0.0), vec3(1.0));
}
