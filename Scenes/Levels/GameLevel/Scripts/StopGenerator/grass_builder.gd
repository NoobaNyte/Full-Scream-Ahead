class_name GrassBuilder
extends Node

@export var grass_multimesh_instance: MultiMeshInstance3D
@export var plains_grass_material: Material
@export var grass_count: int = 900
@export var grass_min_scale: float = 0.7
@export var grass_max_scale: float = 1.4
@export var grass_track_clearance: float = 6.0


func build(gen: StopGenerator, stop_seed: int, biome: StopGenerator.Biome) -> void:
	if grass_multimesh_instance == null:
		return
	if biome != StopGenerator.Biome.PLAINS:
		grass_multimesh_instance.visible = false
		return
	grass_multimesh_instance.visible = true

	var rng := RandomNumberGenerator.new()
	rng.seed = stop_seed + 4242

	var tuft_mesh := _create_tuft_mesh()
	tuft_mesh.surface_set_material(0, plains_grass_material)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = tuft_mesh
	mm.instance_count = grass_count
	for i in range(grass_count):
		var z := -rng.randf_range(0.0, gen.stop_length)
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var x := gen.get_track_x(z, stop_seed) + rng.randf_range(grass_track_clearance, gen.flat_half_width - 2.0) * side
		var y := gen.get_track_height(z, stop_seed) - 0.05
		var s := rng.randf_range(grass_min_scale, grass_max_scale)
		var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(s, s * rng.randf_range(0.8, 1.3), s))
		mm.set_instance_transform(i, Transform3D(basis, Vector3(x, y, z)))
	grass_multimesh_instance.multimesh = mm


func _create_tuft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i in range(3):
		var a := (float(i) / 3.0) * TAU
		var dir := Vector3(cos(a), 0.0, sin(a))
		var perp := Vector3(-dir.z, 0.0, dir.x) * 0.14
		st.add_vertex(dir * 0.12 - perp)
		st.add_vertex(dir * 0.12 + perp)
		st.add_vertex(dir * 0.47 + Vector3(0.0, 0.95, 0.0))
	st.generate_normals()
	return st.commit()