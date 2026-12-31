extends Label
## Child of a CanvasLayer. Press R after the game ends to restart.

@export var game: Node

var _message := ""

func _ready() -> void:
	game.ended.connect(func(message: String): _message = message)

func _process(_delta: float) -> void:
	if game.over:
		text = _message + "\nPress R to restart"
		return
	text = "$%d   Debt due at next stop: $%d\n" % [game.money,
		game.first_payment + game.payment_increase * game.leg if not game.travelling
		else game.payment_due()]
	if game.travelling:
		text += "Leg %d/%d   Time %d" % [game.leg, game.total_legs, ceili(game.time_left)]
		if game.time_left <= 0.0:
			text += "  LATE: half fares"
	else:
		text += "At station: load up and drive on"

func _unhandled_key_input(event: InputEvent) -> void:
	if game.over and event.is_pressed() and event.physical_keycode == KEY_R:
		get_tree().reload_current_scene()
