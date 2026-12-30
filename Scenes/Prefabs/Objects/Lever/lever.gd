class_name Lever
extends Node3D
## Parent container for the whole lever assembly.
## The child Area3D named "Lever" has its origin at the hinge; handle points up (+Y) and tilts along Z.
## Off = tilted toward -Z, on = tilted toward +Z.

signal toggled(on: bool)

@export var on := false
@export var max_angle_degrees := 40.0
@export var pull_speed := 3.0 # radians per second; lower feels heavier

@onready var lever_area: Area3D = $LeverArea

@export var handle_length := 0.8
var _last_look := Vector2.ZERO
var _screen_axis := Vector2.DOWN

@export var look_sensitivity := 2


var held := false
var _target := 0.0
var _log_time := 0.0

func _ready() -> void:
	_target = _end(on)
	lever_area.rotation.x = _target
	print("[lever] ready: ", get_path(), " on=", on,
		" listeners=", toggled.get_connections().size())

func drag(camera: Camera3D) -> void:
	var look := _look(camera)
	var moved := Vector2(-angle_difference(_last_look.x, look.x), look.y - _last_look.y)
	_last_look = look
	var limit := deg_to_rad(max_angle_degrees)
	_target = clampf(_target + moved.dot(_screen_axis) * look_sensitivity, -limit, limit)

func _look(camera: Camera3D) -> Vector2:
	return Vector2(camera.global_rotation.y, camera.global_rotation.x)

func grab(camera: Camera3D) -> void:
	held = true
	_target = lever_area.rotation.x
	_last_look = _look(camera)

	# Direction the handle tip moves as the lever turns toward "on".
	var motion := lever_area.global_basis.z.normalized()
	var tip := lever_area.to_global(Vector3.UP * handle_length)
	var view := (tip - camera.global_position).normalized()
	var seen := motion - view * view.dot(motion)
	_screen_axis = Vector2(seen.dot(camera.global_basis.x), seen.dot(camera.global_basis.y))

	if _screen_axis.length() < 0.3:
		# Moving almost straight at or away from you: toward you = look down.
		_screen_axis = Vector2(0, -1 if motion.dot(view) < 0.0 else 1)
	else:
		_screen_axis = _screen_axis.normalized()

func let_go() -> void:
	print("[lever] released at angle ", snappedf(rad_to_deg(lever_area.rotation.x), 0.1))
	held = false
	# if lever past the middle then it swaps to other state when let go.
	var angle := lever_area.rotation.x
	if absf(angle - _end(not on)) < absf(angle - _end(on)):
		on = not on
		print("[lever] TOGGLED on=", on)
		toggled.emit(on)
	_target = _end(on)

func _physics_process(delta: float) -> void:
	lever_area.rotation.x = move_toward(lever_area.rotation.x, _target, pull_speed * delta)
	# Flips only once pulled nearly all the way across.
	var goal := _end(not on)
	_log_time -= delta
	if held and _log_time <= 0.0:
		_log_time = 0.25
		#print("[lever] angle=", snappedf(rad_to_deg(lever_area.rotation.x), 0.1),
		#	" target=", snappedf(rad_to_deg(_target), 0.1),
		#	" goal=", snappedf(rad_to_deg(goal), 0.1))
	if held and absf(lever_area.rotation.x - goal) < 0.08:
		on = not on
		print("[lever] TOGGLED on=", on)
		toggled.emit(on)

func _end(state: bool) -> float:
	return deg_to_rad(max_angle_degrees if state else -max_angle_degrees)

func _angle_to(point: Vector3) -> float:
	# Transform the grab point into this parent Node3D's space, relative to the hinge (lever_area.position)
	var p := Basis(Vector3.UP, lever_area.rotation.y).inverse() * (to_local(point) - lever_area.position)
	return atan2(p.z, maxf(p.y, 0.2))
