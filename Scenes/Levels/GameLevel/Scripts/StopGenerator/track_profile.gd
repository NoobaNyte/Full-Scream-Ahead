class_name TrackProfile
extends Node
## Generates deterministic, multi-layered random curves and hills per stop seed.
## All ranges are pushed in from StopConfig via StopGenerator.apply_stop_config().

var curve_layers: int = 3
var min_curve_amplitude: float = 12.0
var max_curve_amplitude: float = 34.0
var curve_frequency_min: float = 0.006
var curve_frequency_max: float = 0.016

var hill_layers: int = 4
var min_hill_amplitude: float = 3.0
var max_hill_amplitude: float = 11.0
var hill_frequency_min: float = 0.012
var hill_frequency_max: float = 0.042

var _curve_amps: Array[float] = []
var _curve_freqs: Array[float] = []
var _curve_phases: Array[float] = []

var _hill_amps: Array[float] = []
var _hill_freqs: Array[float] = []
var _hill_phases: Array[float] = []
var _cached_seed: int = -1


func apply_config(config: StopConfig) -> void:
	if config == null:
		return
	curve_layers = config.curve_layers
	min_curve_amplitude = config.min_curve_amplitude
	max_curve_amplitude = config.max_curve_amplitude
	curve_frequency_min = config.curve_frequency_min
	curve_frequency_max = config.curve_frequency_max

	hill_layers = config.hill_layers
	min_hill_amplitude = config.min_hill_amplitude
	max_hill_amplitude = config.max_hill_amplitude
	hill_frequency_min = config.hill_frequency_min
	hill_frequency_max = config.hill_frequency_max
	# Force re-roll on next sample if seed is reused across config tweaks
	_cached_seed = -1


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
	# Hard dead-straight zone for the entire start station (z >= -station_flat_zone_length)
	# and end station (z <= -stop_length + station_flat_zone_length)
	var start_straight_z := -station_flat_zone_length
	var end_straight_z := -stop_length + station_flat_zone_length
	if z >= start_straight_z or z <= end_straight_z:
		return 0.0
	prepare_seed(stop_seed)

	var d_start := absf(z - start_straight_z)
	var d_end := absf(z - end_straight_z)
	var blend_len := maxf(25.0, station_flat_zone_length * 0.5)
	var blend := minf(
		smoothstep(0.0, blend_len, d_start),
		smoothstep(0.0, blend_len, d_end)
	)
	var sum := 0.0
	for i in range(_curve_amps.size()):
		sum += sin(z * _curve_freqs[i] + _curve_phases[i]) * _curve_amps[i]
	return sum * blend


func sample_height(z: float, stop_length: float, station_flat_zone_length: float, stop_seed: int) -> float:
	prepare_seed(stop_seed)

	# Hard dead-flat zone across the full station_flat_zone_length at both start and end.
	# End station stays flat at whatever elevation the hills naturally reached.
	var start_flat_z := -station_flat_zone_length
	var end_flat_z := -stop_length + station_flat_zone_length
	var z_clamped := clampf(z, end_flat_z, start_flat_z)

	var sum := 0.0
	for i in range(_hill_amps.size()):
		sum += (sin(z_clamped * _hill_freqs[i] + _hill_phases[i]) * 0.5 + 0.5) * _hill_amps[i]
	return sum