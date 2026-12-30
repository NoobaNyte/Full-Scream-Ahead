class_name StationPlacer
extends Node

@export var station_scene: PackedScene
@export var station_container: Node3D
@export var station_side_offset: float = 2.6
@export var station_side: float = -1.0

var current_station: Station = null
var destination_station: Station = null


func clear_stations() -> void:
	if station_container == null:
		return
	for child in station_container.get_children():
		child.queue_free()
	current_station = null
	destination_station = null


func spawn_at_distance(target_path: Path3D, dist: float, node_id: int, is_start: bool, is_final: bool) -> Station:
	if station_scene == null or station_container == null or target_path == null or target_path.curve == null:
		return null
	var inst := station_scene.instantiate() as Station
	if inst == null:
		push_error("StationPlacer: station_scene root must have station.gd attached.")
		return null
	station_container.add_child(inst)
	inst.node_id = node_id
	inst.is_start = is_start
	inst.is_final = is_final

	var curve := target_path.curve
	var track_xf := target_path.global_transform * curve.sample_baked_with_rotation(clampf(dist, 0.0, curve.get_baked_length()))
	inst.global_transform = Transform3D(track_xf.basis, track_xf * Vector3(station_side * station_side_offset, 0.0, 0.0))
	if station_side < 0.0:
		inst.rotate_object_local(Vector3.UP, PI)
	inst.close_gate_instant()

	if is_start:
		current_station = inst
	else:
		destination_station = inst
	return inst