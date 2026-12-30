extends Node3D
## A dial facing +Z. The needle sweeps clockwise from lower left to lower right.

enum Stat { SPEED, WEIGHT, FUEL }

@export var stat := Stat.SPEED

@export var weight_max := 800.0   # heaviest train you expect

var min_value := 0.0
var max_value := 30.0             # speed range

@export var radius := 0.5
@export var sweep_degrees := 240.0

@onready var needle: Node3D = $Needle
var _shown := 0.0

func _ready() -> void:
	match stat:
		Stat.WEIGHT:
			min_value = 100.0
			max_value = weight_max
		Stat.FUEL:
			max_value = 100.0
	for i in 5:
		var mark := Label3D.new()
		mark.text = str(roundi(max_value * i / 4.0))
		mark.pixel_size = radius / 250.0
		var a := _angle(i / 4.0)
		mark.position = Vector3(-sin(a), cos(a), 0) * radius * 0.7 + Vector3(0, 0, 0.02)
		add_child(mark)

func _process(delta: float) -> void:
	var node := get_parent()
	while node and not node is TrainCar:
		node = node.get_parent()
	if not node or not node.consist:
		return
	var c: Consist = node.consist
	var value: float
	match stat:
		Stat.SPEED: value = absf(c.speed)
		Stat.WEIGHT: value = c.total_mass()
		Stat.FUEL: value = c.fuel
	_shown = lerpf(_shown, value, 1.0 - exp(-8.0 * delta))   # smooth needle
	needle.rotation.z = _angle(clampf(_shown / max_value, 0.0, 1.0))

func _angle(t: float) -> float:
	return deg_to_rad(sweep_degrees) * (0.5 - t)
