class_name TrainCar
extends AnimatableBody3D
## Floor is at the node's origin height. The car faces -Z.

@export var length := 8.0
@export var mass := 100.0
@export var is_engine := false
@export var ride_height := 1.0   # floor height above the track curve
@export var turn_smoothing := 15.0   # meters; higher = gentler turns
@export var bank_effect := 1.0      # 0 = rail tilt never affects derailing

var cargo_mass := 0.0
var consist: Consist
var slope := 0.0
var turn := Vector3.ZERO   # points into the turn; length is 1 / radius
var velocity := Vector3.ZERO
var _last_origin := Vector3.INF
var front_z := 0.0   # coupler positions in car space (front is -Z)
var rear_z := 0.0
var _scale := Vector3.ONE   # as set in the editor

func _ready() -> void:
	add_to_group("cars")
	_scale = scale
	_read_couplers()

func _read_couplers() -> void:
	var zs: Array[float] = []
	for coupler_name in ["Coupler", "Coupler2"]:
		var node := find_child(coupler_name, true, false) as Node3D
		if node:
			zs.append(to_local(node.global_position).z * _scale.z)   # meters
	zs.sort()
	# A single coupler (the engine) is at the rear. Missing ones use length.
	front_z = zs[0] if zs.size() > 1 else -length * 0.5
	rear_z = zs[-1] if zs.size() > 0 else length * 0.5

## Distance from front coupler to rear coupler.
func span() -> float:
	return rear_z - front_z

func total_mass() -> float:
	return mass + cargo_mass

func place(track: Path3D, center: float) -> void:
	var half := length * 0.35   # distance from center to each wheel set
	var front := _point(track, center + half)
	var back := _point(track, center - half)
	if front.is_equal_approx(back):
		return   # off the end of the track; avoid dividing by zero
	var up := (_up(track, center + half) + _up(track, center - half)).normalized()
	var origin := (front + back) * 0.5 + up * ride_height
	if _last_origin != Vector3.INF:
		velocity = (origin - _last_origin) / get_physics_process_delta_time()
	_last_origin = origin
	var heading := _smooth_point(track, center + half) - _smooth_point(track, center - half)
	global_transform = Transform3D(
		Basis.looking_at(heading, up).scaled_local(_scale), origin)
	slope = (front.y - back.y) / front.distance_to(back)

	# Change in flat direction per meter, ignoring hills.
	var flat := Vector3(1, 0, 1)
	var mid := _point(track, center)
	var v1 := (mid - _point(track, center - 2.0)) * flat
	var v2 := (_point(track, center + 2.0) - mid) * flat
	turn = (v2.normalized() - v1.normalized()) / 2.0

## Sideways acceleration felt across the rails.
func side_load(speed: float) -> float:
	var right := global_basis.x.normalized()
	var felt := Vector3.DOWN * 9.8 * bank_effect - turn * speed * speed
	return absf(right.dot(felt))

func _up(track: Path3D, d: float) -> Vector3:
	var up := track.curve.sample_baked_up_vector(d, true)   # true = use tilt
	return (track.global_basis * up).normalized()

func _smooth_point(track: Path3D, d: float) -> Vector3:
	var total := Vector3.ZERO
	for i in range(-3, 4):
		total += _point(track, d + turn_smoothing * i / 3.0)
	return total / 7.0

func _point(track: Path3D, d: float) -> Vector3:
	return track.to_global(track.curve.sample_baked(d, true))
