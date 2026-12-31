class_name StopGenerator
extends Node3D

enum Biome {DESERT, PLAINS, SNOW}

const BIOME_PALETTES := {
	Biome.DESERT: {"ground": Color(0.88, 0.72, 0.45), "cliff": Color(0.68, 0.36, 0.22), "fog": Color(0.95, 0.78, 0.62)},
	Biome.PLAINS: {"ground": Color(0.42, 0.68, 0.32), "cliff": Color(0.45, 0.42, 0.38), "fog": Color(0.75, 0.86, 0.92)},
	Biome.SNOW: {"ground": Color(0.92, 0.95, 0.98), "cliff": Color(0.55, 0.62, 0.72), "fog": Color(0.85, 0.90, 0.96)},
}

@export_group("Builders (child Nodes)")
@export var terrain_builder: TerrainBuilder
@export var track_builder: TrackBuilder
@export var fork_builder: ForkBuilder
@export var grass_builder: GrassBuilder
@export var station_placer: StationPlacer
@export var fog_wall_ctrl: FogWallController
@export var collision_helper: CollisionHelper
@export var track_profile: TrackProfile
@export var event_planner: EventPlanner
@export var foliage_builder: FoliageBuilder

@export_group("Fork Timing")
@export_range(0.15, 0.7, 0.01) var fork_t_min: float = 0.30
@export_range(0.15, 0.7, 0.01) var fork_t_max: float = 0.50

@export_group("Shared Dimensions")
@export var z_steps: int = 150 # Increase for more ground faces along Z
@export var flat_half_width: float = 250.0
@export var rail_gauge: float = 2.5
@export var track_ground_clearance: float = 0.85
@export var station_flat_zone_length: float = 150.0
@export var reverse_margin_behind_start: float = 100.0
@export var fog_margin_past_station: float = 35.0

# Runtime state (stop_length is driven by StopConfig via apply_stop_config)
var stop_length: float = 800.0
var current_seed: int = 0
var current_biome: Biome = Biome.DESERT
var prev_biome: Biome = Biome.DESERT
var left_next_biome: Biome = Biome.DESERT
var right_next_biome: Biome = Biome.DESERT
var has_fork: bool = false
var current_fork_t: float = 0.5

## Pass-through getters so GameLevel stays clean
var track_path: Path3D:
	get: return track_builder.track_path if track_builder != null else null
var secondary_track_path: Path3D:
	get: return fork_builder.secondary_track_path if fork_builder != null else null
var current_station: Station:
	get: return station_placer.current_station if station_placer != null else null
var destination_station: Station:
	get: return station_placer.destination_station if station_placer != null else null


func generate_stop(stop_seed: int, biome: Biome) -> void:
	current_seed = stop_seed
	current_biome = biome
	if terrain_builder != null:
		terrain_builder.build(self, stop_seed, biome)
	if track_builder != null:
		track_builder.build(self, stop_seed)
	if grass_builder != null:
		grass_builder.build(self, stop_seed, biome)
	if foliage_builder != null:
		foliage_builder.build(self, stop_seed, biome)


func build_physical_fork(stop_seed: int, _fork_t: float, enabled: bool) -> void:
	has_fork = enabled
	if enabled:
		var rng := RandomNumberGenerator.new()
		rng.seed = stop_seed * 3571 + 99
		current_fork_t = rng.randf_range(fork_t_min, fork_t_max)
	else:
		current_fork_t = 0.5

	if fork_builder != null:
		fork_builder.prepare_seed(stop_seed)
		fork_builder.build(self, stop_seed, current_fork_t, enabled)


func clear_stations() -> void:
	if station_placer != null:
		station_placer.clear_stations()


func spawn_station_at_distance(dist: float, node_id: int, is_start: bool, is_final: bool, path_override: Path3D = null) -> Station:
	if station_placer == null:
		return null
	var p := path_override if path_override != null else track_path
	return station_placer.spawn_at_distance(p, dist, node_id, is_start, is_final)


func position_fog_wall(z_pos: float, stop_seed: int, biome: Biome) -> void:
	if fog_wall_ctrl != null:
		fog_wall_ctrl.position_wall(self, z_pos, stop_seed, biome)


func animate_fog_wall_to(target_z: float, duration: float = 1.0) -> void:
	if fog_wall_ctrl != null:
		await fog_wall_ctrl.animate_to(target_z, duration)


func get_track_height(z: float, stop_seed: int) -> float:
	if track_profile != null:
		return track_profile.sample_height(z, stop_length, station_flat_zone_length, stop_seed)
	return 0.0


func get_track_x(z: float, stop_seed: int) -> float:
	if track_profile != null:
		return track_profile.sample_x(z, stop_length, station_flat_zone_length, stop_seed)
	return 0.0


func apply_stop_config(config: StopConfig, stop_seed: int) -> void:
	if config == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = stop_seed * 2749 + 5

	stop_length = rng.randf_range(config.min_length, config.max_length)
	if track_profile != null:
		track_profile.apply_config(config)
	if terrain_builder != null:
		terrain_builder.ground_jitter_height = rng.randf_range(config.min_ground_jitter_height, config.max_ground_jitter_height)
		terrain_builder.ground_jitter_xz = rng.randf_range(config.min_ground_jitter_xz, config.max_ground_jitter_xz)
		terrain_builder.cliff_jitter_height = rng.randf_range(config.min_cliff_jitter_height, config.max_cliff_jitter_height)
		terrain_builder.cliff_jitter_x = rng.randf_range(config.min_cliff_jitter_x, config.max_cliff_jitter_x)

	if event_planner != null:
		event_planner.roll_stop_events(self, config, stop_seed, config.biome)