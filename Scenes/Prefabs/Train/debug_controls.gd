extends Node
## Temporary: Up/Down = throttle, B = brake, C = cut the last car.
 
@export var consist: Consist
@export var game_level: GameLevel

func _physics_process(delta: float) -> void:
	var change := 0.0
	if Input.is_physical_key_pressed(KEY_UP):
		change += 1.0
	if Input.is_physical_key_pressed(KEY_DOWN):
		change -= 1.0
	consist.throttle = clampf(consist.throttle + change * delta, 0.0, 1.0)
	consist.brake = 1.0 if Input.is_physical_key_pressed(KEY_B) else 0.0

func _unhandled_input(event: InputEvent) -> void:
	if game_level == null:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_LEFT:
			game_level.set_fork_branch(0)
		elif event.keycode == KEY_RIGHT:
			game_level.set_fork_branch(1)


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo() and event.physical_keycode == KEY_C:
		if consist.cars.size() > 1:
			consist.cut_after(consist.cars[-2])
