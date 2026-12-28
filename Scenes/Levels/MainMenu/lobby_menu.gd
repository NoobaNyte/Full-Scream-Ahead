extends BaseUIElement

@export var copy_lobby_code_button: Button
@export var copy_lobby_code_button_label: Label
@export var lobby_code_label: Label
@export var copied_message: String = "Copied to clipboard!"
@export var copied_display_duration: float = 5.0

var _original_button_label_text: String = ""
var _is_showing_copied: bool = false
var _copy_version: int = 0


func _ready() -> void:
	if copy_lobby_code_button != null:
		copy_lobby_code_button.pressed.connect(_on_copy_lobby_code_button_pressed)


func _on_copy_lobby_code_button_pressed() -> void:
	if lobby_code_label == null:
		return

	# Copy the lobby code label text to the device clipboard
	DisplayServer.clipboard_set(lobby_code_label.text)

	if copy_lobby_code_button_label == null:
		return

	# Save original button text only if we aren't already showing the copied message
	if not _is_showing_copied:
		_original_button_label_text = copy_lobby_code_button_label.text

	_is_showing_copied = true
	copy_lobby_code_button_label.text = copied_message

	# Bump version so spam-clicking resets the 5-second timer cleanly
	_copy_version += 1
	var this_version: int = _copy_version

	await get_tree().create_timer(copied_display_duration).timeout

	if this_version == _copy_version and copy_lobby_code_button_label != null:
		copy_lobby_code_button_label.text = _original_button_label_text
		_is_showing_copied = false