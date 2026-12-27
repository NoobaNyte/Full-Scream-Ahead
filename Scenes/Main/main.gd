extends Node3D
class_name Main

@onready var loading_screen: Control = $GlobalUI/LoadingScreen
@onready var main_menu: MainMenu = $MainMenu
@onready var game_level: GameLevel = $GameLevel

## Dev Settings
@export_group("Dev Settings")
## Will ignore the main menu when play testing and go straight to the game level
@export var start_on_game_level: bool = false

var _current_level: Node = null
var _is_swapping: bool = false


func _ready() -> void:
	# Connect signals from the menu (and optionally the game level for returning to menu)
	main_menu.start_game_requested.connect(_on_start_game_requested)
	loading_screen.fade_out(loading_screen, 0)
	
	# Ensure both start completely inactive before picking one
	_set_level_active(main_menu, false)
	_set_level_active(game_level, false)

	if start_on_game_level:
		# Singleplayer dev test: go straight to game level without menu
		_current_level = game_level
		_set_level_active(game_level, true)
	else:
		_current_level = main_menu
		_set_level_active(main_menu, true)


## Swaps the currently active level to target_level using the loading screen.
func swap_active_level(target_level: Node) -> void:
	if _is_swapping or _current_level == target_level:
		return
	_is_swapping = true

	# 1. Fade in the loading screen
	# If your fade_in returns a Tween or is a coroutine, await it so the swap happens behind the screen
	await loading_screen.fade_in(loading_screen, 1)

	# 2. Activate the next level first, then deactivate the current level
	_set_level_active(target_level, true)
	
	if _current_level != null:
		_set_level_active(_current_level, false)
		
	_current_level = target_level

	# Optional: wait 1 frame to let _ready/physics/rendering settle before fading out
	await get_tree().process_frame

	# 3. Fade out the loading screen (adjust if your fade_out signature differs)
	await loading_screen.fade_out(loading_screen, 1)
	
	_is_swapping = false


## Helper to cleanly enable/disable visibility and processing for a node and its CanvasLayers.
func _set_level_active(level: Node, active: bool) -> void:
	if level == null:
		return
	
	level.visible = active
	level.process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
	
	# CanvasLayers ignore parent Node3D visibility, so toggle them explicitly
	for child in level.find_children("*", "CanvasLayer", true, false):
		child.visible = active


func _on_start_game_requested() -> void:
	swap_active_level(game_level)