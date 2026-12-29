class_name Consist
extends Node3D
## A connected group of cars. This node never moves; it moves its cars.
 
signal derailed
 
@export var track: Path3D
@export var front_distance := 40.0   # meters along the track
@export var coupling_gap := 0.0
@export var engine_force := 600.0
@export var rolling_friction := 0.15
@export var drag := 0.02
@export var brake_force := 6.0
@export var gravity_scale := 1.0     # lower = gentler hills
@export var safe_limit := 4.0        # max speed^2 * curvature
@export var burn_rate := 1.0
@export var fuel := 100.0
 
var cars: Array[TrainCar] = []
var speed := 0.0
var throttle := 0.0   # 0..1
var brake := 0.0      # 0..1
var is_derailed := false
var ahead: Consist    # cut neighbors, so halves can't overlap
var behind: Consist
var _danger_time := 0.0
 
func _ready() -> void:
	# The cut-off half is created in code and receives its cars directly.
	if cars.is_empty():
		for child in get_children():
			if child is TrainCar:
				cars.append(child)
				child.consist = self
	if _track_ready():
		_keep_on_track()
		_place_cars()
 
func _physics_process(delta: float) -> void:
	if is_derailed or cars.is_empty() or not _track_ready():
		return
	_update_speed(delta)
	front_distance += speed * delta
	_keep_on_track()
	_keep_apart()
	_place_cars()
	_check_derail(delta)
 
## False until the track exists and is long enough to hold the train.
func _track_ready() -> bool:
	return track != null and track.curve != null \
		and track.curve.point_count > 1 \
		and track.curve.get_baked_length() >= total_length()
 
func total_mass() -> float:
	var mass := 0.0
	for car in cars:
		mass += car.total_mass()
	return mass
 
func total_length() -> float:
	var length := coupling_gap * maxi(cars.size() - 1, 0)
	for car in cars:
		length += car.span()
	return length
 
func tail_distance() -> float:
	return front_distance - total_length()
 
func has_engine() -> bool:
	return cars.any(func(c: TrainCar): return c.is_engine)
 
func _update_speed(delta: float) -> void:
	var mass := total_mass()
	var slope := 0.0
	for car in cars:
		slope += car.slope * car.total_mass() / mass
 
	var accel := -9.8 * slope * gravity_scale
	if has_engine() and fuel > 0.0:
		accel += engine_force * throttle / mass
		fuel = maxf(fuel - burn_rate * throttle * delta, 0.0)
	speed += accel * delta
 
	# Resistance slows the train but never reverses it.
	var resist := rolling_friction + drag * absf(speed) + brake_force * brake
	speed = move_toward(speed, 0.0, resist * delta)
 
func _keep_on_track() -> void:
	var lowest := total_length()
	var highest := track.curve.get_baked_length()
	if front_distance < lowest or front_distance > highest:
		front_distance = clampf(front_distance, lowest, highest)
		speed = 0.0
 
func _keep_apart() -> void:
	if ahead and front_distance > ahead.tail_distance() - coupling_gap:
		front_distance = ahead.tail_distance() - coupling_gap
		speed = minf(speed, ahead.speed)
	if behind and tail_distance() < behind.front_distance + coupling_gap:
		front_distance = behind.front_distance + coupling_gap + total_length()
		speed = maxf(speed, behind.speed)
 
func _place_cars() -> void:
	var d := front_distance
	for car in cars:
		car.place(track, d + car.front_z)   # puts the front coupler at d
		d -= car.span() + coupling_gap
 
func _check_derail(delta: float) -> void:
	var worst := 0.0
	for car in cars:
		worst = maxf(worst, speed * speed * car.curvature)
	_danger_time = _danger_time + delta if worst > safe_limit else 0.0
	if _danger_time > 1.0:
		is_derailed = true
		speed = 0.0
		derailed.emit()
 
## Uncouples everything behind this car.
func cut_after(car: TrainCar) -> void:
	var i := cars.find(car)
	if i < 0 or i >= cars.size() - 1:
		return
	var rear := Consist.new()
	for setting in ["track", "coupling_gap", "engine_force", "rolling_friction",
			"drag", "brake_force", "gravity_scale", "safe_limit", "speed"]:
		rear.set(setting, get(setting))
	rear.cars = cars.slice(i + 1)
	cars = cars.slice(0, i + 1)
	rear.front_distance = tail_distance() - coupling_gap
	for c in rear.cars:
		c.consist = rear
	rear.ahead = self
	rear.behind = behind
	if behind:
		behind.ahead = rear
	behind = rear
	get_parent().add_child(rear)
 
## Call at stations only.
func add_car(scene: PackedScene) -> bool:
	if absf(speed) > 0.1:
		return false
	var car: TrainCar = scene.instantiate()
	add_child(car)   # must be in the tree to read its couplers
	if tail_distance() - coupling_gap - car.span() < 0.0:
		car.free()
		return false
	car.consist = self
	cars.append(car)
	_place_cars()
	return true
 
