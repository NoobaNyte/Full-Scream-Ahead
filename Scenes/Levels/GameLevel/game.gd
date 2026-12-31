extends Node
## Runs one game: travel, arrive, get paid, pay debt, restock, depart.

signal departed(leg: int)   # hook world generation or a map to this
signal ended(message: String)

@export var consist: Consist
@export var passenger_scene: PackedScene
@export var car_scene: PackedScene
@export var total_legs := 5
@export var leg_time := 120.0
@export var first_payment := 30
@export var payment_increase := 15
@export var car_price := 50
@export var fuel_price := 20

var leg := 0
var money := 0
var time_left := 0.0
var travelling := false
var over := false
var _stranded := 0.0

func _ready() -> void:
	add_to_group("game")
	if consist:
		set_consist(consist)

func set_consist(new_consist: Consist) -> void:
	consist = new_consist
	if not consist.derailed.is_connected(_on_derailed):
		consist.derailed.connect(_on_derailed)

func _on_derailed() -> void:
	finish("You derailed!")
	
	
func payment_due() -> int:
	return first_payment + payment_increase * maxi(leg - 1, 0)

func _process(delta: float) -> void:
	if over or not travelling or consist == null:
		return
	time_left = maxf(time_left - delta, 0.0)
	var stuck := consist.fuel <= 0.0 and absf(consist.speed) < 0.1 and _aboard().is_empty()
	_stranded = _stranded + delta if stuck else 0.0
	if _stranded > 5.0:
		finish("Out of fuel and out of passengers.")

func depart() -> void:
	if over or travelling:
		return
	leg += 1
	time_left = leg_time
	travelling = true
	departed.emit(leg)

func arrive(station: Node3D) -> void:
	if over or not travelling:
		return
	travelling = false
	var late := time_left <= 0.0
	for p: Passenger in _aboard():
		var stops: int = p.get_meta("stops_left", 1) - 1
		p.set_meta("stops_left", stops)
		if stops <= 0:
			var trip: int = p.get_meta("trip", 1)
			money += p.fare() * trip / (2 if late else 1)
			p.queue_free()
	if money < payment_due():
		finish("You couldn't pay the $%d debt payment." % payment_due())
		return
	money -= payment_due()
	if leg >= total_legs:
		finish("You made it!")
		return
	spawn_passengers(station)

func spawn_passengers(station: Node3D) -> void:
	for marker in station.find_children("*", "Marker3D"):
		var p: Passenger = passenger_scene.instantiate()
		get_tree().current_scene.add_child(p)
		p.global_position = marker.global_position
		var trip := randi_range(1, 2)
		p.set_meta("trip", trip)
		p.set_meta("stops_left", trip)

func buy_car() -> void:
	if money >= car_price and not travelling and consist.add_car(car_scene):
		money -= car_price

func buy_fuel() -> void:
	if money >= fuel_price and not travelling and consist.fuel < 100.0:
		money -= fuel_price
		consist.fuel = minf(consist.fuel + 40.0, 100.0)

func finish(message: String) -> void:
	if over:
		return
	over = true
	consist.throttle = 0.0
	ended.emit(message)

func _aboard() -> Array:
	return get_tree().get_nodes_in_group("passengers").filter(
		func(p: Passenger): return not p.is_queued_for_deletion() and p.is_aboard())
