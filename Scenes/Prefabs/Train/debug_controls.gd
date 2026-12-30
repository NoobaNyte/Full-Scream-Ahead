extends Node
## Temporary: Up/Down = throttle, B = brake, C = cut the last car.

@export var consist: Consist
@export var game_level: GameLevel

func _get_consist() -> Consist:
	if consist != null and is_instance_valid(consist):
		return consist
	if game_level != null and game_level.consist != null and is_instance_valid(game_level.consist):
		return game_level.consist
	return null

func _unhandled_input(event: InputEvent) -> void:
	if game_level == null:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_LEFT:
			game_level.set_fork_branch(0)
		elif event.keycode == KEY_RIGHT:
			game_level.set_fork_branch(1)

func _unhandled_key_input(event: InputEvent) -> void:
	var c := _get_consist()
	if c == null:
		return
	if event.is_pressed() and not event.is_echo() and event.physical_keycode == KEY_C:
		if c.cars.size() > 1:
			c.cut_after(c.cars[-2])
