class_name TrackBuilder
extends Node

@export var track_path: Path3D
@export var ballast_mesh_instance: MeshInstance3D
@export var track_mesh_instance: MeshInstance3D
@export var ties_multimesh_instance: MultiMeshInstance3D

@export_group("Materials")
@export var rail_material: Material
@export var tie_material: Material
@export var ballast_material: Material

@export_group("Dimensions")
@export var tie_spacing: float = 2.4
@export var tie_thickness: float = 0.22
@export var tie_depth: float = 0.45
@export var rail_half_width: float = 0.15
@export var rail_base_y: float = 0.05
@export var rail_top_y: float = 0.38
@export var ballast_top_half_width: float = 2.5
@export var ballast_bottom_half_width: float = 4.6
@export var ballast_top_y: float = -0.05
@export var ballast_skirt_depth: float = 3.0
@export var ballast_step: float = 2.0
@export var ballast_slope_jitter_x: float = 0.55
@export var ballast_slope_jitter_y: float = 0.25
@export var ballast_top_jitter_y: float = 0.04


func build(gen: StopGenerator, stop_seed: int) -> void:
	if track_path == null:
		return
	var curve := Curve3D.new()
	curve.up_vector_enabled = true
	var z_start := gen.reverse_margin_behind_start
	var z_end := - (gen.stop_length + gen.fog_margin_past_station)
	var total_span := z_start - z_end
	var steps := gen.z_steps + int(gen.reverse_margin_behind_start / 5.0) + int(gen.fog_margin_past_station / 5.0)

	for i in range(steps + 1):
		var z := z_start - (float(i) / float(steps)) * total_span
		var x := gen.get_track_x(z, stop_seed)
		var y := gen.get_track_height(z, stop_seed) + gen.track_ground_clearance
		curve.add_point(Vector3(x, y, z))
		curve.set_point_tilt(i, 0.0) # Forces rails back to flat upright tilt
	track_path.curve = curve

	build_ballast(gen, curve, 0.0, ballast_mesh_instance, "BallastStaticBody", stop_seed + 7777)
	build_rails(gen, curve, 0.0, track_mesh_instance, "RailsStaticBody")
	build_ties(gen, curve, 0.0, ties_multimesh_instance)


func build_ballast(gen: StopGenerator, curve: Curve3D, start_dist: float, mesh_inst: MeshInstance3D, body_name: String, seed_val: int) -> void:
	if mesh_inst == null or curve == null:
		return
	var length := curve.get_baked_length()
	var count := maxi(1, int((length - start_dist) / ballast_step))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	st.set_color(Color(0.42, 0.40, 0.37))

	var slices: Array[Array] = []
	for i in range(count + 1):
		var dist := clampf(start_dist + float(i) * ballast_step, 0.0, length)
		var z_jit := rng.randf_range(-ballast_step * 0.22, ballast_step * 0.22) if (i > 0 and i < count) else 0.0
		var xf := curve.sample_baked_with_rotation(clampf(dist + z_jit, 0.0, length))
		var mid_hw := lerpf(ballast_top_half_width, ballast_bottom_half_width, 0.5)
		var mid_y := lerpf(ballast_top_y, -ballast_skirt_depth, 0.45)
		slices.append([
			xf * Vector3(-ballast_bottom_half_width + rng.randf_range(-ballast_slope_jitter_x, ballast_slope_jitter_x), -ballast_skirt_depth, 0.0),
			xf * Vector3(-mid_hw + rng.randf_range(-ballast_slope_jitter_x, ballast_slope_jitter_x), mid_y + rng.randf_range(-ballast_slope_jitter_y, ballast_slope_jitter_y), 0.0),
			xf * Vector3(-ballast_top_half_width + rng.randf_range(-ballast_slope_jitter_x * 0.5, ballast_slope_jitter_x * 0.5), ballast_top_y + rng.randf_range(-ballast_top_jitter_y, ballast_top_jitter_y), 0.0),
			xf * Vector3(ballast_top_half_width + rng.randf_range(-ballast_slope_jitter_x * 0.5, ballast_slope_jitter_x * 0.5), ballast_top_y + rng.randf_range(-ballast_top_jitter_y, ballast_top_jitter_y), 0.0),
			xf * Vector3(mid_hw + rng.randf_range(-ballast_slope_jitter_x, ballast_slope_jitter_x), mid_y + rng.randf_range(-ballast_slope_jitter_y, ballast_slope_jitter_y), 0.0),
			xf * Vector3(ballast_bottom_half_width + rng.randf_range(-ballast_slope_jitter_x, ballast_slope_jitter_x), -ballast_skirt_depth, 0.0),
		])

	for i in range(count):
		var r0: Array = slices[i]; var r1: Array = slices[i + 1]
		for j in range(r0.size() - 1):
			var a: Vector3 = r0[j]; var b: Vector3 = r0[j + 1]; var c: Vector3 = r1[j + 1]; var d: Vector3 = r1[j]
			st.set_smooth_group(-1)
			if (i + j) % 2 == 0:
				st.add_vertex(a); st.add_vertex(c); st.add_vertex(b); st.add_vertex(a); st.add_vertex(d); st.add_vertex(c)
			else:
				st.add_vertex(a); st.add_vertex(d); st.add_vertex(b); st.add_vertex(b); st.add_vertex(d); st.add_vertex(c)

	st.generate_normals()
	mesh_inst.mesh = st.commit()
	mesh_inst.material_override = ballast_material
	if gen.collision_helper != null:
		gen.collision_helper.sync_trimesh(mesh_inst, body_name)


