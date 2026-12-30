class_name BrakeLever
extends Lever
## Brake strength follows the pull. Springs back to off when released.

func let_go() -> void:
	held = false
	_target = _end(false)

func _physics_process(delta: float) -> void:
	lever_area.rotation.x = move_toward(lever_area.rotation.x, _target, pull_speed * delta)
	var amount := inverse_lerp(_end(false), _end(true), lever_area.rotation.x)
	var car := _find_car()
	if car and car.consist:
		car.consist.brake = clampf(amount, 0.0, 1.0)

func _find_car() -> TrainCar:
	var node := get_parent()
	while node and not node is TrainCar:
		node = node.get_parent()
	return node as TrainCar
