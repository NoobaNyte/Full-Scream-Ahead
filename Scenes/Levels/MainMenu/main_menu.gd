class_name MainMenu
extends Node3D # Change to Control if your MainMenu root is a Control node

## Emitted when the player clicks the button to enter the game level.
signal start_game_requested

## Assign your Start Button in the Inspector, or adjust the node path below
@export var start_game_button: Button


func _ready() -> void:
	if start_game_button != null:
		start_game_button.pressed.connect(_on_start_button_pressed)


func _on_start_button_pressed() -> void:
	start_game_requested.emit()