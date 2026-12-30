class_name FogWallController
extends Node

@export var fog_wall_mesh: MeshInstance3D


func position_wall(gen: StopGenerator, z_pos: float, stop_seed: int, biome: StopGenerator.Biome) -> void:
	if fog_wall_mesh == null:
		return
	var cliff_h: float = (gen.terrain_builder.tier_1_height + gen.terrain_builder.tier_2_height) if gen.terrain_builder != null else 48.0
	var plateau: float = gen.terrain_builder.cliff_top_plateau if gen.terrain_builder != null else 120.0
	var size_xy := Vector2((gen.flat_half_width + plateau) * 2.2, cliff_h * 2.5)
	var quad := fog_wall_mesh.mesh as QuadMesh
	if quad != null:
		quad.size = size_xy
	else:
		fog_wall_mesh.scale = Vector3(size_xy.x, size_xy.y, 1.0)

	fog_wall_mesh.global_position = Vector3(gen.get_track_x(z_pos, stop_seed), gen.get_track_height(z_pos, stop_seed) + cliff_h * 0.65, z_pos)
	fog_wall_mesh.visible = true
	var mat := fog_wall_mesh.material_override as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter("fog_color", StopGenerator.BIOME_PALETTES[biome]["fog"])
		mat.set_shader_parameter("density", 1.0)


func animate_to(target_z: float, duration: float = 1.0) -> void:
	if fog_wall_mesh == null:
		return
	fog_wall_mesh.visible = true
	var mat := fog_wall_mesh.material_override as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter("density", 1.0)
	var tw := create_tween()
	tw.tween_property(fog_wall_mesh, "global_position:z", target_z, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	await tw.finished