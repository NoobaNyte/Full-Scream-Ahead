class_name FoliageConfig
extends Resource

@export var display_name: String = "Foliage"
@export var scene: PackedScene
@export var allowed_biomes: Array[StopGenerator.Biome] = [
	StopGenerator.Biome.DESERT,
	StopGenerator.Biome.PLAINS,
	StopGenerator.Biome.SNOW,
]

@export_group("Spawn Count & Spacing")
@export var min_count: int = 20
@export var max_count: int = 45
@export var min_distance_between: float = 8.0
@export var max_distance_between: float = 28.0 # Soft cap used for spacing checks/fallback
@export var allow_overlap_with_other_foliage: bool = false

@export_group("Distance From Tracks")
@export var min_dist_from_tracks: float = 12.0
@export var max_dist_from_tracks: float = 220.0

@export_group("Transform")
@export var min_scale: float = 0.85
@export var max_scale: float = 1.25
@export var y_offset: float = 0.0 # Negative sinks slightly into the ground
@export var random_y_rotation: bool = true