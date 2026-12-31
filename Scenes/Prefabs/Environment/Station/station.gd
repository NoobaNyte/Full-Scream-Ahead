class_name Station
extends Node3D

signal lever_pulled(station: Station)
signal train_entered_brake_zone(station: Station, body: Node3D)

@export_group("Station References")
## the rotating mesh / body of the gate
@export var gate_node: Node3D
@export var light_node: Node3D
@export var brake_zone: Area3D
@export var spawn_points_parent: Node3D # Assign PlayerSpawnPoints Node3D
@export var departure_lever: Lever # Assign your Lever node here
@export var gate_open_rotation_deg: Vector3 = Vector3(0.0, 72.0, 0.0)
## how long it takes to open the gate once open_gate function is run
@export var gate_open_duration: float = 0.75

var node_id: int = -1
var is_start: bool = false
var is_final: bool = false
var is_gate_open: bool = false
var _lever_used: bool = false
var _closed_rot_deg: Vector3 = Vector3.ZERO


func _ready() -> void:
	if gate_node != null:
		_closed_rot_deg = gate_node.rotation_degrees

	if brake_zone != null:
		brake_zone.body_entered.connect(_on_brake_zone_body_entered)
		brake_zone.area_entered.connect(_on_brake_zone_area_entered)

	if departure_lever != null:
		departure_lever.toggled.connect(_on_lever_toggled)


func _on_lever_toggled(on: bool) -> void:
	# Only trigger when flipped ON
	if on:
		pull_lever()


## Returns the global transform for Player 1..4 (1-indexed: slot 1 = Player1SpawnPoint)
func get_player_spawn_transform(player_slot: int) -> Transform3D:
	var clamped_slot := clampi(player_slot, 1, 4)
	var parent := spawn_points_parent if spawn_points_parent != null else get_node_or_null("PlayerSpawnPoints")
	if parent != null:
		var marker := parent.get_node_or_null("Player%dSpawnPoint" % clamped_slot) as Marker3D
		if marker != null:
			return marker.global_transform
	return global_transform


func _on_brake_zone_body_entered(body: Node3D) -> void:
	# Destination stations only (don't auto-brake at the Start station while departing)
	if is_start:
		return
	train_entered_brake_zone.emit(self, body)


func _on_brake_zone_area_entered(area: Area3D) -> void:
	if is_start:
		return
	train_entered_brake_zone.emit(self, area)

## when the player pulls the station lever, call this func
## add an @export for a Station var type and assign the station to it in inspector
func pull_lever() -> void:
	if _lever_used or is_gate_open:
		return
	_lever_used = true
	lever_pulled.emit(self)

## after the lever is pulled, the next stops environment and station befin to generate.
## this is automatically called by game_level.gd once the next reachable stop(s) & terrain finish generating for all players
func open_gate() -> void:
	if is_gate_open:
		return
	is_gate_open = true
	if light_node != null:
		light_node.rotate_z(deg_to_rad(180))
	if gate_node != null:
		var tw := create_tween()
		tw.tween_property(gate_node, "rotation_degrees", gate_open_rotation_deg, gate_open_duration) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

## func to instantly close the gate if needed
func close_gate_instant() -> void:
	is_gate_open = false
	_lever_used = false
	if gate_node != null:
		gate_node.rotation_degrees = _closed_rot_deg
	if departure_lever != null:
		departure_lever.on = false
		departure_lever.let_go() # Resets the lever handle back to the off angle
