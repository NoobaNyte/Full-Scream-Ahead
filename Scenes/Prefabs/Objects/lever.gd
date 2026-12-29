class_name Lever
extends Area3D
## Origin is the hinge; the handle points up (+Y) and tilts along Z.
## Off = tilted toward -Z, on = tilted toward +Z.
 
signal toggled(on: bool)
 
@export var on := false
@export var max_angle_degrees := 40.0
@export var pull_speed := 3.0   # radians per second; lower feels heavier
 
var held := false
var _target := 0.0
var _offset := 0.0
var _log_time := 0.0
 
func _ready() -> void:
	_target = _end(on)
	rotation.x = _target
	print("[lever] ready: ", get_path(), " on=", on,
		" listeners=", toggled.get_connections().size())
 
func grab(point: Vector3) -> void:
	held = true
	_offset = rotation.x - _angle_to(point)   # no jump when grabbed
	print("[lever] grabbed at angle ", snappedf(rad_to_deg(rotation.x), 0.1))
 
func drag(point: Vector3) -> void:
	var limit := deg_to_rad(max_angle_degrees)
	_target = clampf(_angle_to(point) + _offset, -limit, limit)
 
func let_go() -> void:
	print("[lever] released at angle ", snappedf(rad_to_deg(rotation.x), 0.1))
	held = false
	_target = _end(on)   # a half-pulled lever springs back
 
func _physics_process(delta: float) -> void:
	rotation.x = move_toward(rotation.x, _target, pull_speed * delta)
	# Flips only once pulled nearly all the way across.
	var goal := _end(not on)
	_log_time -= delta
	if held and _log_time <= 0.0:
		_log_time = 0.25
		#print("[lever] angle=", snappedf(rad_to_deg(rotation.x), 0.1),
		#	" target=", snappedf(rad_to_deg(_target), 0.1),
		#	" goal=", snappedf(rad_to_deg(goal), 0.1))
	if held and absf(rotation.x - goal) < 0.08:
		on = not on
		print("[lever] TOGGLED on=", on)
		toggled.emit(on)
 
func _end(state: bool) -> float:
	return deg_to_rad(max_angle_degrees if state else -max_angle_degrees)
 
func _angle_to(point: Vector3) -> float:
	var parent := get_parent() as Node3D
	var p := Basis(Vector3.UP, rotation.y).inverse() * (parent.to_local(point) - position)
	return atan2(p.z, maxf(p.y, 0.2))
 
