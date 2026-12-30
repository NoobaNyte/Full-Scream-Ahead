class_name StopGenerator
extends Node3D

enum Biome {
	DESERT,
	PLAINS,
	SNOW,
}

@export_group("Scene Nodes")
@export var terrain_mesh_instance: MeshInstance3D
@export var ballast_mesh_instance: MeshInstance3D
@export var track_mesh_instance: MeshInstance3D
@export var ties_multimesh_instance: MultiMeshInstance3D
@export var grass_multimesh_instance: MultiMeshInstance3D
@export var track_path: Path3D
@export var world_environment: WorldEnvironment

@export_group("Biome Materials")
@export var desert_ground_material: Material
@export var desert_cliff_material: Material
@export var plains_ground_material: Material
@export var plains_grass_material: Material
@export var plains_cliff_material: Material
@export var snow_ground_material: Material
@export var snow_cliff_material: Material

@export_group("Track Materials")
@export var rail_material: Material
@export var tie_material: Material
@export var ballast_material: Material

@export_group("Collision")
@export var generate_collision: bool = true
@export_flags_3d_physics var collision_layer: int = 1
@export_flags_3d_physics var collision_mask: int = 1

@export_group("Stop Dimensions")
@export var stop_length: float = 400.0
@export var z_steps: int = 80
@export var flat_half_width: float = 135.0
@export var cliff_top_width: float = 225.0
@export var cliff_height: float = 48.0
@export var track_lateral_curve: float = 18.0
@export var rail_gauge: float = 1.25

@export_group("Low-Poly Faceting")
@export var valley_columns_per_side: int = 10 # Subdivides each side so triangles stay chunky/square
@export var cliff_wall_columns: int = 2 # Subdivides each vertical cliff face
@export var tier_ledge_columns: int = 2 # Subdivides the flat shelf between cliff walls
@export var plateau_columns: int = 6 # Subdivides the outer top plateau
@export var ground_jitter_height: float = 1.35 # Y bump on open ground
@export var ground_jitter_xz: float = 2.4 # X/Z nudge for that decimated look
@export var cliff_jitter_height: float = 5.5 # Y bump on cliff walls
@export var cliff_jitter_x: float = 5.0 # X nudge on cliff walls
@export_range(0.0, 1.0, 0.05) var cliff_edge_jitter_scale: float = 0.45 # 0 = flat rim, 0.45 = natural in-between, 1.0 = jagged spikes

@export_group("Plains Grass")
@export var grass_count: int = 900
@export var grass_min_scale: float = 0.7
@export var grass_max_scale: float = 1.4
@export var grass_track_clearance: float = 6.0

@export_group("Track Dimensions")
@export var track_ground_clearance: float = 0.85 # Lifts the entire track, ties, rails & ballast above the ground
@export var tie_spacing: float = 2.4
@export var tie_thickness: float = 0.22
@export var tie_depth: float = 0.45
@export var rail_half_width: float = 0.15
@export var rail_base_y: float = 0.05
@export var rail_top_y: float = 0.38

@export_group("Ballast Dimensions")
@export var ballast_top_half_width: float = 2.5
@export var ballast_bottom_half_width: float = 4.6
@export var ballast_top_y: float = -0.05 # Keeps top of gravel just under the wooden ties
@export var ballast_skirt_depth: float = 3.0 # Extends deep enough to stay planted in the ground
@export var ballast_step: float = 2.0 # Smaller Z segments = chunkier rubble facets
@export var ballast_slope_jitter_x: float = 0.55 # Jagged left/right edge width
@export var ballast_slope_jitter_y: float = 0.25 # Rough rocky bumps along the slope edges
@export var ballast_top_jitter_y: float = 0.04 # Keep tiny so wooden ties don't clip

@export_group("Hills")
@export var hill_amplitude_1: float = 4.0
@export var hill_amplitude_2: float = 1.5

@export_group("Cliff Tiers")
@export var tier_1_height: float = 22.0
@export var tier_1_width: float = 28.0
@export var tier_2_height: float = 26.0
@export var cliff_top_plateau: float = 120.0

@export_group("Station & Fog Wall")
@export var station_scene: PackedScene
@export var station_container: Node3D
@export var fog_wall_mesh: MeshInstance3D # QuadMesh with fog_wall.gdshader
@export var station_side_offset: float = 2.6 # Half track/ballast width + manual margin
@export var station_side: float = 1.0 # 1.0 = Right side of track, -1.0 = Left side
@export var station_flat_zone_length: float = 42.0 # Semi-flat zone length around the station
@export var reverse_margin_behind_start: float = 65.0 # Extra track behind the start station
@export var fog_margin_past_station: float = 38.0 # Extra track/terrain past the station before fog wall

