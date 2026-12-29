class_name Station
extends Node3D

signal lever_pulled(station: Station)

@export_group("Station References")
@export var gate_node: Node3D
@export var gate_open_rotation_deg: Vector3 = Vector3(0.0, 0.0, 80.0) # Adjust axis to match your gate hinge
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


## Call this from your lever interaction (or debug key)
func pull_lever() -> void:
	if _lever_used or is_gate_open:
		return
	_lever_used = true
	lever_pulled.emit(self)


## Called by GameLevel once the next reachable stop(s) & terrain finish generating for all players
func open_gate() -> void:
	if is_gate_open:
		return
	is_gate_open = true
	if gate_node != null:
		var tw := create_tween()
		tw.tween_property(gate_node, "rotation_degrees", gate_open_rotation_deg, gate_open_duration) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func close_gate_instant() -> void:
	is_gate_open = false
	_lever_used = false
	if gate_node != null:
		gate_node.rotation_degrees = _closed_rot_deg