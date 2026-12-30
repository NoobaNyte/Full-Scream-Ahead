class_name TrackProfile
extends Node
## Generates deterministic, multi-layered random curves and hills per stop seed.

@export_group("Random Curves")
@export var curve_layers: int = 3
@export var min_curve_amplitude: float = 12.0
@export var max_curve_amplitude: float = 34.0
@export var curve_frequency_min: float = 0.006
@export var curve_frequency_max: float = 0.016

@export_group("Random Hills")
@export var hill_layers: int = 4
@export var min_hill_amplitude: float = 3.0
@export var max_hill_amplitude: float = 11.0
@export var hill_frequency_min: float = 0.012
@export var hill_frequency_max: float = 0.042

var _curve_amps: Array[float] = []
var _curve_freqs: Array[float] = []
var _curve_phases: Array[float] = []

var _hill_amps: Array[float] = []
var _hill_freqs: Array[float] = []
var _hill_phases: Array[float] = []
var _cached_seed: int = -1


func prepare_seed(stop_seed: int) -> void:
	if _cached_seed == stop_seed and not _curve_amps.is_empty():
		return
	_cached_seed = stop_seed

	var rng := RandomNumberGenerator.new()
	rng.seed = stop_seed * 7919 + 13

	_curve_amps.clear()
	_curve_freqs.clear()
	_curve_phases.clear()
	var total_curve_amp := rng.randf_range(min_curve_amplitude, max_curve_amplitude)
	for i in range(maxi(1, curve_layers)):
		# Taper higher frequencies so curves stay sweeping and never turn into sharp hairpins
		var weight := 1.0 / float(i + 1)
		var sign_dir := 1.0 if rng.randf() < 0.5 else -1.0
		_curve_amps.append((total_curve_amp * weight / float(curve_layers)) * sign_dir)
		_curve_freqs.append(rng.randf_range(curve_frequency_min, curve_frequency_max) * (1.0 + i * 0.45))
		_curve_phases.append(rng.randf_range(0.0, TAU))

	_hill_amps.clear()
	_hill_freqs.clear()
	_hill_phases.clear()
	var total_hill_amp := rng.randf_range(min_hill_amplitude, max_hill_amplitude)
	for i in range(maxi(1, hill_layers)):
		var weight := 1.0 / pow(float(i + 1), 0.75)
		_hill_amps.append((total_hill_amp * weight) / float(maxi(1, hill_layers - 1)))
		_hill_freqs.append(rng.randf_range(hill_frequency_min, hill_frequency_max) * (1.0 + i * 0.5))
		_hill_phases.append(rng.randf_range(0.0, TAU))


func sample_x(z: float, stop_length: float, station_flat_zone_length: float, stop_seed: int) -> float:
	if z >= 0.0 or z <= -stop_length:
		return 0.0
	prepare_seed(stop_seed)

	var d_start := absf(z)
	var d_end := absf(stop_length - d_start)
	var blend := minf(
		smoothstep(station_flat_zone_length * 0.5, station_flat_zone_length, d_start),
		smoothstep(station_flat_zone_length * 0.5, station_flat_zone_length, d_end)
	)
	var sum := 0.0
	for i in range(_curve_amps.size()):
		sum += sin(z * _curve_freqs[i] + _curve_phases[i]) * _curve_amps[i]
	return sum * blend


func sample_height(z: float, stop_length: float, station_flat_zone_length: float, stop_seed: int) -> float:
	prepare_seed(stop_seed)

	var d_start := absf(z)
	var d_end := absf(absf(z) - stop_length)
	var blend := minf(
		smoothstep(station_flat_zone_length * 0.5, station_flat_zone_length, d_start),
		smoothstep(station_flat_zone_length * 0.5, station_flat_zone_length, d_end)
	)
	var sum := 0.0
	for i in range(_hill_amps.size()):
		sum += (sin(z * _hill_freqs[i] + _hill_phases[i]) * 0.5 + 0.5) * _hill_amps[i]
	return lerpf(sum * 0.08, sum, blend)