@export_group("Physical Fork Settings")
@export var fork_branch_offset_x: float = 68.0 # Wide split so both routes feel distinct
@export var fork_divider_cliff_height: float = 28.0 # Ridge that rises between the two branches
@export var fork_divider_cliff_width: float = 18.0
@export var secondary_track_mesh: MeshInstance3D
@export var secondary_ballast_mesh: MeshInstance3D
@export var secondary_ties_multimesh: MultiMeshInstance3D
@export var secondary_track_path: Path3D

var current_seed: int = 0
var current_biome: Biome = Biome.DESERT

const BIOME_PALETTES := {
	Biome.DESERT: {
		"ground": Color(0.88, 0.72, 0.45),
		"cliff": Color(0.68, 0.36, 0.22),
		"fog": Color(0.95, 0.78, 0.62),
	},
	Biome.PLAINS: {
		"ground": Color(0.42, 0.68, 0.32),
		"cliff": Color(0.45, 0.42, 0.38),
		"fog": Color(0.75, 0.86, 0.92),
	},
	Biome.SNOW: {
		"ground": Color(0.92, 0.95, 0.98),
		"cliff": Color(0.55, 0.62, 0.72),
		"fog": Color(0.85, 0.90, 0.96),
	},
}

var current_station: Station = null # The station you're currently parked at (whose lever you pull)
var destination_station: Station = null # The station at the end of the current track
var has_fork: bool = false
var current_fork_t: float = 0.5
##var _active_start_z: float = 0.0 # Negative or positive start Z (for reverse margin)


func generate_stop(stop_seed: int, biome: Biome) -> void:
	current_seed = stop_seed
	current_biome = biome

	_apply_biome_environment(biome)
	_build_terrain_ribbon(stop_seed, biome)
	_build_track_curve(stop_seed)
	_build_ballast()
	_build_rails_and_ties()
	_build_plains_grass(stop_seed, biome)


func get_track_height(z: float, stop_seed: int) -> float:
	var dist_from_start := absf(z)
	var dist_from_end := absf(absf(z) - stop_length)

	# Keep start and end station zones mostly flat with subtle natural variation
	var start_blend := smoothstep(station_flat_zone_length * 0.5, station_flat_zone_length, dist_from_start)
	var end_blend := smoothstep(station_flat_zone_length * 0.5, station_flat_zone_length, dist_from_end)
	var zone_blend := minf(start_blend, end_blend)

	var h1 := sin(z * 0.015 + stop_seed * 1.7) * hill_amplitude_1
	var h2 := sin(z * 0.037 + stop_seed * 3.1) * hill_amplitude_2
	var raw_h := maxf(0.0, h1 + h2)

	# Slight 10% undulation even in station zones so it doesn't feel artificially dead-flat
	return lerpf(raw_h * 0.1, raw_h, zone_blend)


func get_track_x(z: float, stop_seed: int) -> float:
	# Keep the entire reverse margin behind z=0 and fog margin past z=-stop_length straight
	if z >= 0.0 or z <= -stop_length:
		return 0.0

	var dist_from_start := absf(z)
	var dist_from_end := absf(stop_length - dist_from_start)

	# Smoothly blend lateral curve to 0 inside the station zones
	var start_blend := smoothstep(station_flat_zone_length * 0.5, station_flat_zone_length, dist_from_start)
	var end_blend := smoothstep(station_flat_zone_length * 0.5, station_flat_zone_length, dist_from_end)
	var zone_blend := minf(start_blend, end_blend)

	var t := clampf(dist_from_start / stop_length, 0.0, 1.0)
	var dir := 1.0 if (stop_seed % 2 == 0) else -1.0
	return sin(t * PI) * track_lateral_curve * dir * zone_blend


func _apply_biome_environment(biome: Biome) -> void:
	if world_environment == null or world_environment.environment == null:
		return
	var env := world_environment.environment
	env.fog_enabled = true
	env.fog_light_color = BIOME_PALETTES[biome]["fog"]
	env.fog_density = 0.0028


func _get_biome_materials(biome: Biome) -> Dictionary:
	match biome:
		Biome.DESERT:
			return {"ground": desert_ground_material, "cliff": desert_cliff_material}
		Biome.PLAINS:
			return {"ground": plains_ground_material, "cliff": plains_cliff_material}
		Biome.SNOW:
			return {"ground": snow_ground_material, "cliff": snow_cliff_material}
	return {"ground": null, "cliff": null}

