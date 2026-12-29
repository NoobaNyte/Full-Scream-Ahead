class_name StopGenerator
extends Node3D

enum Biome {
	DESERT,
	PLAINS,
	SNOW,
}

@export_group("Scene Nodes")
@export var terrain_mesh_instance: MeshInstance3D
@export var track_mesh_instance: MeshInstance3D
@export var ties_multimesh_instance: MultiMeshInstance3D
@export var track_path: Path3D
@export var world_environment: WorldEnvironment

@export_group("Biome Materials")
@export var desert_ground_material: Material
@export var desert_cliff_material: Material
@export var plains_ground_material: Material
@export var plains_cliff_material: Material
@export var snow_ground_material: Material
@export var snow_cliff_material: Material

@export_group("Stop Dimensions")
@export var stop_length: float = 400.0
@export var z_steps: int = 80
@export var flat_half_width: float = 45.0 # Wide open ground before cliffs
@export var cliff_top_width: float = 75.0 # Outer canyon wall edge
@export var cliff_height: float = 24.0
@export var track_lateral_curve: float = 18.0
@export var rail_gauge: float = 1.25 # 1.25m each side = 2.5m wheel-to-wheel

@export_group("Hills")
@export var hill_amplitude_1: float = 4.0
@export var hill_amplitude_2: float = 1.5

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


func generate_stop(stop_seed: int, biome: Biome) -> void:
	current_seed = stop_seed
	current_biome = biome

	_apply_biome_environment(biome)
	_build_terrain_ribbon(stop_seed, biome)
	_build_track_curve(stop_seed)
	_build_rails_and_ties()


func get_track_height(z: float, stop_seed: int) -> float:
	var dist := absf(z)
	# Keep the first 60m flat so the train always spawns and starts cleanly
	if dist < 60.0:
		return 0.0
	var blend := smoothstep(60.0, 100.0, dist) # Smooth ramp into the hills
	var h1 := sin(z * 0.015 + stop_seed * 1.7) * hill_amplitude_1
	var h2 := sin(z * 0.037 + stop_seed * 3.1) * hill_amplitude_2
	return max(0.0, h1 + h2) * blend


func get_track_x(z: float, stop_seed: int) -> float:
	var t := clampf(absf(z) / stop_length, 0.0, 1.0)
	var dir := 1.0 if (stop_seed % 2 == 0) else -1.0
	return sin(t * PI) * track_lateral_curve * dir


func _apply_biome_environment(biome: Biome) -> void:
	if world_environment == null or world_environment.environment == null:
		return
	var env := world_environment.environment
	env.fog_enabled = true
	env.fog_light_color = BIOME_PALETTES[biome]["fog"]
	env.fog_density = 0.004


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

	var st_cliff := SurfaceTool.new()
	st_cliff.begin(Mesh.PRIMITIVE_TRIANGLES)

	var rng := RandomNumberGenerator.new()
	rng.seed = stop_seed

	# Precompute cross-section slices along -Z (forward in Godot)
	var slices: Array[Array] = []
	for i in range(z_steps + 1):
		var z := - (float(i) / float(z_steps)) * stop_length
		var cx := get_track_x(z, stop_seed)
		var cy := get_track_height(z, stop_seed)

		var left_jitter := rng.randf_range(-1.5, 1.5)
		var right_jitter := rng.randf_range(-1.5, 1.5)

		var row := [
			Vector3(cx - cliff_top_width, cy + cliff_height + left_jitter, z),
			Vector3(cx - flat_half_width, cy, z),
			Vector3(cx - 2.0, cy, z),
			Vector3(cx + 2.0, cy, z),
			Vector3(cx + flat_half_width, cy, z),
			Vector3(cx + cliff_top_width, cy + cliff_height + right_jitter, z),
		]
		slices.append(row)

	# Build unindexed flat-shaded triangles split into ground (surface 0) and cliff (surface 1)
	for i in range(z_steps):
		var r0: Array = slices[i]
		var r1: Array = slices[i + 1]
		for j in range(r0.size() - 1):
			var is_cliff := (j == 0 or j == r0.size() - 2)
			var st := st_cliff if is_cliff else st_ground
			var col := cliff_col if is_cliff else ground_col

			var a: Vector3 = r0[j]
			var b: Vector3 = r0[j + 1]
			var c: Vector3 = r1[j + 1]
			var d: Vector3 = r1[j]

			# Reversed winding order (a, c, b) and (a, d, c) so normals point UP along -Z
			st.set_color(col)
			st.add_vertex(a)
			st.add_vertex(c)
			st.add_vertex(b)

			st.set_color(col)
			st.add_vertex(a)
			st.add_vertex(d)
			st.add_vertex(c)

	st_ground.generate_normals()
	st_cliff.generate_normals()

	var mesh := ArrayMesh.new()
	st_ground.commit(mesh)
	st_cliff.commit(mesh)
	terrain_mesh_instance.mesh = mesh
	terrain_mesh_instance.material_override = null # <-- Crucial! Otherwise it overrides both surfaces

	var mats := _get_biome_materials(biome)
	if mats["ground"] != null:
		terrain_mesh_instance.set_surface_override_material(0, mats["ground"])
	if mats["cliff"] != null:
		terrain_mesh_instance.set_surface_override_material(1, mats["cliff"])

	if mats["ground"] is BaseMaterial3D:
		(mats["ground"] as BaseMaterial3D).uv1_triplanar = true
		(mats["ground"] as BaseMaterial3D).uv1_world_triplanar = true


