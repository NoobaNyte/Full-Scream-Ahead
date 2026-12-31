class_name StopConfig
extends Resource

@export_group("Biome & Progression")
@export var biome: StopGenerator.Biome = StopGenerator.Biome.DESERT
@export var display_name: String = "Stop"

@export_group("Stop Length Range")
@export var min_length: float = 750.0
@export var max_length: float = 1100.0

@export_group("Terrain Jitter Ranges")
@export var min_ground_jitter_height: float = 0.8
@export var max_ground_jitter_height: float = 1.8
@export var min_ground_jitter_xz: float = 1.8
@export var max_ground_jitter_xz: float = 3.2
@export var min_cliff_jitter_height: float = 4.0
@export var max_cliff_jitter_height: float = 7.5
@export var min_cliff_jitter_x: float = 3.5
@export var max_cliff_jitter_x: float = 6.5

@export_group("Event Rules")
@export var min_events: int = 1
@export var max_events: int = 3
@export_range(0.0, 1.0, 0.05) var extra_event_chance: float = 0.65
@export var event_pool: Array[EventConfig] = []

@export_group("Track Curve Ranges")
@export var curve_layers: int = 3
@export var min_curve_amplitude: float = 12.0
@export var max_curve_amplitude: float = 34.0
@export var curve_frequency_min: float = 0.006
@export var curve_frequency_max: float = 0.016

@export_group("Track Hill Ranges")
@export var hill_layers: int = 4
@export var min_hill_amplitude: float = 3.0
@export var max_hill_amplitude: float = 11.0
@export var hill_frequency_min: float = 0.012
@export var hill_frequency_max: float = 0.042