func _build_terrain_ribbon(stop_seed: int, biome: Biome) -> void:
	if terrain_mesh_instance == null:
		return

	var ground_col: Color = BIOME_PALETTES[biome]["ground"]
	var cliff_col: Color = BIOME_PALETTES[biome]["cliff"]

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

	var x_l_base := -flat_half_width
	var x_l_t1_in := x_l_base - wall_slope_w
	var x_l_t1_out := x_l_t1_in - tier_1_width
	var x_l_top_in := x_l_t1_out - wall_slope_w
	var x_l_top_out := x_l_top_in - cliff_top_plateau

	var x_r_base := flat_half_width
	var x_r_t1_in := x_r_base + wall_slope_w
	var x_r_t1_out := x_r_t1_in + tier_1_width
	var x_r_top_in := x_r_t1_out + wall_slope_w
	var x_r_top_out := x_r_top_in + cliff_top_plateau

	var y_t1 := tier_1_height
	var y_top := tier_1_height + tier_2_height

	# Left plateau -> Wall 2 -> Tier 1 ledge -> Wall 1 -> Continuous Valley -> Wall 1 -> Tier 1 ledge -> Wall 2 -> Right plateau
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
	var z_start := reverse_margin_behind_start
	var z_end := - (stop_length + fog_margin_past_station)
	var total_span := z_start - z_end
	var z_step_len := total_span / float(z_steps)

	var slices: Array[Array] = []
	for i in range(z_steps + 1):
		var z_base := z_start - (float(i) / float(z_steps)) * total_span
		var cx := get_track_x(z_base, stop_seed)
		var cy := get_track_height(z_base, stop_seed)

		var row: Array[Vector3] = []
		for j in range(num_cols):
			var base_x := profile_x[j]
			var base_y := profile_y[j]

			var left_is_cliff := (j > 0 and col_is_cliff[j - 1])
			var right_is_cliff := (j < col_is_cliff.size() and col_is_cliff[j])
			var is_interior_cliff_vert := left_is_cliff and right_is_cliff
			var is_cliff_edge_vert := (left_is_cliff != right_is_cliff)

			var jx_amt := ground_jitter_xz
			var jy_amt := ground_jitter_height

			if is_interior_cliff_vert:
				jx_amt = cliff_jitter_x
				jy_amt = cliff_jitter_height
			elif is_cliff_edge_vert:
				jx_amt = lerpf(ground_jitter_xz, cliff_jitter_x, cliff_edge_jitter_scale)
				jy_amt = lerpf(ground_jitter_height, cliff_jitter_height, cliff_edge_jitter_scale)

			var jx := rng.randf_range(-jx_amt, jx_amt)
			var jy := rng.randf_range(-jy_amt, jy_amt)
			var jz := 0.0
			if i > 0 and i < z_steps:
				jz = rng.randf_range(-z_step_len * 0.28, z_step_len * 0.28)

			var track_dip := 0.0
			if absf(base_x) < ballast_bottom_half_width:
				track_dip = -0.35

			var fork_ridge := 0.0
			if has_fork and z_base < -stop_length * current_fork_t:
				var fork_t_along := clampf(absf(z_base + stop_length * current_fork_t) / (stop_length * (1.0 - current_fork_t)), 0.0, 1.0)
				var branch_cx := smoothstep(0.0, 1.0, fork_t_along) * fork_branch_offset_x
				var mid_x := branch_cx * 0.5
				var dist_to_mid := absf(base_x - mid_x)
				if dist_to_mid < fork_divider_cliff_width and branch_cx > 14.0:
					var ridge_blend := 1.0 - (dist_to_mid / fork_divider_cliff_width)
					fork_ridge = smoothstep(0.0, 1.0, ridge_blend) * fork_divider_cliff_height * smoothstep(14.0, 32.0, branch_cx)

			row.append(Vector3(cx + base_x + jx, cy + base_y + jy + track_dip + fork_ridge, z_base + jz))

		slices.append(row)

	for i in range(z_steps):
		var r0: Array = slices[i]
		var r1: Array = slices[i + 1]
		for j in range(num_cols - 1):
			var is_cliff := col_is_cliff[j]
			var st := st_cliff if is_cliff else st_ground
			var col := cliff_col if is_cliff else ground_col

			var a: Vector3 = r0[j]
			var b: Vector3 = r0[j + 1]
			var c: Vector3 = r1[j + 1]
			var d: Vector3 = r1[j]

			st.set_smooth_group(-1)
			st.set_color(col)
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

	var mats := _get_biome_materials(biome)
	if mats["ground"] != null:
		terrain_mesh_instance.set_surface_override_material(0, mats["ground"])
	else:
		var fallback_ground := StandardMaterial3D.new()
		fallback_ground.vertex_color_use_as_albedo = true
		fallback_ground.roughness = 0.95
		terrain_mesh_instance.set_surface_override_material(0, fallback_ground)

	if mats["cliff"] != null:
		terrain_mesh_instance.set_surface_override_material(1, mats["cliff"])
	else:
		var fallback_cliff := StandardMaterial3D.new()
		fallback_cliff.vertex_color_use_as_albedo = true
		fallback_cliff.roughness = 0.95
		terrain_mesh_instance.set_surface_override_material(1, fallback_cliff)
	
	_sync_trimesh_collision(terrain_mesh_instance, "TerrainStaticBody")

