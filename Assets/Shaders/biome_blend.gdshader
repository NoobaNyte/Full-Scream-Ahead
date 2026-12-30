shader_type spatial;
render_mode cull_back;

// 0 = DESERT, 1 = PLAINS, 2 = SNOW
uniform int start_biome = 0;
uniform int left_biome = 0;
uniform int right_biome = 0;

uniform bool is_fork = false;
uniform float fork_split_z = -200.0;
uniform float fork_blend_x_start = 10.0;
uniform float fork_blend_x_end = 42.0;

// World Z range where the start biome smoothly fades into the upcoming biome(s)
uniform float transition_start_z = -60.0;
uniform float transition_end_z = -220.0;

// Desert (0)
uniform vec3 desert_albedo : source_color = vec3(0.88, 0.72, 0.45);
uniform float desert_roughness = 0.95;
uniform float desert_metallic = 0.0;
uniform float desert_specular = 0.5;

// Plains (1)
uniform vec3 plains_albedo : source_color = vec3(0.42, 0.68, 0.32);
uniform float plains_roughness = 0.92;
uniform float plains_metallic = 0.0;
uniform float plains_specular = 0.5;

// Snow (2)
uniform vec3 snow_albedo : source_color = vec3(0.92, 0.95, 0.98);
uniform float snow_roughness = 0.85;
uniform float snow_metallic = 0.05;
uniform float snow_specular = 0.6;

varying vec3 v_world_pos;

vec3 get_albedo(int b) {
	if (b == 1) return plains_albedo;
	if (b == 2) return snow_albedo;
	return desert_albedo;
}

float get_roughness(int b) {
	if (b == 1) return plains_roughness;
	if (b == 2) return snow_roughness;
	return desert_roughness;
}

float get_metallic(int b) {
	if (b == 1) return plains_metallic;
	if (b == 2) return snow_metallic;
	return desert_metallic;
}

float get_specular(int b) {
	if (b == 1) return plains_specular;
	if (b == 2) return snow_specular;
	return desert_specular;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Z-axis blend from start_biome -> upcoming biome(s)
	float z_t = smoothstep(transition_start_z, transition_end_z, v_world_pos.z);

	// X-axis blend across the fork between left_biome and right_biome
	float x_t = 0.0;
	if (is_fork && v_world_pos.z < fork_split_z) {
		x_t = smoothstep(fork_blend_x_start, fork_blend_x_end, v_world_pos.x);
	}

	vec3 next_col = mix(get_albedo(left_biome), get_albedo(right_biome), x_t);
	float next_rough = mix(get_roughness(left_biome), get_roughness(right_biome), x_t);
	float next_metal = mix(get_metallic(left_biome), get_metallic(right_biome), x_t);
	float next_spec = mix(get_specular(left_biome), get_specular(right_biome), x_t);

	ALBEDO = mix(get_albedo(start_biome), next_col, z_t);
	ROUGHNESS = mix(get_roughness(start_biome), next_rough, z_t);
	METALLIC = mix(get_metallic(start_biome), next_metal, z_t);
	SPECULAR = mix(get_specular(start_biome), next_spec, z_t);
}
