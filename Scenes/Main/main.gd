extends Node3D
class_name Main

@onready var loading_screen: Control = $GlobalUI/LoadingScreen
@onready var level_container: Node3D = $LevelContainer

@export_group("Scene Paths")
@export_file("*.tscn") var main_menu_scene: String = ""
@export_file("*.tscn") var game_level_scene: String = ""

## Dev Settings
@export_group("Dev Settings")
## Will ignore the main menu when play testing and go straight to the game level
@export var start_on_game_level: bool = false

var _current_level: Node = null
var _is_swapping: bool = false


func _ready() -> void:
	# Register this Main instance on Global so Global.load_next_level() can drive it
	if Global != null:
		Global.main = self

	loading_screen.fade_out(loading_screen, 0.0)

	# Clear any leftover editor preview children inside LevelContainer on boot
	for child in level_container.get_children():
		child.queue_free()

	if start_on_game_level:
		load_level(game_level_scene, 0.0, 0.0)
	else:
		load_level(main_menu_scene, 0.0, 0.0)


## Called by Global.load_next_level(scene_path, fade_in_time, fade_out_time)
func load_level(scene_path: String, fade_in_time: float = 0.5, fade_out_time: float = 0.5) -> void:
	if _is_swapping:
		return
	if scene_path.is_empty():
		push_warning("Main.load_level: scene_path is empty.")
		return

	_is_swapping = true

	# 1. Fade in the loading screen
	if fade_in_time > 0.0:
		await loading_screen.fade_in(loading_screen, fade_in_time)
	else:
		loading_screen.fade_in(loading_screen, 0.0)

	await get_tree().process_frame

	# 2. Free the previous level completely (releases WebGL memory & old state)
	for child in level_container.get_children():
		child.queue_free()
	_current_level = null

	# Wait 1 frame so freed nodes finish exiting the tree before instantiating the next
	await get_tree().process_frame

	# 3. Load and instantiate the new level into LevelContainer
	var packed := ResourceLoader.load(scene_path) as PackedScene
	if packed == null:
		push_error("Main.load_level: Failed to load PackedScene at '%s'" % scene_path)
		_is_swapping = false
		return

	var next_level := packed.instantiate()
	level_container.add_child(next_level)
	_current_level = next_level

	if next_level is MainMenu and next_level.has_signal("start_game_requested"):
		next_level.start_game_requested.connect(_on_start_game_requested)

	# Exception: when loading GameLevel, hold the loading screen until generation finishes
	if next_level.has_signal("generation_completed"):
		if not next_level.get("is_generation_complete"):
			await next_level.generation_completed
	else:
		await get_tree().process_frame

	if fade_out_time > 0.0:
		await loading_screen.fade_out(loading_screen, fade_out_time)
	else:
		loading_screen.fade_out(loading_screen, 0.0)

	_is_swapping = false


func _on_start_game_requested() -> void:
	Global.load_next_level(game_level_scene, 0.5, 0.5)