func _build_track_curve(stop_seed: int) -> void:
	if track_path == null:
		return

	var curve := Curve3D.new()
	var z_start := reverse_margin_behind_start # e.g. +65m behind the start station
	var z_end := - (stop_length + fog_margin_past_station) # e.g. -438m past the end station
	var total_span := z_start - z_end
	var steps := z_steps + int(reverse_margin_behind_start / 5.0) + int(fog_margin_past_station / 5.0)

	for i in range(steps + 1):
		var z := z_start - (float(i) / float(steps)) * total_span
		var x := get_track_x(z, stop_seed)
		var y := get_track_height(z, stop_seed) + track_ground_clearance
		curve.add_point(Vector3(x, y, z))

	track_path.curve = curve

## Generates a trapezoidal gravel/ballast rubble bed directly beneath the ties
## that covers the uneven low-poly ground facets without clipping.
func _build_ballast() -> void:
	if ballast_mesh_instance == null or track_path == null or track_path.curve == null:
		return

	var curve := track_path.curve
	var length := curve.get_baked_length()
	var count := maxi(1, int(length / ballast_step))

	var rng := RandomNumberGenerator.new()
	rng.seed = current_seed + 7777

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	st.set_color(Color(0.42, 0.40, 0.37))

	var slices: Array[Array] = []
	for i in range(count + 1):
		var dist := minf(float(i) * ballast_step, length)
		# Slight Z nudge on interior slices to break up straight lines
		var z_jitter := 0.0
		if i > 0 and i < count:
			z_jitter = rng.randf_range(-ballast_step * 0.22, ballast_step * 0.22)

		var xf := curve.sample_baked_with_rotation(clampf(dist + z_jitter, 0.0, length))

		# Mid-slope vertices give the ballast the same stepped, decimated cliff look
		var mid_hw := lerpf(ballast_top_half_width, ballast_bottom_half_width, 0.5)
		var mid_y := lerpf(ballast_top_y, -ballast_skirt_depth, 0.45)

		var row := [
			xf * Vector3(-ballast_bottom_half_width + rng.randf_range(-ballast_slope_jitter_x, ballast_slope_jitter_x), -ballast_skirt_depth, 0.0),
			xf * Vector3(-mid_hw + rng.randf_range(-ballast_slope_jitter_x, ballast_slope_jitter_x), mid_y + rng.randf_range(-ballast_slope_jitter_y, ballast_slope_jitter_y), 0.0),
			xf * Vector3(-ballast_top_half_width + rng.randf_range(-ballast_slope_jitter_x * 0.5, ballast_slope_jitter_x * 0.5), ballast_top_y + rng.randf_range(-ballast_top_jitter_y, ballast_top_jitter_y), 0.0),
			xf * Vector3(ballast_top_half_width + rng.randf_range(-ballast_slope_jitter_x * 0.5, ballast_slope_jitter_x * 0.5), ballast_top_y + rng.randf_range(-ballast_top_jitter_y, ballast_top_jitter_y), 0.0),
			xf * Vector3(mid_hw + rng.randf_range(-ballast_slope_jitter_x, ballast_slope_jitter_x), mid_y + rng.randf_range(-ballast_slope_jitter_y, ballast_slope_jitter_y), 0.0),
			xf * Vector3(ballast_bottom_half_width + rng.randf_range(-ballast_slope_jitter_x, ballast_slope_jitter_x), -ballast_skirt_depth, 0.0),
		]
		slices.append(row)

	# Alternating diagonals + flat normals per triangle = crisp low-poly rubble facets
	for i in range(count):
		var r0: Array = slices[i]
		var r1: Array = slices[i + 1]
		for j in range(r0.size() - 1):
			var a: Vector3 = r0[j]
			var b: Vector3 = r0[j + 1]
			var c: Vector3 = r1[j + 1]
			var d: Vector3 = r1[j]

			st.set_smooth_group(-1)
			if (i + j) % 2 == 0:
				st.add_vertex(a); st.add_vertex(c); st.add_vertex(b)
				st.add_vertex(a); st.add_vertex(d); st.add_vertex(c)
			else:
				st.add_vertex(a); st.add_vertex(d); st.add_vertex(b)
				st.add_vertex(b); st.add_vertex(d); st.add_vertex(c)

	st.generate_normals()
	ballast_mesh_instance.mesh = st.commit()

	if ballast_material != null:
		ballast_mesh_instance.material_override = ballast_material
	else:
		var fallback := StandardMaterial3D.new()
		fallback.vertex_color_use_as_albedo = true
		fallback.roughness = 0.98
		ballast_mesh_instance.material_override = fallback
	
	_sync_trimesh_collision(ballast_mesh_instance, "BallastStaticBody")

