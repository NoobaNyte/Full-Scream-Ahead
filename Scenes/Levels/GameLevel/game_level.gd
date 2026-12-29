class_name GameLevel
extends Node3D

@export var stop_generator: StopGenerator
@export var override_seed: int = -1 # Leave -1 for random singleplayer seed
@export var override_biome: int = -1 # -1 random, 0 desert, 1 plains, 2 snow


func _ready() -> void:
	var stop_seed: int = override_seed
	if stop_seed < 0:
		randomize()
		stop_seed = randi_range(1, 999999)

	var biome: StopGenerator.Biome
	if override_biome >= 0 and override_biome <= 2:
		biome = override_biome as StopGenerator.Biome
	else:
		biome = (randi() % 3) as StopGenerator.Biome

	start_stop(stop_seed, biome)


func start_stop(stop_seed: int, biome: StopGenerator.Biome) -> void:
	if stop_generator == null:
		push_warning("GameLevel: stop_generator is not assigned.")
		return

	stop_generator.generate_stop(stop_seed, biome)
	print("Generated stop | seed=%d | biome=%s" % [stop_seed, StopGenerator.Biome.keys()[biome]])