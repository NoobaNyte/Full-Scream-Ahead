class_name Station
extends Node3D

signal lever_pulled(station: Station)
signal train_entered_brake_zone(station: Station, body: Node3D)

@export_group("Station References")
## the rotating mesh / body of the gate
@export var gate_node: Node3D
@export var light_node: Node3D
@export var brake_zone: Area3D
@export var stop_zone: Area3D                # where the engine must stop
@export var passenger_points_parent: Node3D  # holds the passenger Marker3Ds
@export var spawn_points_parent: Node3D # Assign PlayerSpawnPoints Node3D
@export var departure_lever: Lever # Assign your Lever node here
@export var gate_open_rotation_deg: Vector3 = Vector3(0.0, 72.0, 0.0)
## how long it takes to open the gate once open_gate function is run
@export var gate_open_duration: float = 0.75

var node_id: int = -1
@export var is_start: bool = false
var is_final: bool = false
var is_gate_open: bool = false
var _lever_used: bool = false
var _closed_rot_deg: Vector3 = Vector3.ZERO

var _visited := false
var _left := false

func _ready() -> void:
	if gate_node != null:
		_closed_rot_deg = gate_node.rotation_degrees
	if brake_zone != null:
		brake_zone.body_entered.connect(_on_brake_zone_body_entered)
		brake_zone.area_entered.connect(_on_brake_zone_area_entered)
	if departure_lever != null:
		departure_lever.toggled.connect(_on_lever_toggled)
	if stop_zone != null:
		stop_zone.body_exited.connect(_on_body_exited)
	else:
		push_warning("%s has no Stop Zone assigned." % name)
	if is_start:
		_visited = true
		_welcome.call_deferred()

func _physics_process(_delta: float) -> void:
	if _visited or stop_zone == null:
		return
	for body in stop_zone.get_overlapping_bodies():
		if _is_engine(body) and absf(body.consist.speed) < 0.1:
			_visited = true
			_game().arrive(passenger_points_parent)
			return

func _game() -> Node:
	return get_tree().get_first_node_in_group("game")

func _welcome() -> void:
	_game().spawn_passengers(passenger_points_parent)

func _on_body_exited(body: Node3D) -> void:
	if _visited and not _left and _is_engine(body):
		_left = true
		_game().depart()

func _is_engine(body: Node) -> bool:
	return body is TrainCar and body.is_engine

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
		# Move the handle first, or let_go() would flip the lever back on.
		departure_lever.on = false
		departure_lever.lever_area.rotation.x = departure_lever._end(false)
		departure_lever.let_go()