func _build_rails_and_ties() -> void:
	if track_path == null or track_path.curve == null:
		return

	var curve := track_path.curve
	var length := curve.get_baked_length()

	if track_mesh_instance != null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_color(Color(0.28, 0.30, 0.34))

		var rail_step := 2.0
		var count := int(length / rail_step)

		for side in [-1.0, 1.0]:
			for i in range(count):
				var d0 := float(i) * rail_step
				var d1 := minf(d0 + rail_step, length)

				var t0 := curve.sample_baked_with_rotation(d0)
				var t1 := curve.sample_baked_with_rotation(d1)

				var off_top := Vector3(side * rail_gauge, rail_top_y, 0.0)
				var off_bot := Vector3(side * rail_gauge, rail_base_y, 0.0)

				var r0 := t0.basis.x * rail_half_width
				var r1 := t1.basis.x * rail_half_width

				var tl0 := t0 * off_top - r0
				var tr0 := t0 * off_top + r0
				var tl1 := t1 * off_top - r1
				var tr1 := t1 * off_top + r1

				var bl0 := t0 * off_bot - r0
				var br0 := t0 * off_bot + r0
				var bl1 := t1 * off_bot - r1
				var br1 := t1 * off_bot + r1

				st.add_vertex(tl0); st.add_vertex(tr0); st.add_vertex(tr1)
				st.add_vertex(tl0); st.add_vertex(tr1); st.add_vertex(tl1)
				st.add_vertex(bl0); st.add_vertex(tl0); st.add_vertex(tl1)
				st.add_vertex(bl0); st.add_vertex(tl1); st.add_vertex(bl1)
				st.add_vertex(tr0); st.add_vertex(br0); st.add_vertex(br1)
				st.add_vertex(tr0); st.add_vertex(br1); st.add_vertex(tr1)

		st.generate_normals()
		track_mesh_instance.mesh = st.commit()
		_sync_trimesh_collision(track_mesh_instance, "RailsStaticBody")

		if rail_material != null:
			track_mesh_instance.material_override = rail_material
		else:
			var fallback_rail_mat := StandardMaterial3D.new()
			fallback_rail_mat.vertex_color_use_as_albedo = true
			fallback_rail_mat.metallic = 0.7
			fallback_rail_mat.roughness = 0.35
			fallback_rail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			track_mesh_instance.material_override = fallback_rail_mat

	if ties_multimesh_instance != null:
		var tie_count := int(length / tie_spacing)

		var tie_mesh := BoxMesh.new()
		tie_mesh.size = Vector3(rail_gauge * 2.0 + 1.3, tie_thickness, tie_depth)

		if tie_material != null:
			tie_mesh.material = tie_material
		else:
			var fallback_tie_mat := StandardMaterial3D.new()
			fallback_tie_mat.albedo_color = Color(0.34, 0.22, 0.12)
			tie_mesh.material = fallback_tie_mat

		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = tie_mesh
		mm.instance_count = tie_count

		for i in range(tie_count):
			var dist := float(i) * tie_spacing
			var xf := curve.sample_baked_with_rotation(dist)
			mm.set_instance_transform(i, xf)

		ties_multimesh_instance.multimesh = mm
		_sync_ties_collision(ties_multimesh_instance, tie_mesh.size)


func _build_plains_grass(stop_seed: int, biome: Biome) -> void:
	if grass_multimesh_instance == null:
		return

	if biome != Biome.PLAINS:
		grass_multimesh_instance.visible = false
		return

	grass_multimesh_instance.visible = true

	var rng := RandomNumberGenerator.new()
	rng.seed = stop_seed + 4242

	var tuft_mesh := _create_grass_tuft_mesh()

	if plains_grass_material != null:
		tuft_mesh.surface_set_material(0, plains_grass_material)
	else:
		var fallback := StandardMaterial3D.new()
		fallback.albedo_color = Color(0.32, 0.62, 0.22)
		fallback.roughness = 0.9
		fallback.cull_mode = BaseMaterial3D.CULL_DISABLED
		tuft_mesh.surface_set_material(0, fallback)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = tuft_mesh
	mm.instance_count = grass_count

	for i in range(grass_count):
		var z := -rng.randf_range(0.0, stop_length)
		var cx := get_track_x(z, stop_seed)
		var cy := get_track_height(z, stop_seed)

		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var offset_x := rng.randf_range(grass_track_clearance, flat_half_width - 2.0) * side
		var x := cx + offset_x

		var s := rng.randf_range(grass_min_scale, grass_max_scale)
		var rot_y := rng.randf_range(0.0, TAU)
		var tuft_basis := Basis(Vector3.UP, rot_y).scaled(Vector3(s, s * rng.randf_range(0.8, 1.3), s))
		mm.set_instance_transform(i, Transform3D(tuft_basis, Vector3(x, cy - 0.05, z)))

	grass_multimesh_instance.multimesh = mm