func build_rails(gen: StopGenerator, curve: Curve3D, start_dist: float, mesh_inst: MeshInstance3D, body_name: String) -> void:
	if mesh_inst == null or curve == null:
		return
	var length := curve.get_baked_length()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color(0.28, 0.30, 0.34))

	var rail_step := 2.0
	var count := maxi(1, int((length - start_dist) / rail_step))
	for side in [-1.0, 1.0]:
		for i in range(count):
			var d0 := start_dist + float(i) * rail_step
			var d1 := minf(d0 + rail_step, length)
			var t0 := curve.sample_baked_with_rotation(d0)
			var t1 := curve.sample_baked_with_rotation(d1)
			var off_top := Vector3(side * gen.rail_gauge, rail_top_y, 0.0)
			var off_bot := Vector3(side * gen.rail_gauge, rail_base_y, 0.0)
			var r0 := t0.basis.x * rail_half_width; var r1 := t1.basis.x * rail_half_width
			var tl0 := t0 * off_top - r0; var tr0 := t0 * off_top + r0
			var tl1 := t1 * off_top - r1; var tr1 := t1 * off_top + r1
			var bl0 := t0 * off_bot - r0; var br0 := t0 * off_bot + r0
			var bl1 := t1 * off_bot - r1; var br1 := t1 * off_bot + r1
			st.add_vertex(tl0); st.add_vertex(tr0); st.add_vertex(tr1); st.add_vertex(tl0); st.add_vertex(tr1); st.add_vertex(tl1)
			st.add_vertex(bl0); st.add_vertex(tl0); st.add_vertex(tl1); st.add_vertex(bl0); st.add_vertex(tl1); st.add_vertex(bl1)
			st.add_vertex(tr0); st.add_vertex(br0); st.add_vertex(br1); st.add_vertex(tr0); st.add_vertex(br1); st.add_vertex(tr1)

	st.generate_normals()
	mesh_inst.mesh = st.commit()
	mesh_inst.material_override = rail_material
	if gen.collision_helper != null:
		gen.collision_helper.sync_trimesh(mesh_inst, body_name)


func build_ties(gen: StopGenerator, curve: Curve3D, start_dist: float, mm_inst: MultiMeshInstance3D) -> void:
	if mm_inst == null or curve == null:
		return
	var length := curve.get_baked_length()
	var tie_count := maxi(0, int((length - start_dist) / tie_spacing))
	var tie_mesh := BoxMesh.new()
	tie_mesh.size = Vector3(gen.rail_gauge * 2.0 + 1.3, tie_thickness, tie_depth)
	if tie_material != null:
		tie_mesh.material = tie_material
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = tie_mesh
	mm.instance_count = tie_count
	for i in range(tie_count):
		mm.set_instance_transform(i, curve.sample_baked_with_rotation(start_dist + float(i) * tie_spacing))
	mm_inst.multimesh = mm
	if gen.collision_helper != null:
		gen.collision_helper.sync_ties(mm_inst, tie_mesh.size)