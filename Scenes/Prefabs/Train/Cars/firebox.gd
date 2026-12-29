extends Area3D
## Child of the engine car. Drop or throw a passenger in for fuel.
 
@export var fuel_per_passenger := 30.0
 
func _ready() -> void:
	body_entered.connect(_on_body_entered)
 
func _on_body_entered(body: Node3D) -> void:
	if not body is Passenger or body.is_queued_for_deletion():
		return
	var consist: Consist = (get_parent() as TrainCar).consist
	consist.fuel = minf(consist.fuel + fuel_per_passenger, 100.0)
	body.queue_free()
	for p: Passenger in get_tree().get_nodes_in_group("passengers"):
		if p != body and p.global_position.distance_to(global_position) < 10.0:
			p.upset(20.0, "scared")
 