func _create_grass_tuft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)

	var blade_count := 3
	var base_w := 0.28
	var height := 0.95
	var tilt := 0.35

	for i in range(blade_count):
		var angle := (float(i) / float(blade_count)) * TAU
		var dir := Vector3(cos(angle), 0.0, sin(angle))
		var perp := Vector3(-dir.z, 0.0, dir.x) * (base_w * 0.5)

		var p_left := dir * 0.12 - perp
		var p_right := dir * 0.12 + perp
		var p_tip := dir * (0.12 + tilt) + Vector3(0.0, height, 0.0)

		st.add_vertex(p_left)
		st.add_vertex(p_right)
		st.add_vertex(p_tip)

	st.generate_normals()
	return st.commit()

func clear_stations() -> void:
	if station_container == null:
		return
	for child in station_container.get_children():
		child.queue_free()
	current_station = null
	destination_station = null


## Spawns a Station aligned to the exact Curve3D transform at `dist_along_track`.
## Local X is the ONLY axis offset (station_side * station_side_offset).
func spawn_station_at_distance(dist_along_track: float, node_id: int, is_start: bool, is_final: bool, path_override: Path3D = null) -> Station:
	var target_path := path_override if path_override != null else track_path
	if station_scene == null or station_container == null or target_path == null or target_path.curve == null:
		return null

	var inst := station_scene.instantiate() as Station
	if inst == null:
		push_error("StopGenerator: station_scene root must have station.gd attached.")
		return null

	station_container.add_child(inst)
	inst.node_id = node_id
	inst.is_start = is_start
	inst.is_final = is_final

	var curve := target_path.curve
	var clamped_d := clampf(dist_along_track, 0.0, curve.get_baked_length())
	var track_xf := target_path.global_transform * curve.sample_baked_with_rotation(clamped_d)

	var local_offset := Vector3(station_side * station_side_offset, 0.0, 0.0)
	inst.global_transform = Transform3D(track_xf.basis, track_xf * local_offset)

	if station_side < 0.0:
		inst.rotate_object_local(Vector3.UP, PI)

	inst.close_gate_instant()

	if is_start:
		current_station = inst
	else:
		destination_station = inst

	return inst

