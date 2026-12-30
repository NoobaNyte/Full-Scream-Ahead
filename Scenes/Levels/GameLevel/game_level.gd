class_name GameLevel
extends Node3D

signal generation_completed

@export_group("Scene Nodes")
@export var stop_generator: StopGenerator
@export var map_overlay: MapOverlay

@export_group("Run Configuration")
@export var stops: Array[StopConfig] = []
@export var final_stop: StopConfig

@export_group("Players & Spawning")
@export var players_container: Node3D # Assign the `Players` Node3D
@export var player_scene: PackedScene # Same prefab added to MultiplayerSpawner's Auto Spawn List
@export var auto_brake_duration: float = 2.4 # How long the train takes to screech to a halt

@export_group("Train & Spawning")
@export var train_container: Node3D # Assign the `TrainContainer` Node3D
@export var train_scene: PackedScene # Same Consist prefab added to TrainSpawner's Auto Spawn List
@export var train_start_offset: float = 0.0 # Fine-tune forward/back alignment beside the Start Station

var consist: Consist = null # Assigned automatically when spawned into TrainContainer
var _train_spawned: bool = false

## Manually add player nodes here to mark them as left behind.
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

var _next_segment_z: float = 0.0
var _active_generator: StopGenerator = null

func _ready() -> void:
	# Replicate track reference for joining clients when MultiplayerSpawner spawns the train
	if train_container != null:
		train_container.child_entered_tree.connect(func(node: Node) -> void:
			if node is Consist:
				consist = node
				if stop_generator != null:
					consist.track = stop_generator.track_path
					consist._place_cars()
		)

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
		# Set fork flags BEFORE generate_stop() so the dividing cliff ridge builds cleanly
		var allow_fork := (not is_start) and (next_opts.size() == 2)
		stop_generator.has_fork = allow_fork
		stop_generator.current_fork_t = float(data.get("fork_t", 0.5))

		stop_generator.generate_stop(stop_seed, biome)
		stop_generator.build_physical_fork(stop_seed, stop_generator.current_fork_t, allow_fork)
		stop_generator.clear_stations()

		var start_dist := stop_generator.reverse_margin_behind_start
		var end_dist := start_dist + stop_generator.stop_length

		# Always spawn the starting/current station at start_dist
		var start_st := stop_generator.spawn_station_at_distance(start_dist, node_id, true, false)
		if start_st != null:
			start_st.lever_pulled.connect(_on_station_lever_pulled)
			if is_start:
				if not _train_spawned:
					_spawn_train(start_dist)
				if not _players_spawned:
					_spawn_all_players(start_st)

		# Destination station on the main (LEFT) track
		var dest_st_left := stop_generator.spawn_station_at_distance(end_dist, node_id, false, is_final)
		if dest_st_left != null:
			dest_st_left.lever_pulled.connect(_on_station_lever_pulled)
			dest_st_left.train_entered_brake_zone.connect(_on_train_entered_brake_zone)

		# If forked, spawn a second destination station on the RIGHT fork track
		if allow_fork and stop_generator.secondary_track_path != null:
			var dest_st_right := stop_generator.spawn_station_at_distance(end_dist, node_id, false, is_final, stop_generator.secondary_track_path)
			if dest_st_right != null:
				dest_st_right.lever_pulled.connect(_on_station_lever_pulled)
				dest_st_right.train_entered_brake_zone.connect(_on_train_entered_brake_zone)

		# Snap train to the new starting station
		if consist != null:
			consist.track = stop_generator.track_path
			consist.front_distance = start_dist + consist.total_length() * 0.5 + train_start_offset
			consist.speed = 0.0
			consist._place_cars()

		# Position fog wall at the far edge past the destination stations
		var fog_z := - (stop_generator.stop_length + stop_generator.fog_margin_past_station)
		stop_generator.position_fog_wall(fog_z, stop_seed, biome)

	if map_overlay != null:
		map_overlay.refresh()


