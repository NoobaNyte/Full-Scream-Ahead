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

@export_group("Separate Overlaid Cliff Meshes")
@export var desert_cliff_mesh: MeshInstance3D
@export var plains_cliff_mesh: MeshInstance3D
@export var snow_mountain_mesh: MeshInstance3D
@export var snow_mountain_count: int = 26
@export var snow_mountain_min_height: float = 75.0
@export var snow_mountain_max_height: float = 155.0
@export var snow_mountain_base_radius: float = 48.0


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

	var cp_start := _get_biome_cliff_profile(gen.prev_biome)
	var cp_left := _get_biome_cliff_profile(gen.left_next_biome)
	var cp_right := _get_biome_cliff_profile(gen.right_next_biome)

	# Match the exact Z transition window used in _apply_biome_shader()
	var split_z := -gen.stop_length * gen.current_fork_t
	var trans_start := split_z + 25.0 if gen.has_fork else -gen.stop_length * 0.25
	var trans_end := split_z - 95.0 if gen.has_fork else -gen.stop_length * 0.72

	# Fixed column layout so every Z-slice has the exact same vertex count
	var col_is_cliff: Array[bool] = []
	var col_meta: Array[Dictionary] = []
	var add_span_meta := func(span_idx: int, segs: int, is_cliff: bool) -> void:
		for s in range(segs):
			col_meta.append({"span": span_idx, "t": float(s) / float(segs)})
			col_is_cliff.append(is_cliff)

	add_span_meta.call(0, plateau_columns, false) # Left plateau
	add_span_meta.call(1, cliff_wall_columns, true) # Left wall 2
	add_span_meta.call(2, tier_ledge_columns, false) # Left ledge
	add_span_meta.call(3, cliff_wall_columns, true) # Left wall 1
	add_span_meta.call(4, valley_columns_per_side * 2, false) # Valley floor
	add_span_meta.call(5, cliff_wall_columns, true) # Right wall 1
	add_span_meta.call(6, tier_ledge_columns, false) # Right ledge
	add_span_meta.call(7, cliff_wall_columns, true) # Right wall 2
	add_span_meta.call(8, plateau_columns, false) # Right plateau
	col_meta.append({"span": 9, "t": 1.0}) # Right outer edge

	var num_cols := col_meta.size()
	var z_start := gen.reverse_margin_behind_start
	var z_end := - (gen.stop_length + gen.fog_margin_past_station)
	var total_span := z_start - z_end
	var z_step_len := total_span / float(gen.z_steps)

	var slices: Array[Array] = []
	var profile_x_last: Array[float] = []

	for i in range(gen.z_steps + 1):
		var z_base := z_start - (float(i) / float(gen.z_steps)) * total_span
		var cx := gen.get_track_x(z_base, stop_seed)
		var cy := gen.get_track_height(z_base, stop_seed)

		# Smooth 0..1 blend along Z matching biome_blend.gdshader
		var z_t := smoothstep(trans_start, trans_end, z_base)
		var cp_l := _lerp_cliff_profile(cp_start, cp_left, z_t)
		var cp_r := _lerp_cliff_profile(cp_start, cp_right, z_t)

		var l_w: float = cp_l["wall_slope_w"]
		var l_t1_h: float = cp_l["t1_height"]
		var l_t1_w: float = cp_l["t1_width"]
		var l_t2_h: float = cp_l["t2_height"]
		var r_w: float = cp_r["wall_slope_w"]
		var r_t1_h: float = cp_r["t1_height"]
		var r_t1_w: float = cp_r["t1_width"]
		var r_t2_h: float = cp_r["t2_height"]

		var x_l_base := -gen.flat_half_width
		var x_l_t1_in := x_l_base - l_w
		var x_l_t1_out := x_l_t1_in - l_t1_w
		var x_l_top_in := x_l_t1_out - l_w
		var x_l_top_out := x_l_top_in - cliff_top_plateau
		var y_l_t1 := l_t1_h
		var y_l_top := l_t1_h + l_t2_h

		var x_r_base := gen.flat_half_width
		var x_r_t1_in := x_r_base + r_w
		var x_r_t1_out := x_r_t1_in + r_t1_w
		var x_r_top_in := x_r_t1_out + r_w
		var x_r_top_out := x_r_top_in + cliff_top_plateau
		var y_r_t1 := r_t1_h
		var y_r_top := r_t1_h + r_t2_h

		var row: Array[Vector3] = []
		var row_x: Array[float] = []
		for j in range(num_cols):
			var span_idx: int = col_meta[j]["span"]
			var st_t: float = col_meta[j]["t"]
			var base_x := 0.0
			var base_y := 0.0
			match span_idx:
				0: base_x = lerpf(x_l_top_out, x_l_top_in, st_t); base_y = y_l_top
				1: base_x = lerpf(x_l_top_in, x_l_t1_out, st_t); base_y = lerpf(y_l_top, y_l_t1, st_t)
				2: base_x = lerpf(x_l_t1_out, x_l_t1_in, st_t); base_y = y_l_t1
				3: base_x = lerpf(x_l_t1_in, x_l_base, st_t); base_y = lerpf(y_l_t1, 0.0, st_t)
				4: base_x = lerpf(x_l_base, x_r_base, st_t); base_y = 0.0
				5: base_x = lerpf(x_r_base, x_r_t1_in, st_t); base_y = lerpf(0.0, y_r_t1, st_t)
				6: base_x = lerpf(x_r_t1_in, x_r_t1_out, st_t); base_y = y_r_t1
				7: base_x = lerpf(x_r_t1_out, x_r_top_in, st_t); base_y = lerpf(y_r_t1, y_r_top, st_t)
				8: base_x = lerpf(x_r_top_in, x_r_top_out, st_t); base_y = y_r_top
				9: base_x = x_r_top_out; base_y = y_r_top

			var cp := cp_l if base_x < 0.0 else cp_r
			var c_jx: float = cp["cliff_jx"]
			var c_jy: float = cp["cliff_jy"]
			var edge_scale: float = cp["edge_scale"]

			var l_cliff := (j > 0 and col_is_cliff[j - 1])
			var r_cliff := (j < col_is_cliff.size() and col_is_cliff[j])
			var jx_amt := ground_jitter_xz
			var jy_amt := ground_jitter_height
			if l_cliff and r_cliff:
				jx_amt = c_jx
				jy_amt = c_jy
			elif l_cliff != r_cliff:
				jx_amt = lerpf(ground_jitter_xz, c_jx, edge_scale)
				jy_amt = lerpf(ground_jitter_height, c_jy, edge_scale)

			var jx := rng.randf_range(-jx_amt, jx_amt)
			var jy := rng.randf_range(-jy_amt, jy_amt)
			var jz := rng.randf_range(-z_step_len * 0.28, z_step_len * 0.28) if (i > 0 and i < gen.z_steps) else 0.0
			var dip := -0.35 if absf(base_x) < ballast_dip_half_width else 0.0
			var ridge: float = gen.fork_builder.sample_divider_ridge(gen, base_x, z_base) if gen.fork_builder != null else 0.0

			var fork_expand := 0.0
			if gen.has_fork and gen.fork_builder != null and base_x > 0.0:
				fork_expand = gen.fork_builder.get_fork_offset_x(gen, z_base) * clampf(base_x / maxf(1.0, gen.flat_half_width), 0.0, 1.0)

			row_x.append(base_x)
			row.append(Vector3(cx + base_x + fork_expand + jx, cy + base_y + jy + dip + ridge, z_base + jz))

		if i == 0:
			profile_x_last = row_x
		slices.append(row)

	for i in range(gen.z_steps):
		var r0: Array = slices[i]
		var r1: Array = slices[i + 1]
		var z_row := z_start - (float(i) / float(gen.z_steps)) * total_span
		for j in range(num_cols - 1):
			var a: Vector3 = r0[j]; var b: Vector3 = r0[j + 1]
			var c: Vector3 = r1[j + 1]; var d: Vector3 = r1[j]

			var is_fork_cliff := false
			if gen.has_fork and gen.fork_builder != null:
				var max_ridge := maxf(
					gen.fork_builder.sample_divider_ridge(gen, profile_x_last[j], z_row),
					gen.fork_builder.sample_divider_ridge(gen, profile_x_last[j + 1], z_row)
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
	_build_overlaid_biome_cliffs(gen, stop_seed)

	var ch: CollisionHelper = gen.get("collision_helper")
	if ch != null:
		ch.sync_trimesh(terrain_mesh_instance, "TerrainStaticBody")

func _build_overlaid_biome_cliffs(gen: StopGenerator, stop_seed: int) -> void:
	var z_start := gen.reverse_margin_behind_start
	var z_end := - (gen.stop_length + gen.fog_margin_past_station)
	var split_z := -gen.stop_length * gen.current_fork_t
	var trans_z := split_z - 35.0 if gen.has_fork else -gen.stop_length * 0.48

	# Show Desert/Plains cliffs over the Z zones where each biome is active
	_toggle_cliff_mesh(desert_cliff_mesh, gen.prev_biome == StopGenerator.Biome.DESERT or gen.left_next_biome == StopGenerator.Biome.DESERT or gen.right_next_biome == StopGenerator.Biome.DESERT)
	_toggle_cliff_mesh(plains_cliff_mesh, gen.prev_biome == StopGenerator.Biome.PLAINS or gen.left_next_biome == StopGenerator.Biome.PLAINS or gen.right_next_biome == StopGenerator.Biome.PLAINS)

	var has_snow := (gen.prev_biome == StopGenerator.Biome.SNOW or gen.left_next_biome == StopGenerator.Biome.SNOW or gen.right_next_biome == StopGenerator.Biome.SNOW)
	if has_snow and snow_mountain_mesh != null:
		var snow_z_start := z_start if gen.prev_biome == StopGenerator.Biome.SNOW else trans_z
		_build_snow_mountains(gen, stop_seed, snow_z_start, z_end)
	elif snow_mountain_mesh != null:
		snow_mountain_mesh.mesh = null
		var ch: CollisionHelper = gen.get("collision_helper")
		if ch != null:
			ch.sync_trimesh(snow_mountain_mesh, "SnowMountainStaticBody")

func _toggle_cliff_mesh(mesh_inst: MeshInstance3D, enabled: bool) -> void:
	if mesh_inst != null:
		mesh_inst.visible = enabled

func _build_snow_mountains(gen: StopGenerator, stop_seed: int, z_from: float, z_to: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	st.set_color(StopGenerator.BIOME_PALETTES[StopGenerator.Biome.SNOW]["cliff"])

	var rng := RandomNumberGenerator.new()
	rng.seed = stop_seed * 6131 + 7

	for m in range(snow_mountain_count):
		var z := rng.randf_range(z_to, z_from)
		var side := -1.0 if (m % 2 == 0) else 1.0
		var fork_expand := gen.fork_builder.get_fork_offset_x(gen, z) if (gen.has_fork and gen.fork_builder != null and side > 0.0) else 0.0
		var cx := gen.get_track_x(z, stop_seed) + side * (gen.flat_half_width + rng.randf_range(16.0, 72.0)) + fork_expand
		var cy := gen.get_track_height(z, stop_seed) - 4.0

		var height := rng.randf_range(snow_mountain_min_height, snow_mountain_max_height)
		var radius := snow_mountain_base_radius * rng.randf_range(0.75, 1.35)
		var sides := 6
		var apex := Vector3(cx + rng.randf_range(-8.0, 8.0), cy + height, z + rng.randf_range(-8.0, 8.0))

		var ring: Array[Vector3] = []
		for s in range(sides):
			var ang := (float(s) / float(sides)) * TAU + rng.randf_range(-0.22, 0.22)
			var r := radius * rng.randf_range(0.78, 1.25)
			ring.append(Vector3(cx + cos(ang) * r, cy, z + sin(ang) * r))

		for s in range(sides):
			var p0: Vector3 = ring[s]
			var p1: Vector3 = ring[(s + 1) % sides]
			st.set_smooth_group(-1)
			st.add_vertex(p0)
			st.add_vertex(p1)
			st.add_vertex(apex)

	st.generate_normals()
	snow_mountain_mesh.mesh = st.commit()
	snow_mountain_mesh.material_override = cliff_shader_material
	snow_mountain_mesh.visible = true

	var ch: CollisionHelper = gen.get("collision_helper")
	if ch != null:
		ch.sync_trimesh(snow_mountain_mesh, "SnowMountainStaticBody")

func _get_biome_cliff_profile(biome: StopGenerator.Biome) -> Dictionary:
	match biome:
		StopGenerator.Biome.DESERT:
			# Very tall, near-vertical stepped mesas
			return {
				"wall_slope_w": 6.5,
				"t1_height": tier_1_height * 1.45,
				"t1_width": tier_1_width * 1.2,
				"t2_height": tier_2_height * 1.5,
				"cliff_jx": cliff_jitter_x * 0.45,
				"cliff_jy": cliff_jitter_height * 0.4,
				"edge_scale": 0.18,
			}
		StopGenerator.Biome.PLAINS:
			# Taller, noticeably steeper canyon bluffs (still softer than desert/snow)
			return {
				"wall_slope_w": 20.0,
				"t1_height": tier_1_height * 0.85,
				"t1_width": tier_1_width * 1.35,
				"t2_height": tier_2_height * 0.9,
				"cliff_jx": cliff_jitter_x * 0.6,
				"cliff_jy": cliff_jitter_height * 0.5,
				"edge_scale": 0.6,
			}
		StopGenerator.Biome.SNOW:
			# Towering, sharp alpine mountains taller than Desert/Plains cliffs
			return {
				"wall_slope_w": 16.0,
				"t1_height": tier_1_height * 2.15,
				"t1_width": tier_1_width * 0.12,
				"t2_height": tier_2_height * 2.65,
				"cliff_jx": cliff_jitter_x * 1.8,
				"cliff_jy": cliff_jitter_height * 2.4,
				"edge_scale": 1.0,
			}
	return {
		"wall_slope_w": 12.0,
		"t1_height": tier_1_height * 1.2,
		"t1_width": tier_1_width,
		"t2_height": tier_2_height * 1.25,
		"cliff_jx": cliff_jitter_x,
		"cliff_jy": cliff_jitter_height,
		"edge_scale": cliff_edge_jitter_scale,
	}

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

func _lerp_cliff_profile(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	return {
		"wall_slope_w": lerpf(a["wall_slope_w"], b["wall_slope_w"], t),
		"t1_height": lerpf(a["t1_height"], b["t1_height"], t),
		"t1_width": lerpf(a["t1_width"], b["t1_width"], t),
		"t2_height": lerpf(a["t2_height"], b["t2_height"], t),
		"cliff_jx": lerpf(a["cliff_jx"], b["cliff_jx"], t),
		"cliff_jy": lerpf(a["cliff_jy"], b["cliff_jy"], t),
		"edge_scale": lerpf(a["edge_scale"], b["edge_scale"], t),
	}
