class_name GameLevel
extends Node3D

signal generation_completed

@export_group("Scene Nodes")
@export var stop_generator: StopGenerator
@export var map_overlay: MapOverlay

@export_group("Sub-Controllers (under Scripts)")
@export var player_ctrl: PlayerSpawnerCtrl
@export var train_ctrl: TrainSpawnerCtrl
@export var station_flow: StationFlowCtrl

@export_group("Run Configuration")
@export var stops: Array[StopConfig] = []
@export var final_stop: StopConfig

var is_generation_complete: bool = false
var run_map: RunMap = RunMap.new()
var selected_fork_branch: int = 0

## Kept here as convenient references for DebugControls or other scripts
var consist: Consist:
	get:
		return train_ctrl.consist if train_ctrl != null else null

var left_behind_players: Array[Node3D]:
	get:
		return player_ctrl.left_behind_players if player_ctrl != null else []

func _ready() -> void:
	if train_ctrl != null:
		train_ctrl.setup(self)
	if player_ctrl != null:
		player_ctrl.setup(self)
	if station_flow != null:
		station_flow.setup(self)

	if is_host_or_singleplayer():
		var master_seed := randi()
		if is_multiplayer_active():
			_rpc_init_run.rpc(master_seed)
		else:
			_init_run(master_seed)


func is_host_or_singleplayer() -> bool:
	return multiplayer.multiplayer_peer == null \
		or multiplayer.multiplayer_peer is OfflineMultiplayerPeer \
		or multiplayer.is_server()


func is_multiplayer_active() -> bool:
	return multiplayer.multiplayer_peer != null \
		and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer


@rpc("authority", "call_local", "reliable")
func _rpc_init_run(master_seed: int) -> void:
	_init_run(master_seed)


func _init_run(master_seed: int) -> void:
	run_map.generate(master_seed, stops, final_stop)
	selected_fork_branch = 0
	if station_flow != null:
		station_flow.reset_state()

	load_stop_node(run_map.current_node_id)

	if map_overlay != null:
		map_overlay.setup(run_map)

	is_generation_complete = true
	generation_completed.emit()

func load_stop_node(node_id: int) -> void:
	var data := run_map.get_node_data(node_id)
	if data.is_empty() or stop_generator == null:
		return

	run_map.current_node_id = node_id
	selected_fork_branch = 0

	var stop_seed := int(data["stop_seed"])
	var biome := data["biome"] as StopGenerator.Biome
	var is_start: bool = bool(data.get("is_start", false))
	var is_final: bool = bool(data.get("is_final", false))
	var next_opts: Array[int] = run_map.get_next_options(node_id)
	var allow_fork := (not is_start) and (next_opts.size() == 2)

	stop_generator.has_fork = allow_fork
	stop_generator.current_fork_t = float(data.get("fork_t", 0.5))
	stop_generator.prev_biome = biome

	if next_opts.size() >= 1:
		var left_data := run_map.get_node_data(next_opts[0])
		stop_generator.left_next_biome = left_data.get("biome", biome) as StopGenerator.Biome
	else:
		stop_generator.left_next_biome = biome

	if next_opts.size() == 2:
		var right_data := run_map.get_node_data(next_opts[1])
		stop_generator.right_next_biome = right_data.get("biome", biome) as StopGenerator.Biome
	else:
		stop_generator.right_next_biome = stop_generator.left_next_biome
	
	stop_generator.apply_stop_config(data.get("config") as StopConfig, stop_seed)
	stop_generator.generate_stop(stop_seed, biome)
	stop_generator.build_physical_fork(stop_seed, stop_generator.current_fork_t, allow_fork)
	stop_generator.clear_stations()

	var start_dist := stop_generator.reverse_margin_behind_start
	var end_dist := start_dist + stop_generator.stop_length

	var start_st := stop_generator.spawn_station_at_distance(start_dist, node_id, true, false)
	if start_st != null and station_flow != null:
		start_st.lever_pulled.connect(station_flow.on_station_lever_pulled)
		if is_start:
			if train_ctrl != null:
				train_ctrl.spawn_train(start_dist)
			if player_ctrl != null:
				player_ctrl.spawn_all_players(start_st)

	var dest_left := stop_generator.spawn_station_at_distance(end_dist, node_id, false, is_final)
	if dest_left != null and station_flow != null:
		dest_left.lever_pulled.connect(station_flow.on_station_lever_pulled)
		dest_left.train_entered_brake_zone.connect(station_flow.on_train_entered_brake_zone)

	if allow_fork and stop_generator.secondary_track_path != null:
		var dest_right := stop_generator.spawn_station_at_distance(end_dist, node_id, false, is_final, stop_generator.secondary_track_path)
		if dest_right != null and station_flow != null:
			dest_right.lever_pulled.connect(station_flow.on_station_lever_pulled)
			dest_right.train_entered_brake_zone.connect(station_flow.on_train_entered_brake_zone)

	if train_ctrl != null:
		train_ctrl.snap_to_station(start_dist)

	var fog_z := - (stop_generator.stop_length + stop_generator.fog_margin_past_station)
	stop_generator.position_fog_wall(fog_z, stop_seed, biome)

	if map_overlay != null:
		map_overlay.refresh()

func set_fork_branch(branch: int) -> void:
	selected_fork_branch = clampi(branch, 0, 1)
	print("Fork switch set to: ", "LEFT" if selected_fork_branch == 0 else "RIGHT")
	if train_ctrl != null and stop_generator != null and stop_generator.has_fork:
		train_ctrl.set_active_branch(selected_fork_branch == 1)
