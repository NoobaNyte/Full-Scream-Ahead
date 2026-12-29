extends Node

## main.gd sets this on ready
var main: Main = null

func load_next_level(
	scene_path_to_load: String,
	loading_screen_fade_in_time: float = 0.5,
	loading_screen_fade_out_time: float = 0.5
) -> void:
	if main == null:
		push_warning("Global.load_next_level: main is not assigned yet.")
		return
	main.load_level(scene_path_to_load, loading_screen_fade_in_time, loading_screen_fade_out_time)