class_name PlayerPointManager
extends Node

@export var player_points_node_parent: Node3D
@export var lobby_player_scene: PackedScene
@export var max_players: int = 4

var _points: Array[Marker3D] = []
var _spawned_players: Dictionary = {} # peer_id (int) -> Node3D (instantiated LobbyPlayer)


func _ready() -> void:
	_points.clear()
	if player_points_node_parent == null:
		push_warning("PlayerPointManager: player_points_node_parent is not assigned.")
		return

	for child in player_points_node_parent.get_children():
		if child is Marker3D and _points.size() < max_players:
			_points.append(child)

	# Immediately remove any template / editor preview LobbyPlayer nodes on startup
	clear_players()


## Clears all spawned lobby players and re-populates the stands in order
## based on the sorted list of connected peer IDs (Host peer 1 is always first).
func sync_players(peer_ids: Array[int]) -> void:
	clear_players()

	if lobby_player_scene == null:
		push_warning("PlayerPointManager: lobby_player_scene is not assigned.")
		return

	# Sort so Host (peer_id 1) is always on Player1Point, followed by joiners in order
	var sorted_ids: Array[int] = peer_ids.duplicate()
	sorted_ids.sort()

	for i in range(mini(sorted_ids.size(), _points.size())):
		var peer_id: int = sorted_ids[i]
		var point: Marker3D = _points[i]

		var lobby_player: Node = lobby_player_scene.instantiate()
		point.add_child(lobby_player)
		if lobby_player is Node3D:
			(lobby_player as Node3D).transform = Transform3D.IDENTITY

		_spawned_players[peer_id] = lobby_player


## Removes both tracked runtime players and any leftover editor/preview children
## inside each PlayerPoint marker.
func clear_players() -> void:
	for point in _points:
		for child in point.get_children():
			child.queue_free()

	_spawned_players.clear()
