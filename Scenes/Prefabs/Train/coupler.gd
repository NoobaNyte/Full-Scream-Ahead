extends Area3D
## Child of a TrainCar. Splits the train at whichever end this is on.

func interact() -> void:
	var car := get_parent() as TrainCar
	var cars := car.consist.cars
	var i := cars.find(car)
	if car.to_local(global_position).z < 0.0:
		i -= 1   # front coupler: cut behind the car ahead
	if i >= 0:
		car.consist.cut_after(cars[i])
