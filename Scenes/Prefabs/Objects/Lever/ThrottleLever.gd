class_name ThrottleLever
extends BrakeLever
## Stays where it's left, snapping to the nearest notch.

@export var notches := 4

func let_go() -> void:
	held = false
	var amount := inverse_lerp(_end(false), _end(true), lever_area.rotation.x)
	var notch := roundf(amount * notches) / notches
	_target = lerpf(_end(false), _end(true), clampf(notch, 0.0, 1.0))

func _physics_process(delta: float) -> void:
	lever_area.rotation.x = move_toward(lever_area.rotation.x, _target, pull_speed * delta)
	var amount := inverse_lerp(_end(false), _end(true), lever_area.rotation.x)
	var car := _find_car()
	if car and car.consist:
		car.consist.throttle = clampf(amount, 0.0, 1.0)
