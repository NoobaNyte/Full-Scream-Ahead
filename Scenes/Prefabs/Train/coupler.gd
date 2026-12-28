extends Area3D
## Child of a TrainCar, at its rear. Call interact() from your player.
 
func interact() -> void:
	var car := get_parent() as TrainCar
	car.consist.cut_after(car)
