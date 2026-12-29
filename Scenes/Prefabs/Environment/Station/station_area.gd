extends Area3D
## The end stop. Pays out once the engine stops inside it.
 
signal paid(total: int)
 
var _done := false
 
func _physics_process(_delta: float) -> void:
	if _done:
		return
	for body in get_overlapping_bodies():
		if body is TrainCar and body.is_engine and absf(body.consist.speed) < 0.1:
			_done = true
			var total := 0
			for p: Passenger in get_tree().get_nodes_in_group("passengers"):
				if p.is_aboard():
					total += p.fare()
			paid.emit(total)
			print("Fares earned: ", total)
 
