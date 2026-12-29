class_name Station
extends Node3D

signal lever_pulled(station: Station)

@export_group("Station References")
## the rotating mesh / body of the gate
@export var gate_node: Node3D
@export var gate_open_rotation_deg: Vector3 = Vector3(0.0, 0.0, 0.0) # Adjust axis to match your gate hinge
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