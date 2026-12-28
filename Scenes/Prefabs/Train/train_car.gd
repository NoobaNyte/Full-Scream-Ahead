class_name TrainCar
extends AnimatableBody3D
## Floor is at the node's origin height. The car faces -Z.
 
@export var length := 8.0
@export var mass := 100.0
@export var is_engine := false
@export var ride_height := 1.0   # floor height above the track curve
 
var cargo_mass := 0.0
var consist: Consist
var slope := 0.0
var curvature := 0.0
 
func total_mass() -> float:
	return mass + cargo_mass
 
func place(track: Path3D, center: float) -> void:
	var half := length * 0.35   # distance from center to each wheel set
	var front := _point(track, center + half)
	var back := _point(track, center - half)
	global_transform = Transform3D(
		Basis.looking_at(front - back),
		(front + back) * 0.5 + Vector3.UP * ride_height)
	slope = (front.y - back.y) / front.distance_to(back)
 
	# Turn angle per meter, ignoring hills.
	var flat := Vector3(1, 0, 1)
	var mid := _point(track, center)
	var v1 := (mid - _point(track, center - 2.0)) * flat
	var v2 := (_point(track, center + 2.0) - mid) * flat
	curvature = v1.angle_to(v2) / 2.0
 
func _point(track: Path3D, d: float) -> Vector3:
	return track.to_global(track.curve.sample_baked(d, true))
 