func _build_track_curve(stop_seed: int) -> void:
	if track_path == null:
		return

	var curve := Curve3D.new()
	var steps := z_steps
	for i in range(steps + 1):
		var z := - (float(i) / float(steps)) * stop_length
		var x := get_track_x(z, stop_seed)
		var y := get_track_height(z, stop_seed) + 0.08
		curve.add_point(Vector3(x, y, z))

	track_path.curve = curve


func _build_rails_and_ties() -> void:
	if track_path == null or track_path.curve == null:
		return

	var curve := track_path.curve
	var length := curve.get_baked_length()
	var rail_half_w := 0.09
	var rail_base_y := 0.05
	var rail_top_y := 0.24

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

				var r0 := t0.basis.x * rail_half_w
				var r1 := t1.basis.x * rail_half_w

				var tl0 := t0 * off_top - r0
				var tr0 := t0 * off_top + r0
				var tl1 := t1 * off_top - r1
				var tr1 := t1 * off_top + r1

				var bl0 := t0 * off_bot - r0
				var br0 := t0 * off_bot + r0
				var bl1 := t1 * off_bot - r1
				var br1 := t1 * off_bot + r1

				# Top face
				st.add_vertex(tl0); st.add_vertex(tr0); st.add_vertex(tr1)
				st.add_vertex(tl0); st.add_vertex(tr1); st.add_vertex(tl1)
				# Left side face
				st.add_vertex(bl0); st.add_vertex(tl0); st.add_vertex(tl1)
				st.add_vertex(bl0); st.add_vertex(tl1); st.add_vertex(bl1)
				# Right side face
				st.add_vertex(tr0); st.add_vertex(br0); st.add_vertex(br1)
				st.add_vertex(tr0); st.add_vertex(br1); st.add_vertex(tr1)

		st.generate_normals()
		track_mesh_instance.mesh = st.commit()

		var rail_mat := StandardMaterial3D.new()
		rail_mat.vertex_color_use_as_albedo = true
		rail_mat.metallic = 0.7
		rail_mat.roughness = 0.35
		rail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		track_mesh_instance.material_override = rail_mat

	if ties_multimesh_instance != null:
		var tie_spacing := 1.6
		var tie_count := int(length / tie_spacing)

		var tie_mesh := BoxMesh.new()
		tie_mesh.size = Vector3(rail_gauge * 2.0 + 1.1, 0.1, 0.32)

		var tie_mat := StandardMaterial3D.new()
		tie_mat.albedo_color = Color(0.34, 0.22, 0.12)
		tie_mesh.material = tie_mat

		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = tie_mesh
		mm.instance_count = tie_count

		for i in range(tie_count):
			var dist := float(i) * tie_spacing
			var xf := curve.sample_baked_with_rotation(dist)
			mm.set_instance_transform(i, xf)

		ties_multimesh_instance.multimesh = mm