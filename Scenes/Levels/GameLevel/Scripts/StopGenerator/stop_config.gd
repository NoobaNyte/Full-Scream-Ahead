class_name StopConfig
extends Resource

@export var display_name: String = "Stop Tier"
@export_range(1, 8, 1) var min_stop_count: int = 1
@export_range(1, 8, 1) var max_stop_count: int = 1
@export var time_limit_seconds: float = 90.0
@export var allowed_biomes: Array[StopGenerator.Biome] = [
	StopGenerator.Biome.DESERT,
	StopGenerator.Biome.PLAINS,
	StopGenerator.Biome.SNOW,
]