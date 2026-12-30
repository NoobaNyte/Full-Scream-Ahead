class_name CollisionHelper
extends Node

@export var generate_collision: bool = true
@export_flags_3d_physics var collision_layer: int = 1
@export_flags_3d_physics var collision_mask: int = 1


func sync_trimesh(mesh_inst: MeshInstance3D, body_name: String) -> void:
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


func sync_ties(mm_inst: MultiMeshInstance3D, tie_size: Vector3) -> void:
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
	for i in range(mm_inst.multimesh.instance_count):
		var shape_node := CollisionShape3D.new()
		shape_node.shape = shared_box
		shape_node.transform = mm_inst.multimesh.get_instance_transform(i)
		body.add_child(shape_node)
	mm_inst.add_child(body)