class_name MainMenu
extends Node3D # Change to Control if your MainMenu root is a Control node

## Emitted when the player enters the game (either singleplayer or multiplayer).
signal start_game_requested

enum MenuState {
	MAIN_MENU,
	LOBBY_MENU,
}

@export_group("Main Menu")
@export var main_menu: BaseUIElement
@export var singleplayer_button: Button # Was start_game_button — goes straight into the game
@export var host_lobby_button: Button # Creates a Firebase WebRTC lobby & transitions to Lobby Menu
@export var join_code_input: LineEdit # LineEdit where players type the 4-letter code
@export var join_lobby_button: Button # Joins an existing lobby code
@export var status_label: Label # Optional feedback label (e.g. "Lobby not found")
@export var menu_camera: Camera3D
@export var main_menu_camera_point: Marker3D

@export_group("Lobby Menu")
@export var lobby_menu: BaseUIElement
@export var lobby_code_label: Label # Displays the generated code to share with friends
@export var lobby_menu_back_button: Button
@export var host_start_game_button: Button # Only visible to the host; starts game for everyone

@export_group("UI Transition")
@export var ui_fade_duration: float = 0.35

@export_group("Managers")
@export var player_point_manager: PlayerPointManager

var current_state: MenuState = MenuState.MAIN_MENU
var _is_transitioning: bool = false
var _is_starting_game: bool = false


func _ready() -> void:
	if singleplayer_button != null:
		singleplayer_button.pressed.connect(_on_singleplayer_button_pressed)
	if host_lobby_button != null:
		host_lobby_button.pressed.connect(_on_host_lobby_button_pressed)
	if join_lobby_button != null:
		join_lobby_button.pressed.connect(_on_join_lobby_button_pressed)
	if join_code_input != null:
		join_code_input.text_submitted.connect(_on_join_code_submitted)
	if lobby_menu_back_button != null:
		lobby_menu_back_button.pressed.connect(_on_lobby_back_button_pressed)
	if host_start_game_button != null:
		host_start_game_button.pressed.connect(_on_host_start_game_button_pressed)

	# Connect LobbyManager signals
	LobbyManager.lobby_created.connect(_on_lobby_created)
	LobbyManager.lobby_joined.connect(_on_lobby_joined)
	LobbyManager.lobby_error.connect(_on_lobby_error)
	LobbyManager.player_count_changed.connect(_on_player_count_changed)
	LobbyManager.host_disconnected.connect(_on_host_disconnected)

	# Position camera statically at the main menu point immediately on startup
	if menu_camera != null and main_menu_camera_point != null:
		menu_camera.global_transform = main_menu_camera_point.global_transform

	current_state = MenuState.MAIN_MENU

	# Ensure initial UI visibility matches the starting state
	if main_menu != null:
		main_menu.show()
		main_menu.fade_in(main_menu, 0)
	if lobby_menu != null:
		lobby_menu.fade_out(lobby_menu, 0)


# --- MAIN MENU BUTTONS ---

func _on_singleplayer_button_pressed() -> void:
	if _is_transitioning or _is_starting_game or current_state != MenuState.MAIN_MENU:
		return

	_is_starting_game = true
	LobbyManager.leave_lobby() # Guarantee no stray multiplayer peer/server is active
	start_game_requested.emit()


func _on_host_lobby_button_pressed() -> void:
	if _is_transitioning or _is_starting_game or current_state == MenuState.LOBBY_MENU:
		return

	if status_label != null:
		status_label.text = "Creating lobby..."

	LobbyManager.host_lobby()


func _on_join_lobby_button_pressed() -> void:
	if _is_transitioning or _is_starting_game or current_state == MenuState.LOBBY_MENU:
		return
	if join_code_input == null:
		return

	_attempt_join(join_code_input.text)


func _on_join_code_submitted(text: String) -> void:
	if _is_transitioning or _is_starting_game or current_state == MenuState.LOBBY_MENU:
		return

	_attempt_join(text)


func _attempt_join(code: String) -> void:
	if status_label != null:
		status_label.text = "Joining %s..." % code.strip_edges().to_upper()

	LobbyManager.join_lobby(code)


# --- LOBBY CALLBACKS ---

func _on_lobby_created(code: String) -> void:
	if lobby_code_label != null:
		lobby_code_label.text = code
	if host_start_game_button != null:
		host_start_game_button.visible = true
	if status_label != null:
		status_label.text = ""

	_sync_lobby_players()
	_switch_ui(MenuState.LOBBY_MENU, main_menu, lobby_menu)


func _on_lobby_joined(code: String) -> void:
	if lobby_code_label != null:
		lobby_code_label.text = code
	if host_start_game_button != null:
		host_start_game_button.visible = false
	if status_label != null:
		status_label.text = ""

	_sync_lobby_players()
	_switch_ui(MenuState.LOBBY_MENU, main_menu, lobby_menu)


func _on_host_disconnected(reason: String) -> void:
	if player_point_manager != null:
		player_point_manager.clear_players()

	if status_label != null:
		status_label.text = reason

	if current_state != MenuState.MAIN_MENU:
		_switch_ui(MenuState.MAIN_MENU, lobby_menu, main_menu)


func _on_player_count_changed(_count: int) -> void:
	_sync_lobby_players()


func _sync_lobby_players() -> void:
	if player_point_manager != null:
		player_point_manager.sync_players(LobbyManager.connected_peers)


func _on_lobby_error(message: String) -> void:
	if status_label != null:
		status_label.text = message


# --- LOBBY MENU BUTTONS ---

func _on_lobby_back_button_pressed() -> void:
	if _is_transitioning or _is_starting_game or current_state == MenuState.MAIN_MENU:
		return

	if player_point_manager != null:
		player_point_manager.clear_players()

	LobbyManager.leave_lobby()
	_switch_ui(MenuState.MAIN_MENU, lobby_menu, main_menu)


func _on_host_start_game_button_pressed() -> void:
	if _is_transitioning or _is_starting_game or current_state != MenuState.LOBBY_MENU:
		return
	if not LobbyManager.is_host:
		return

	# Tell all connected clients AND ourselves (call_local) to start the game
	_rpc_start_multiplayer_game.rpc()


@rpc("authority", "call_local", "reliable")
func _rpc_start_multiplayer_game() -> void:
	if _is_starting_game:
		return

	_is_starting_game = true
	start_game_requested.emit()


# --- TRANSITIONS ---

func _switch_ui(
	target_state: MenuState,
	from_ui: BaseUIElement,
	to_ui: BaseUIElement
) -> void:
	_is_transitioning = true

	if from_ui != null:
		await from_ui.fade_out(from_ui, ui_fade_duration)

	if to_ui != null:
		await to_ui.fade_in(to_ui, ui_fade_duration)

	current_state = target_state
	_is_transitioning = false
