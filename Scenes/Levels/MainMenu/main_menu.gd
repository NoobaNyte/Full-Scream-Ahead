class_name MainMenu
extends Node3D # Change to Control if your MainMenu root is a Control node

## Emitted when the player finishes transitioning or requests entering the game level.
signal start_game_requested

enum MenuState {
	MAIN_MENU,
	START_GAME_MENU,
}

## Assign your Start Button in the Inspector, or adjust the node path below
@export_group("Main Menu")
@export var main_menu: BaseUIElement
@export var start_game_button: Button
@export var menu_camera: Camera3D
@export var main_menu_camera_point: Marker3D

@export_group("Lobby Menu")
@export var lobby_menu: BaseUIElement
@export var lobby_menu_camera_point: Marker3D
@export var lobby_menu_back_button: Button
@export var lobby_menu_start_button: Button

@export_group("Camera Transition")
@export var transition_duration: float = 0.85
@export var ui_fade_duration: float = 0.35

var current_state: MenuState = MenuState.MAIN_MENU
var _is_transitioning: bool = false
var _is_starting_game: bool = false
var _camera_tween: Tween = null


func _ready() -> void:
	if start_game_button != null:
		start_game_button.pressed.connect(_on_start_button_pressed)
	if lobby_menu_back_button != null:
		lobby_menu_back_button.pressed.connect(_on_lobby_back_button_pressed)
	if lobby_menu_start_button != null:
		lobby_menu_start_button.pressed.connect(_on_lobby_start_button_pressed)

	# Snap camera to the main menu point immediately on startup
	if menu_camera != null and main_menu_camera_point != null:
		menu_camera.global_transform = main_menu_camera_point.global_transform
		current_state = MenuState.MAIN_MENU

	# Ensure initial UI visibility matches the starting state
	if main_menu != null:
		main_menu.fade_in(main_menu, 0)
	if lobby_menu != null:
		lobby_menu.fade_out(lobby_menu, 0)


func _on_start_button_pressed() -> void:
	# Spam-proof: ignore clicks while transitioning, starting game, or already in the lobby menu
	if _is_transitioning or _is_starting_game or current_state == MenuState.START_GAME_MENU:
		return

	_transition_to_point(lobby_menu_camera_point, MenuState.START_GAME_MENU, main_menu, lobby_menu)


func _on_lobby_back_button_pressed() -> void:
	# Spam-proof: ignore clicks while transitioning, starting game, or already on the main menu
	if _is_transitioning or _is_starting_game or current_state == MenuState.MAIN_MENU:
		return

	_transition_to_point(main_menu_camera_point, MenuState.MAIN_MENU, lobby_menu, main_menu)


func _on_lobby_start_button_pressed() -> void:
	# Spam-proof: ignore clicks while transitioning, already starting, or not in the lobby menu
	if _is_transitioning or _is_starting_game or current_state != MenuState.START_GAME_MENU:
		return

	_is_starting_game = true
	start_game_requested.emit()


func _transition_to_point(
	target_point: Marker3D,
	target_state: MenuState,
	from_ui: BaseUIElement,
	to_ui: BaseUIElement
) -> void:
	_is_transitioning = true

	# 1. Start fading out the current menu right away
	if from_ui != null:
		from_ui.fade_out(from_ui, ui_fade_duration)

	# 2. Smoothly move the camera
	if menu_camera != null and target_point != null:
		if _camera_tween != null and _camera_tween.is_valid():
			_camera_tween.kill()

		_camera_tween = create_tween()
		_camera_tween.set_trans(Tween.TRANS_CUBIC)
		_camera_tween.set_ease(Tween.EASE_IN_OUT)
		_camera_tween.tween_property(
			menu_camera,
			"global_transform",
			target_point.global_transform,
			transition_duration
		)
		await _camera_tween.finished

	# 3. Fade in the destination menu once the camera arrives
	if to_ui != null:
		await to_ui.fade_in(to_ui, ui_fade_duration)

	current_state = target_state
	_is_transitioning = false