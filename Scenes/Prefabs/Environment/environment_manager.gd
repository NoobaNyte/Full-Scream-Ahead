extends Node3D

#assumes world is moving so probably worthless start.

@export var chunks: Array[PackedScene]
const LENGTH := 40.0 #length of a chunk
var speed := 12.0 #speed train is moving.
var rng := RandomNumberGenerator.new()
var live: Array[Node3D] = [] #currently spawned terrain chunks

func _ready():
	rng.seed = 1234  # the host should send this
	for i in 8:
		_spawn((1 - i) * LENGTH)

func _spawn(z: float):
	var c: Node3D = chunks[rng.randi() % chunks.size()].instantiate()
	c.position.z = z
	add_child(c)
	live.append(c)

func _process(delta):
	for c in live:
		c.position.z += speed * delta
	if live[0].position.z > LENGTH * 2:
		live.pop_front().queue_free()
		_spawn(live.back().position.z - LENGTH)
