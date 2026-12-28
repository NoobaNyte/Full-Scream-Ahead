extends Node
## Temporary: Up/Down = throttle, B = brake, C = cut the last car.
 
@export var consist: Consist
 
func _physics_process(delta: float) -> void:
	var change := 0.0
	if Input.is_physical_key_pressed(KEY_UP):
		change += 1.0
	if Input.is_physical_key_pressed(KEY_DOWN):
		change -= 1.0
	consist.throttle = clampf(consist.throttle + change * delta, 0.0, 1.0)
	consist.brake = 1.0 if Input.is_physical_key_pressed(KEY_B) else 0.0
 
func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo() and event.physical_keycode == KEY_C:
		if consist.cars.size() > 1:
			consist.cut_after(consist.cars[-2])
 