func _advance_to_stop(next_id: int) -> void:
	_is_at_station = false

	# 1. Animate the fog wall rolling in toward the current station
	if stop_generator != null and stop_generator.destination_station != null:
		await stop_generator.animate_fog_wall_to(stop_generator.destination_station.global_position.z, 0.9)

	# 2. Fade in the global loading screen and lock player movement
	var loading_screen := Global.main.loading_screen if (Global != null and Global.main != null) else null
	if loading_screen != null:
		await loading_screen.fade_in(loading_screen, 0.35)
	_set_players_locked(true)

	# 3. Record every player's position relative to the station they were standing at
	var relative_offsets: Dictionary = {}
	if stop_generator != null and stop_generator.destination_station != null:
		var old_st := stop_generator.destination_station
		for p in players_container.get_children():
			if p is Node3D:
				relative_offsets[p.name] = old_st.to_local(p.global_position)

	# 4. Generate the new zone reusing StopGenerator (old collisions cleared immediately)
	_load_stop_node(next_id)

	# 5. Restore players to the exact same spot relative to the new starting station
	if stop_generator != null and stop_generator.current_station != null:
		var new_st := stop_generator.current_station
		for p in players_container.get_children():
			if p is Node3D and relative_offsets.has(p.name):
				var local_pos: Vector3 = relative_offsets[p.name]
				p.global_position = new_st.to_global(local_pos)

	# 6. Wait a frame for physics/colliders to settle, then unlock players & fade out loading screen
	await get_tree().process_frame
	_set_players_locked(false)
	if loading_screen != null:
		await loading_screen.fade_out(loading_screen, 0.4)

	if stop_generator != null and stop_generator.current_station != null:
		stop_generator.current_station.open_gate()


func _set_players_locked(locked: bool) -> void:
	if players_container == null:
		return
	for p in players_container.get_children():
		p.set_physics_process(not locked)
		p.set_process_unhandled_input(not locked)


func _on_station_lever_pulled(station: Station) -> void:
	if station != null and station.is_start:
		# Initial starting station: don't generate anything, just lift the gate
		station.open_gate()
		return
	depart_station()


func arrive_at_station() -> void:
	if _is_at_station:
		return
	_is_at_station = true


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

	if stop_generator != null and stop_generator.has_fork and consist != null:
		if selected_fork_branch == 1 and stop_generator.secondary_track_path != null:
			consist.track = stop_generator.secondary_track_path
		else:
			consist.track = stop_generator.track_path


func _spawn_all_players(start_station: Station) -> void:
	if _players_spawned or players_container == null or player_scene == null:
		return
	_players_spawned = true

	if not _is_host_or_singleplayer():
		return

	var peer_ids: Array[int] = [1]
	if multiplayer.multiplayer_peer != null and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		for id in multiplayer.get_peers():
			peer_ids.append(int(id))
	peer_ids.sort()

	for i in range(peer_ids.size()):
		var peer_id := peer_ids[i]
		var slot := clampi(i + 1, 1, 4)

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
	# Only auto-brake when actually driving toward the destination station
	if _is_auto_braking or _is_at_station or consist == null or consist.front_distance < stop_generator.stop_length * 0.5:
		return

	_is_auto_braking = true
	var target_dist := stop_generator.reverse_margin_behind_start + stop_generator.stop_length + consist.total_length() * 0.5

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


func _spawn_train(start_dist: float) -> void:
	if _train_spawned or train_container == null or train_scene == null:
		return
	_train_spawned = true

	if not _is_host_or_singleplayer():
		return

	var inst := train_scene.instantiate() as Consist
	if inst == null:
		push_error("GameLevel: train_scene root must have the Consist script attached.")
		return

	inst.name = "TrainConsist"
	train_container.add_child(inst, true)
	consist = inst

	# Assign the freshly generated Path3D and snap right beside the Start Station
	consist.track = stop_generator.track_path
	var aligned_dist := start_dist + consist.total_length() * 0.5 + train_start_offset
	consist.front_distance = aligned_dist
	consist.speed = 0.0
	consist._place_cars()
