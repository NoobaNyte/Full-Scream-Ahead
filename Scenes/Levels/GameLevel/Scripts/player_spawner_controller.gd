class_name PlayerSpawnerCtrl
extends Node

@export var players_container: Node3D
@export var player_scene: PackedScene

var left_behind_players: Array[Node3D] = []
var _player_slots: Dictionary = {}
var _players_spawned: bool = false
var _level: GameLevel


func setup(level: GameLevel) -> void:
	_level = level


func spawn_all_players(start_station: Station) -> void:
	if _players_spawned or players_container == null or player_scene == null:
		return
	_players_spawned = true

	if not _level.is_host_or_singleplayer():
		return

	var peer_ids: Array[int] = [1]
	if _level.is_multiplayer_active():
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
		_player_slots[peer_id] = slot


func set_players_locked(locked: bool) -> void:
	if players_container == null:
		return
	for p in players_container.get_children():
		p.set_physics_process(not locked)
		p.set_process_unhandled_input(not locked)


func capture_relative_offsets(station: Station) -> Dictionary:
	var offsets: Dictionary = {}
	if players_container == null or station == null:
		return offsets
	for p in players_container.get_children():
		if p is Node3D:
			offsets[p.name] = station.to_local(p.global_position)
	return offsets


func restore_relative_offsets(station: Station, offsets: Dictionary) -> void:
	if players_container == null or station == null:
		return
	for p in players_container.get_children():
		if p is Node3D and offsets.has(p.name):
			p.global_position = station.to_global(offsets[p.name] as Vector3)


func teleport_left_behind(station: Station) -> void:
	if left_behind_players.is_empty():
		return
	for player in left_behind_players:
		if player == null or not is_instance_valid(player):
			continue
		var peer_id := player.get_multiplayer_authority()
		var slot: int = int(_player_slots.get(peer_id, 1))
		var target_xf := station.get_player_spawn_transform(slot)

		if _level.is_multiplayer_active():
			_rpc_teleport_player.rpc(player.get_path(), target_xf)
		else:
			player.global_transform = target_xf
	left_behind_players.clear()


@rpc("authority", "call_local", "reliable")
func _rpc_teleport_player(player_path: NodePath, target_xf: Transform3D) -> void:
	var p := _level.get_node_or_null(player_path) as Node3D
	if p != null:
		p.global_transform = target_xf