class_name TerrainBuilder
extends Node

@export var terrain_mesh_instance: MeshInstance3D

@export_group("Biome Shader Materials")
@export var ground_shader_material: ShaderMaterial
@export var cliff_shader_material: ShaderMaterial
@export var fork_cliff_height_threshold: float = 0.6 # Any fork ridge vertex above this uses cliff material

@export_group("Low-Poly Faceting")
@export var valley_columns_per_side: int = 10
@export var cliff_wall_columns: int = 2
@export var tier_ledge_columns: int = 2
@export var plateau_columns: int = 6
@export var ground_jitter_height: float = 1.35
@export var ground_jitter_xz: float = 2.4
@export var cliff_jitter_height: float = 5.5
@export var cliff_jitter_x: float = 5.0
@export_range(0.0, 1.0, 0.05) var cliff_edge_jitter_scale: float = 0.45

@export_group("Cliff Tiers")
@export var tier_1_height: float = 19
@export var tier_1_width: float = 25
@export var tier_2_height: float = 30
@export var cliff_top_plateau: float = 120.0
@export var ballast_dip_half_width: float = 4.6


func build(gen: StopGenerator, stop_seed: int, biome: StopGenerator.Biome) -> void:
	if terrain_mesh_instance == null:
		return

	var ground_col: Color = StopGenerator.BIOME_PALETTES[biome]["ground"]
	var cliff_col: Color = StopGenerator.BIOME_PALETTES[biome]["cliff"]

	var st_ground := SurfaceTool.new()
	st_ground.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_ground.set_smooth_group(-1)
	var st_cliff := SurfaceTool.new()
	st_cliff.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_cliff.set_smooth_group(-1)

	var rng := RandomNumberGenerator.new()
	rng.seed = stop_seed

	var wall_slope_w := 18.0
	var profile_x: Array[float] = []
	var profile_y: Array[float] = []
	var col_is_cliff: Array[bool] = []
	var add_span := func(x0: float, y0: float, x1: float, y1: float, segs: int, is_cliff: bool) -> void:
		for s in range(segs):
			var t := float(s) / float(segs)
			profile_x.append(lerpf(x0, x1, t))
			profile_y.append(lerpf(y0, y1, t))
			col_is_cliff.append(is_cliff)

	var x_l_base := -gen.flat_half_width
	var x_l_t1_in := x_l_base - wall_slope_w
	var x_l_t1_out := x_l_t1_in - tier_1_width
	var x_l_top_in := x_l_t1_out - wall_slope_w
	var x_l_top_out := x_l_top_in - cliff_top_plateau
	var x_r_base := gen.flat_half_width
	var x_r_t1_in := x_r_base + wall_slope_w
	var x_r_t1_out := x_r_t1_in + tier_1_width
	var x_r_top_in := x_r_t1_out + wall_slope_w
	var x_r_top_out := x_r_top_in + cliff_top_plateau
	var y_t1 := tier_1_height
	var y_top := tier_1_height + tier_2_height

	add_span.call(x_l_top_out, y_top, x_l_top_in, y_top, plateau_columns, false)
	add_span.call(x_l_top_in, y_top, x_l_t1_out, y_t1, cliff_wall_columns, true)
	add_span.call(x_l_t1_out, y_t1, x_l_t1_in, y_t1, tier_ledge_columns, false)
	add_span.call(x_l_t1_in, y_t1, x_l_base, 0.0, cliff_wall_columns, true)
	add_span.call(x_l_base, 0.0, x_r_base, 0.0, valley_columns_per_side * 2, false)
	add_span.call(x_r_base, 0.0, x_r_t1_in, y_t1, cliff_wall_columns, true)
	add_span.call(x_r_t1_in, y_t1, x_r_t1_out, y_t1, tier_ledge_columns, false)
	add_span.call(x_r_t1_out, y_t1, x_r_top_in, y_top, cliff_wall_columns, true)
	add_span.call(x_r_top_in, y_top, x_r_top_out, y_top, plateau_columns, false)
	profile_x.append(x_r_top_out)
	profile_y.append(y_top)

	var num_cols := profile_x.size()
	var z_start := gen.reverse_margin_behind_start
	var z_end := - (gen.stop_length + gen.fog_margin_past_station)
	var total_span := z_start - z_end
	var z_step_len := total_span / float(gen.z_steps)

	var slices: Array[Array] = []
	for i in range(gen.z_steps + 1):
		var z_base := z_start - (float(i) / float(gen.z_steps)) * total_span
		var cx := gen.get_track_x(z_base, stop_seed)
		var cy := gen.get_track_height(z_base, stop_seed)

		var row: Array[Vector3] = []
		for j in range(num_cols):
			var base_x := profile_x[j]
			var base_y := profile_y[j]
			var l_cliff := (j > 0 and col_is_cliff[j - 1])
			var r_cliff := (j < col_is_cliff.size() and col_is_cliff[j])
			var jx_amt := ground_jitter_xz
			var jy_amt := ground_jitter_height
			if l_cliff and r_cliff:
				jx_amt = cliff_jitter_x; jy_amt = cliff_jitter_height
			elif l_cliff != r_cliff:
				jx_amt = lerpf(ground_jitter_xz, cliff_jitter_x, cliff_edge_jitter_scale)
				jy_amt = lerpf(ground_jitter_height, cliff_jitter_height, cliff_edge_jitter_scale)

			var jx := rng.randf_range(-jx_amt, jx_amt)
			var jy := rng.randf_range(-jy_amt, jy_amt)
			var jz := rng.randf_range(-z_step_len * 0.28, z_step_len * 0.28) if (i > 0 and i < gen.z_steps) else 0.0
			var dip := -0.35 if absf(base_x) < ballast_dip_half_width else 0.0
			var ridge: float = gen.fork_builder.sample_divider_ridge(gen, base_x, z_base) if gen.fork_builder != null else 0.0
			row.append(Vector3(cx + base_x + jx, cy + base_y + jy + dip + ridge, z_base + jz))
		slices.append(row)

	for i in range(gen.z_steps):
		var r0: Array = slices[i]
		var r1: Array = slices[i + 1]
		for j in range(num_cols - 1):
			var a: Vector3 = r0[j]; var b: Vector3 = r0[j + 1]
			var c: Vector3 = r1[j + 1]; var d: Vector3 = r1[j]

			var is_fork_cliff := false
			if gen.has_fork and gen.fork_builder != null:
				var max_ridge := maxf(
					maxf(gen.fork_builder.sample_divider_ridge(gen, profile_x[j], z_start - (float(i) / float(gen.z_steps)) * total_span),
						gen.fork_builder.sample_divider_ridge(gen, profile_x[j + 1], z_start - (float(i) / float(gen.z_steps)) * total_span)),
					fork_cliff_height_threshold - 0.001
				)
				is_fork_cliff = max_ridge > fork_cliff_height_threshold

			var is_cliff := col_is_cliff[j] or is_fork_cliff
			var st := st_cliff if is_cliff else st_ground
			st.set_smooth_group(-1)
			st.set_color(cliff_col if is_cliff else ground_col)

			if (i + j) % 2 == 0:
				st.add_vertex(a); st.add_vertex(c); st.add_vertex(b)
				st.add_vertex(a); st.add_vertex(d); st.add_vertex(c)
			else:
				st.add_vertex(a); st.add_vertex(d); st.add_vertex(b)
				st.add_vertex(b); st.add_vertex(d); st.add_vertex(c)

	st_ground.generate_normals()
	st_cliff.generate_normals()
	var mesh := ArrayMesh.new()
	st_ground.commit(mesh)
	st_cliff.commit(mesh)
	terrain_mesh_instance.mesh = mesh
	terrain_mesh_instance.material_override = null

	_apply_biome_shader(gen)
	terrain_mesh_instance.set_surface_override_material(0, ground_shader_material)
	terrain_mesh_instance.set_surface_override_material(1, cliff_shader_material)

	var ch: CollisionHelper = gen.get("collision_helper")
	if ch != null:
		ch.sync_trimesh(terrain_mesh_instance, "TerrainStaticBody")


func _apply_biome_shader(gen: StopGenerator) -> void:
	var split_z := -gen.stop_length * gen.current_fork_t
	var trans_start := split_z + 25.0 if gen.has_fork else -gen.stop_length * 0.25
	var trans_end := split_z - 95.0 if gen.has_fork else -gen.stop_length * 0.72

	for mat in [ground_shader_material, cliff_shader_material]:
		if mat == null:
			continue
		mat.set_shader_parameter("start_biome", int(gen.prev_biome))
		mat.set_shader_parameter("left_biome", int(gen.left_next_biome))
		mat.set_shader_parameter("right_biome", int(gen.right_next_biome))
		mat.set_shader_parameter("is_fork", gen.has_fork)
		mat.set_shader_parameter("fork_split_z", split_z)
		mat.set_shader_parameter("transition_start_z", trans_start)
		mat.set_shader_parameter("transition_end_z", trans_end)