extends Label3D
## Child of the engine car.
 
func _process(_delta: float) -> void:
	var car := get_parent() as TrainCar
	var c := car.consist
	if c:
		text = "Speed %.1f m/s\nWeight %d\nFuel %d" % [absf(c.speed), c.total_mass(), c.fuel]
 
