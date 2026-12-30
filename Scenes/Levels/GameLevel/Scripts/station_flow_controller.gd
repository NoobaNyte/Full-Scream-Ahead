class_name StationFlowCtrl
extends Node

@export var auto_brake_duration: float = 4

var _is_at_station: bool = false
var _is_auto_braking: bool = false
var _level: GameLevel
var _brake_tween: Tween = null


func setup(level: GameLevel) -> void:
	_level = level


func reset_state() -> void:
	_is_at_station = false
	_is_auto_braking = false
	if _brake_tween != null and _brake_tween.is_valid():
		_brake_tween.kill()
	_brake_tween = null


func on_station_lever_pulled(station: Station) -> void:
	if station != null and station.is_start:
		station.open_gate()
		return
	depart_station()


func depart_station() -> void:
	if not _level.is_host_or_singleplayer():
		_rpc_request_depart.rpc_id(1)
		return
	_do_depart()


@rpc("any_peer", "reliable")
func _rpc_request_depart() -> void:
	if _level.is_host_or_singleplayer():
		_do_depart()


func _do_depart() -> void:
	var options := _level.run_map.get_next_options(_level.run_map.current_node_id)
	if options.is_empty():
		print("Run complete!")
		return
	var branch_idx := clampi(_level.selected_fork_branch, 0, options.size() - 1)
	var next_id := options[branch_idx]
	if _level.is_multiplayer_active():
		_rpc_advance_to_stop.rpc(next_id)
	else:
		_advance_to_stop(next_id)


@rpc("authority", "call_local", "reliable")
func _rpc_advance_to_stop(next_id: int) -> void:
	_advance_to_stop(next_id)


func _advance_to_stop(next_id: int) -> void:
	# Kill any active auto-brake tween so it cannot fire after old stations are freed
	if _brake_tween != null and _brake_tween.is_valid():
		_brake_tween.kill()
	_brake_tween = null
	_is_auto_braking = false
	_is_at_station = false

	var gen := _level.stop_generator
	var player_ctrl := _level.player_ctrl

	if gen != null and gen.destination_station != null:
		await gen.animate_fog_wall_to(gen.destination_station.global_position.z, 0.9)

	var loading_screen := Global.main.loading_screen if (Global != null and Global.main != null) else null
	if loading_screen != null:
		await loading_screen.fade_in(loading_screen, 0.35)
	if player_ctrl != null:
		player_ctrl.set_players_locked(true)

	var offsets: Dictionary = {}
	if player_ctrl != null and gen != null:
		offsets = player_ctrl.capture_relative_offsets(gen.destination_station)

	_level.load_stop_node(next_id)

	if player_ctrl != null and gen != null:
		player_ctrl.restore_relative_offsets(gen.current_station, offsets)

	# Wait for physics server to register the new StaticBody3D trimesh colliders
	await get_tree().physics_frame
	await get_tree().physics_frame

	if player_ctrl != null:
		player_ctrl.set_players_locked(false)
	if loading_screen != null:
		await loading_screen.fade_out(loading_screen, 0.4)

	if gen != null and gen.current_station != null:
		gen.current_station.open_gate()

func on_train_entered_brake_zone(station: Station, _body: Node3D) -> void:
	var consist := _level.consist
	var gen := _level.stop_generator
	if _is_auto_braking or _is_at_station or consist == null or gen == null:
		return
	if consist.front_distance < gen.stop_length * 0.5:
		return

	if _brake_tween != null and _brake_tween.is_valid():
		_brake_tween.kill()

	_is_auto_braking = true
	var end_dist := gen.reverse_margin_behind_start + gen.stop_length
	var target_dist := _level.train_ctrl.get_park_distance(end_dist) if _level.train_ctrl != null else (end_dist + consist.total_length() * 0.5)

	_brake_tween = create_tween().set_parallel(true)
	_brake_tween.tween_property(consist, "throttle", 0.0, 0.25)
	_brake_tween.tween_property(consist, "speed", 0.0, auto_brake_duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_brake_tween.tween_property(consist, "front_distance", target_dist, auto_brake_duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_brake_tween.chain().tween_callback(func() -> void:
		_is_auto_braking = false
		_is_at_station = true
		_brake_tween = null
		if is_instance_valid(station) and _level.player_ctrl != null:
			_level.player_ctrl.teleport_left_behind(station)
	)
