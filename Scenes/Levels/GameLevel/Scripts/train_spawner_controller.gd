class_name TrainSpawnerCtrl
extends Node

@export var train_container: Node3D
@export var train_scene: PackedScene
@export var station_park_offset: float = 0.0 # Global forward/back offset for both spawning and auto-brake parking

var consist: Consist = null
var _train_spawned: bool = false
var _level: GameLevel


func setup(level: GameLevel) -> void:
	_level = level
	if train_container != null:
		train_container.child_entered_tree.connect(_on_child_entered)


func _on_child_entered(node: Node) -> void:
	if node is Consist:
		consist = node
		var game := get_tree().get_first_node_in_group("game")
		if game:
			game.set_consist(consist)
		if _level.stop_generator != null:
			consist.track = _level.stop_generator.track_path
			consist._place_cars()


func spawn_train(start_dist: float) -> void:
	if _train_spawned or train_container == null or train_scene == null:
		return
	_train_spawned = true

	if not _level.is_host_or_singleplayer():
		return

	var inst := train_scene.instantiate() as Consist
	if inst == null:
		push_error("TrainSpawnerCtrl: train_scene root must have Consist attached.")
		return

	inst.name = "TrainConsist"
	train_container.add_child(inst, true)
	consist = inst
	snap_to_station(start_dist)


func get_park_distance(station_dist: float) -> float:
	if consist == null:
		return station_dist + station_park_offset
	return station_dist + consist.total_length() * 0.5 + station_park_offset


func snap_to_station(start_dist: float) -> void:
	if consist == null or _level.stop_generator == null:
		return
	consist.track = _level.stop_generator.track_path
	consist.throttle = 0.0
	consist.speed = 0.0
	consist.front_distance = get_park_distance(start_dist)
	consist.visible = true
	consist._place_cars()


func set_active_branch(use_secondary: bool) -> void:
	if consist == null or _level.stop_generator == null:
		return
	var gen := _level.stop_generator
	if use_secondary and gen.secondary_track_path != null:
		consist.track = gen.secondary_track_path
	else:
		consist.track = gen.track_path
