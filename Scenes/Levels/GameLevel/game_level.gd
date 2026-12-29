class_name GameLevel
extends Node3D

signal generation_completed

@export_group("Scene Nodes")
@export var stop_generator: StopGenerator
@export var consist: Consist
@export var map_overlay: MapOverlay
@export var world_environment: WorldEnvironment

@export_group("Run Configuration")
@export var stops: Array[StopConfig] = []
@export var final_stop: StopConfig

@export_group("PEAK Fog")
@export var clear_fog_density: float = 0.0028
@export var peak_fog_density: float = 0.085

var is_generation_complete: bool = false
var run_map: RunMap = RunMap.new()

## 0 = Left (default), 1 = Right
var selected_fork_branch: int = 0
var _is_at_station: bool = false


func _ready() -> void:
	# Host (or singleplayer) generates the master seed and initiates environment generation
	if _is_host_or_singleplayer():
		var master_seed := randi()
		if multiplayer.multiplayer_peer != null and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
			_rpc_init_run.rpc(master_seed)
		else:
			_init_run(master_seed)


func _is_host_or_singleplayer() -> bool:
	return multiplayer.multiplayer_peer == null \
		or multiplayer.multiplayer_peer is OfflineMultiplayerPeer \
		or multiplayer.is_server()


@rpc("authority", "call_local", "reliable")
func _rpc_init_run(master_seed: int) -> void:
	_init_run(master_seed)


func _init_run(master_seed: int) -> void:
	run_map.generate(master_seed, stops, final_stop)
	selected_fork_branch = 0
	_is_at_station = false

	_load_stop_node(run_map.current_node_id)

	if map_overlay != null:
		map_overlay.setup(run_map)

	is_generation_complete = true
	generation_completed.emit()


func _load_stop_node(node_id: int) -> void:
	var data := run_map.get_node_data(node_id)
	if data.is_empty():
		return

	run_map.current_node_id = node_id
	selected_fork_branch = 0

	if stop_generator != null:
		stop_generator.generate_stop(int(data["stop_seed"]), data["biome"] as StopGenerator.Biome)

	if map_overlay != null:
		map_overlay.refresh()

	# Clear fog so the player sees the newly generated stop
	_tween_fog(clear_fog_density, 1.2)


## Called when the train hits the end of the current stop track
func arrive_at_station() -> void:
	if _is_at_station:
		return
	_is_at_station = true
	# Roll in heavy PEAK-style fog while parked at the station
	_tween_fog(peak_fog_density, 1.0)


## Called by your station "Depart / Campfire" button
func depart_station() -> void:
	if not _is_host_or_singleplayer():
		_rpc_request_depart.rpc_id(1)
		return
	_do_depart()


@rpc("any_peer", "reliable")
func _rpc_request_depart() -> void:
	if _is_host_or_singleplayer():
		_do_depart()


func _do_depart() -> void:
	var options := run_map.get_next_options(run_map.current_node_id)
	if options.is_empty():
		print("Run complete!")
		return

	var branch_idx := clampi(selected_fork_branch, 0, options.size() - 1)
	var next_id := options[branch_idx]

	if multiplayer.multiplayer_peer != null and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		_rpc_advance_to_stop.rpc(next_id)
	else:
		_advance_to_stop(next_id)


@rpc("authority", "call_local", "reliable")
func _rpc_advance_to_stop(next_id: int) -> void:
	_advance_to_stop(next_id)


func _advance_to_stop(next_id: int) -> void:
	_is_at_station = false
	_load_stop_node(next_id)
	if consist != null:
		consist.front_distance = consist.total_length() + 5.0
		consist.speed = 0.0


func set_fork_branch(branch: int) -> void:
	selected_fork_branch = clampi(branch, 0, 1)
	var label := "LEFT" if selected_fork_branch == 0 else "RIGHT"
	print("Fork switch set to: ", label)


func _tween_fog(target_density: float, duration: float) -> void:
	if world_environment == null or world_environment.environment == null:
		return
	var env := world_environment.environment
	env.fog_enabled = true
	var tw := create_tween()
	tw.tween_property(env, "fog_density", target_density, duration)