## Builds a secondary branching Curve3D + iron rails if this stop has a 2-way fork
func build_physical_fork(stop_seed: int, fork_t: float, enabled: bool) -> void:
	has_fork = enabled
	current_fork_t = fork_t

	if secondary_track_path == null:
		return

	if not enabled:
		secondary_track_path.curve = Curve3D.new()
		if secondary_track_mesh != null:
			secondary_track_mesh.mesh = null
			_sync_trimesh_collision(secondary_track_mesh, "SecondaryRailsStaticBody")
		if secondary_ballast_mesh != null:
			secondary_ballast_mesh.mesh = null
			_sync_trimesh_collision(secondary_ballast_mesh, "SecondaryBallastStaticBody")
		if secondary_ties_multimesh != null:
			secondary_ties_multimesh.multimesh = null
			_sync_ties_collision(secondary_ties_multimesh, Vector3.ONE)
		return

	var curve := Curve3D.new()
	var z_start := reverse_margin_behind_start
	var z_end := - (stop_length + fog_margin_past_station)
	var total_span := z_start - z_end
	var split_z := -stop_length * fork_t
	var steps := z_steps + int(reverse_margin_behind_start / 5.0) + int(fog_margin_past_station / 5.0)

	for i in range(steps + 1):
		var z := z_start - (float(i) / float(steps)) * total_span
		var base_x := get_track_x(z, stop_seed)
		var y := get_track_height(z, stop_seed) + track_ground_clearance

		var offset_x := 0.0
		if z < split_z:
			var t := clampf(absf(z - split_z) / (stop_length * (1.0 - fork_t)), 0.0, 1.0)
			# Keep the end station section straight once offset reaches full fork width
			var end_straight := 1.0 - smoothstep(stop_length - station_flat_zone_length, stop_length - station_flat_zone_length * 0.5, absf(z))
			offset_x = lerpf(smoothstep(0.0, 1.0, t) * fork_branch_offset_x, fork_branch_offset_x, 1.0 - end_straight)

		curve.add_point(Vector3(base_x + offset_x, y, z))

	secondary_track_path.curve = curve
	var length := curve.get_baked_length()
	var split_dist := reverse_margin_behind_start + absf(split_z)

	# 1. Secondary Ballast Bed (starts after split so it doesn't z-fight the main ballast)
	if secondary_ballast_mesh != null:
		var st_b := SurfaceTool.new()
		st_b.begin(Mesh.PRIMITIVE_TRIANGLES)
		st_b.set_smooth_group(-1)
		st_b.set_color(Color(0.42, 0.40, 0.37))

		var rng := RandomNumberGenerator.new()
		rng.seed = stop_seed + 8888
		var count := maxi(1, int((length - split_dist) / ballast_step))
		var slices: Array[Array] = []

		for i in range(count + 1):
			var dist := clampf(split_dist + float(i) * ballast_step, 0.0, length)
			var xf := curve.sample_baked_with_rotation(dist)
			var mid_hw := lerpf(ballast_top_half_width, ballast_bottom_half_width, 0.5)
			var mid_y := lerpf(ballast_top_y, -ballast_skirt_depth, 0.45)

			slices.append([
				xf * Vector3(-ballast_bottom_half_width + rng.randf_range(-ballast_slope_jitter_x, ballast_slope_jitter_x), -ballast_skirt_depth, 0.0),
				xf * Vector3(-mid_hw + rng.randf_range(-ballast_slope_jitter_x, ballast_slope_jitter_x), mid_y + rng.randf_range(-ballast_slope_jitter_y, ballast_slope_jitter_y), 0.0),
				xf * Vector3(-ballast_top_half_width + rng.randf_range(-ballast_slope_jitter_x * 0.5, ballast_slope_jitter_x * 0.5), ballast_top_y, 0.0),
				xf * Vector3(ballast_top_half_width + rng.randf_range(-ballast_slope_jitter_x * 0.5, ballast_slope_jitter_x * 0.5), ballast_top_y, 0.0),
				xf * Vector3(mid_hw + rng.randf_range(-ballast_slope_jitter_x, ballast_slope_jitter_x), mid_y + rng.randf_range(-ballast_slope_jitter_y, ballast_slope_jitter_y), 0.0),
				xf * Vector3(ballast_bottom_half_width + rng.randf_range(-ballast_slope_jitter_x, ballast_slope_jitter_x), -ballast_skirt_depth, 0.0),
			])

		for i in range(count):
			var r0: Array = slices[i]
			var r1: Array = slices[i + 1]
			for j in range(r0.size() - 1):
				var a: Vector3 = r0[j]; var b: Vector3 = r0[j + 1]
				var c: Vector3 = r1[j + 1]; var d: Vector3 = r1[j]
				st_b.set_smooth_group(-1)
				if (i + j) % 2 == 0:
					st_b.add_vertex(a); st_b.add_vertex(c); st_b.add_vertex(b)
					st_b.add_vertex(a); st_b.add_vertex(d); st_b.add_vertex(c)
				else:
					st_b.add_vertex(a); st_b.add_vertex(d); st_b.add_vertex(b)
					st_b.add_vertex(b); st_b.add_vertex(d); st_b.add_vertex(c)

		st_b.generate_normals()
		secondary_ballast_mesh.mesh = st_b.commit()
		secondary_ballast_mesh.material_override = ballast_material if ballast_material != null else null
		_sync_trimesh_collision(secondary_ballast_mesh, "SecondaryBallastStaticBody")

	# 2. Secondary Iron Rails
	if secondary_track_mesh != null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_color(Color(0.28, 0.30, 0.34))

		var rail_step := 2.0
		var count := maxi(1, int((length - split_dist) / rail_step))
		for side in [-1.0, 1.0]:
			for i in range(count):
				var d0 := split_dist + float(i) * rail_step
				var d1 := minf(d0 + rail_step, length)
				var t0 := curve.sample_baked_with_rotation(d0)
				var t1 := curve.sample_baked_with_rotation(d1)
				var off_top := Vector3(side * rail_gauge, rail_top_y, 0.0)
				var off_bot := Vector3(side * rail_gauge, rail_base_y, 0.0)
				var r0 := t0.basis.x * rail_half_width
				var r1 := t1.basis.x * rail_half_width

				var tl0 := t0 * off_top - r0; var tr0 := t0 * off_top + r0
				var tl1 := t1 * off_top - r1; var tr1 := t1 * off_top + r1
				var bl0 := t0 * off_bot - r0; var br0 := t0 * off_bot + r0
				var bl1 := t1 * off_bot - r1; var br1 := t1 * off_bot + r1

				st.add_vertex(tl0); st.add_vertex(tr0); st.add_vertex(tr1)
				st.add_vertex(tl0); st.add_vertex(tr1); st.add_vertex(tl1)
				st.add_vertex(bl0); st.add_vertex(tl0); st.add_vertex(tl1)
				st.add_vertex(bl0); st.add_vertex(tl1); st.add_vertex(bl1)
				st.add_vertex(tr0); st.add_vertex(br0); st.add_vertex(br1)
				st.add_vertex(tr0); st.add_vertex(br1); st.add_vertex(tr1)

		st.generate_normals()
		secondary_track_mesh.mesh = st.commit()
		secondary_track_mesh.material_override = rail_material if rail_material != null else null
		_sync_trimesh_collision(secondary_track_mesh, "SecondaryRailsStaticBody")

	# 3. Secondary Wooden Ties (starts 4m past split so they don't overlap main ties)
	if secondary_ties_multimesh != null:
		var tie_start := split_dist + 4.0
		var tie_count := maxi(0, int((length - tie_start) / tie_spacing))
		var tie_mesh := BoxMesh.new()
		tie_mesh.size = Vector3(rail_gauge * 2.0 + 1.3, tie_thickness, tie_depth)
		if tie_material != null:
			tie_mesh.material = tie_material

		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = tie_mesh
		mm.instance_count = tie_count

		for i in range(tie_count):
			var dist := tie_start + float(i) * tie_spacing
			mm.set_instance_transform(i, curve.sample_baked_with_rotation(dist))

		secondary_ties_multimesh.multimesh = mm
		_sync_ties_collision(secondary_ties_multimesh, tie_mesh.size)

