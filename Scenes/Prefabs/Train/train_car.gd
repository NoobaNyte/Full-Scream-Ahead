class_name TrainCar
extends AnimatableBody3D
## Floor is at the node's origin height. The car faces -Z.
 
@export var length := 8.0
@export var mass := 100.0
@export var is_engine := false
@export var ride_height := 1.0 # floor height above the track curve
 
var cargo_mass := 0.0
var consist: Consist
var slope := 0.0
var curvature := 0.0
 
func total_mass() -> float:
	return mass + cargo_mass
 
func place(track: Path3D, center: float) -> void:
	if track == null or track.curve == null or track.curve.point_count < 2:
		return
	if not is_finite(center):
		return

	var half := length * 0.35 # distance from center to each wheel set
	var front := _point(track, center + half)
	var back := _point(track, center - half)
	var dir := front - back
	var dist := dir.length()

	if dist < 0.001:
		return

	var saved_scale := scale
	global_transform = Transform3D(
		Basis.looking_at(-dir).scaled_local(saved_scale),
		(front + back) * 0.5 + Vector3.UP * ride_height)
	slope = (front.y - back.y) / dist

	# Turn angle per meter, ignoring hills.
	var flat := Vector3(1, 0, 1)
	var mid := _point(track, center)
	var v1 := (mid - _point(track, center - 2.0)) * flat
	var v2 := (_point(track, center + 2.0) - mid) * flat
	if v1.length_squared() > 0.0001 and v2.length_squared() > 0.0001:
		curvature = v1.angle_to(v2) / 2.0
	else:
		curvature = 0.0


func _point(track: Path3D, d: float) -> Vector3:
	if track == null or track.curve == null or track.curve.point_count == 0 or not is_finite(d):
		return Vector3.ZERO
	var clamped_d := clampf(d, 0.0, track.curve.get_baked_length())
	return track.to_global(track.curve.sample_baked(clamped_d, true))
