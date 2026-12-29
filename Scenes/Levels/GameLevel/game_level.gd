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

@export_group("Fog")
@export var clear_fog_density: float = 0.0028
@export var peak_fog_density: float = 0.085

@export_group("Players & Spawning")
@export var players_container: Node3D # Assign the `Players` Node3D
@export var player_scene: PackedScene # Same prefab added to MultiplayerSpawner's Auto Spawn List
@export var auto_brake_duration: float = 2.4 # How long the train takes to screech to a halt

## Manually add player nodes (or peer IDs) here to mark them as left behind.
## When the train finishes auto-braking at a station, they teleport back to their spawn point.
var left_behind_players: Array[Node3D] = []

var _players_by_peer_id: Dictionary = {} # peer_id (int) -> player Node3D
var _player_slots: Dictionary = {} # peer_id (int) -> slot 1..4
var _players_spawned: bool = false
var _is_auto_braking: bool = false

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

	var stop_seed := int(data["stop_seed"])
	var biome := data["biome"] as StopGenerator.Biome
	var is_start: bool = bool(data.get("is_start", false))
	var is_final: bool = bool(data.get("is_final", false))
	var next_opts: Array[int] = run_map.get_next_options(node_id)

	if stop_generator != null:
		stop_generator.generate_stop(stop_seed, biome)
		stop_generator.build_physical_fork(stop_seed, float(data.get("fork_t", 0.5)), next_opts.size() == 2)
		stop_generator.clear_stations()

		var start_dist := stop_generator.reverse_margin_behind_start
		var end_dist := start_dist + stop_generator.stop_length

		if is_start:
			var start_st := stop_generator.spawn_station_at_distance(start_dist, node_id, true, false)
			if start_st != null:
				start_st.lever_pulled.connect(_on_station_lever_pulled)
				# Only spawn players once, on the initial Start Station when GameLevel initializes
				if not _players_spawned:
					_spawn_all_players(start_st)

			var dest_st := stop_generator.spawn_station_at_distance(end_dist, node_id, false, is_final)
			if dest_st != null:
				dest_st.lever_pulled.connect(_on_station_lever_pulled)
				dest_st.train_entered_brake_zone.connect(_on_train_entered_brake_zone)
		else:
			var dest_st := stop_generator.spawn_station_at_distance(end_dist, node_id, false, is_final)
			if dest_st != null:
				dest_st.lever_pulled.connect(_on_station_lever_pulled)
				dest_st.train_entered_brake_zone.connect(_on_train_entered_brake_zone)

		# Position the WebGL shader fog wall beyond the destination station
		var fog_z := - (stop_generator.stop_length + stop_generator.fog_margin_past_station)
		stop_generator.position_fog_wall(fog_z, stop_seed, biome)

		# Point consist at the primary track and line the train up directly beside the start station
		if consist != null:
			consist.track = stop_generator.track_path
			consist.front_distance = start_dist + consist.total_length() * 0.5
			consist.speed = 0.0

	if map_overlay != null:
		map_overlay.refresh()


func _advance_to_stop(next_id: int) -> void:
	_is_at_station = false
	_load_stop_node(next_id)

	if stop_generator != null:
		stop_generator.tween_fog_wall(0.0, 1.4)
		if stop_generator.current_station != null:
			stop_generator.current_station.open_gate()

func _on_station_lever_pulled(_station: Station) -> void:
	depart_station()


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

func set_fork_branch(branch: int) -> void:
	selected_fork_branch = clampi(branch, 0, 1)
	var label := "LEFT" if selected_fork_branch == 0 else "RIGHT"
	print("Fork switch set to: ", label)

	# Swap the active track Path3D on the consist when a physical fork exists
	if stop_generator != null and stop_generator.has_fork and consist != null:
		if selected_fork_branch == 1 and stop_generator.secondary_track_path != null:
			consist.track = stop_generator.secondary_track_path
		else:
			consist.track = stop_generator.track_path


func _tween_fog(target_density: float, duration: float) -> void:
	if world_environment == null or world_environment.environment == null:
		return
	var env := world_environment.environment
	env.fog_enabled = true
	var tw := create_tween()
	tw.tween_property(env, "fog_density", target_density, duration)

func _spawn_all_players(start_station: Station) -> void:
	if _players_spawned or players_container == null or player_scene == null:
		return
	_players_spawned = true

	# Only server/host spawns into the MultiplayerSpawner-watched container
	if not _is_host_or_singleplayer():
		return

	var peer_ids: Array[int] = [1] # Host is always peer 1
	if multiplayer.multiplayer_peer != null and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		for id in multiplayer.get_peers():
			peer_ids.append(int(id))
	peer_ids.sort()

	for i in range(peer_ids.size()):
		var peer_id := peer_ids[i]
		var slot := clampi(i + 1, 1, 4) # 1..4 -> Player1SpawnPoint..Player4SpawnPoint

		var player := player_scene.instantiate() as Node3D
		if player == null:
			continue

		player.name = "Player_%d" % peer_id
		players_container.add_child(player, true)
		player.global_transform = start_station.get_player_spawn_transform(slot)
		player.set_multiplayer_authority(peer_id)

		_players_by_peer_id[peer_id] = player
		_player_slots[peer_id] = slot

func _on_train_entered_brake_zone(station: Station, _body: Node3D) -> void:
	if _is_auto_braking or _is_at_station or consist == null:
		return

	_is_auto_braking = true
	var target_dist := stop_generator.reverse_margin_behind_start + stop_generator.stop_length + consist.total_length() * 0.5

	# Smoothly screech the train to a halt aligned directly with the station
	var tw := create_tween().set_parallel(true)
	tw.tween_property(consist, "throttle", 0.0, 0.25)
	tw.tween_property(consist, "speed", 0.0, auto_brake_duration) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(consist, "front_distance", target_dist, auto_brake_duration) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	tw.chain().tween_callback(func() -> void:
		_is_auto_braking = false
		_on_train_stopped_at_station(station)
	)


func _on_train_stopped_at_station(station: Station) -> void:
	arrive_at_station()
	_teleport_left_behind_players(station)


func _teleport_left_behind_players(station: Station) -> void:
	if left_behind_players.is_empty():
		return

	for player in left_behind_players:
		if player == null or not is_instance_valid(player):
			continue

		var peer_id := player.get_multiplayer_authority()
		var slot: int = int(_player_slots.get(peer_id, 1))
		var target_xf := station.get_player_spawn_transform(slot)

		if multiplayer.multiplayer_peer != null and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
			_rpc_teleport_player.rpc(player.get_path(), target_xf)
		else:
			player.global_transform = target_xf

	left_behind_players.clear()


@rpc("authority", "call_local", "reliable")
func _rpc_teleport_player(player_path: NodePath, target_xf: Transform3D) -> void:
	var p := get_node_or_null(player_path) as Node3D
	if p != null:
		p.global_transform = target_xf