## Places and auto-resizes the shader QuadMesh fog wall to cover the full canyon edge.
func position_fog_wall(z_pos: float, stop_seed: int, biome: Biome) -> void:
	if fog_wall_mesh == null:
		return

	# Auto-scale the QuadMesh to span the full valley + cliffs
	var quad := fog_wall_mesh.mesh as QuadMesh
	if quad != null:
		quad.size = Vector2((flat_half_width + cliff_top_plateau) * 2.2, (tier_1_height + tier_2_height) * 2.5)
	else:
		fog_wall_mesh.scale = Vector3((flat_half_width + cliff_top_plateau) * 2.2, (tier_1_height + tier_2_height) * 2.5, 1.0)

	var cx := get_track_x(z_pos, stop_seed)
	var cy := get_track_height(z_pos, stop_seed) + (tier_1_height + tier_2_height) * 0.65
	fog_wall_mesh.global_position = Vector3(cx, cy, z_pos)
	fog_wall_mesh.visible = true

	var mat := fog_wall_mesh.material_override as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter("fog_color", BIOME_PALETTES[biome]["fog"])
		mat.set_shader_parameter("density", 1.0)


## Fades the fog wall out to density 0, hides it, and ONLY THEN moves it to `next_z_pos`.
func fade_out_and_move_fog_wall(next_z_pos: float, next_stop_seed: int, next_biome: Biome, duration: float = 1.4) -> void:
	if fog_wall_mesh == null:
		return
	var mat := fog_wall_mesh.material_override as ShaderMaterial
	if mat == null:
		position_fog_wall(next_z_pos, next_stop_seed, next_biome)
		return

	fog_wall_mesh.visible = true
	var start_density := float(mat.get_shader_parameter("density"))
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void:
		mat.set_shader_parameter("density", v)
	, start_density, 0.0, duration)

	tw.finished.connect(func() -> void:
		fog_wall_mesh.visible = false
		position_fog_wall(next_z_pos, next_stop_seed, next_biome)
	)

func tween_fog_wall(target_density: float, duration: float) -> void:
	if fog_wall_mesh == null:
		return
	var mat := fog_wall_mesh.material_override as ShaderMaterial
	if mat == null:
		return

	fog_wall_mesh.visible = true
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void:
		mat.set_shader_parameter("density", v)
	, float(mat.get_shader_parameter("density")), target_density, duration)
	if target_density <= 0.01:
		tw.finished.connect(func() -> void: fog_wall_mesh.visible = false)

func _sync_trimesh_collision(mesh_inst: MeshInstance3D, body_name: String) -> void:
	if mesh_inst == null:
		return

	var old := mesh_inst.get_node_or_null(body_name)
	if old != null:
		mesh_inst.remove_child(old)
		old.queue_free()

	if not generate_collision or mesh_inst.mesh == null:
		return

	var body := StaticBody3D.new()
	body.name = body_name
	body.collision_layer = collision_layer
	body.collision_mask = collision_mask

	var shape_node := CollisionShape3D.new()
	shape_node.shape = mesh_inst.mesh.create_trimesh_shape()
	body.add_child(shape_node)
	mesh_inst.add_child(body)


func _sync_ties_collision(mm_inst: MultiMeshInstance3D, tie_size: Vector3) -> void:
	if mm_inst == null:
		return

	var old := mm_inst.get_node_or_null("TiesStaticBody")
	if old != null:
		mm_inst.remove_child(old)
		old.queue_free()

	if not generate_collision or mm_inst.multimesh == null:
		return

	var body := StaticBody3D.new()
	body.name = "TiesStaticBody"
	body.collision_layer = collision_layer
	body.collision_mask = collision_mask

	var shared_box := BoxShape3D.new()
	shared_box.size = tie_size

	var count := mm_inst.multimesh.instance_count
	for i in range(count):
		var shape_node := CollisionShape3D.new()
		shape_node.shape = shared_box
		shape_node.transform = mm_inst.multimesh.get_instance_transform(i)
		body.add_child(shape_node)

	mm_inst.add_child(body)

func animate_fog_wall_to(target_z: float, duration: float = 1.0) -> void:
	if fog_wall_mesh == null:
		return
	fog_wall_mesh.visible = true
	var mat := fog_wall_mesh.material_override as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter("density", 1.0)
	var tw := create_tween()
	tw.tween_property(fog_wall_mesh, "global_position:z", target_z, duration) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	await tw.finished
