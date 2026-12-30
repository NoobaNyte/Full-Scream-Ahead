class_name ForkBuilder
extends Node

@export var min_branch_offset_x: float = 48.0
@export var max_branch_offset_x: float = 96.0
@export var fork_divider_cliff_height: float = 34.0
@export var fork_divider_cliff_width: float = 22.0
@export var fork_track_margin: float = 11.0
@export var secondary_track_path: Path3D
@export var secondary_track_mesh: MeshInstance3D
@export var secondary_ballast_mesh: MeshInstance3D
@export var secondary_ties_multimesh: MultiMeshInstance3D

var current_branch_offset_x: float = 68.0
var _cached_seed: int = -1


func prepare_seed(stop_seed: int) -> void:
	if _cached_seed == stop_seed:
		return
	_cached_seed = stop_seed
	var rng := RandomNumberGenerator.new()
	rng.seed = stop_seed * 4999 + 27
	current_branch_offset_x = rng.randf_range(min_branch_offset_x, max_branch_offset_x)


## Linear diagonal offset past split_z so the fork reads like a true Y
func get_fork_offset_x(gen: StopGenerator, z: float) -> float:
	if not gen.has_fork:
		return 0.0
	var split_z := -gen.stop_length * gen.current_fork_t
	if z >= split_z:
		return 0.0
	var end_straight_start := gen.stop_length - gen.station_flat_zone_length
	var ramp_len := maxf(1.0, end_straight_start - absf(split_z))
	var t := clampf(absf(z - split_z) / ramp_len, 0.0, 1.0)
	# Slight ease only at the very start/end so the middle stays straight & diagonal
	return smoothstep(0.0, 0.2, t) * t * current_branch_offset_x


func sample_divider_ridge(gen: StopGenerator, base_x: float, z_base: float) -> float:
	var branch_cx := get_fork_offset_x(gen, z_base)
	if branch_cx <= 0.0:
		return 0.0
	var safe_half_width := (branch_cx * 0.5) - fork_track_margin
	if safe_half_width <= 0.0:
		return 0.0
	var actual_half_width := minf(safe_half_width, fork_divider_cliff_width)
	var dist_to_mid := absf(base_x - branch_cx * 0.5)
	if dist_to_mid >= actual_half_width:
		return 0.0
	var height_ramp := smoothstep(0.0, fork_divider_cliff_width, safe_half_width)
	var edge_blend := 1.0 - (dist_to_mid / actual_half_width)
	return smoothstep(0.0, 1.0, edge_blend) * fork_divider_cliff_height * height_ramp


func build(gen: StopGenerator, stop_seed: int, fork_t: float, enabled: bool) -> void:
	if secondary_track_path == null:
		return
	if not enabled:
		secondary_track_path.curve = Curve3D.new()
		_clear_secondary(gen)
		return

	prepare_seed(stop_seed)
	var curve := Curve3D.new()
	var z_start := gen.reverse_margin_behind_start
	var z_end := - (gen.stop_length + gen.fog_margin_past_station)
	var total_span := z_start - z_end
	var split_z := -gen.stop_length * fork_t
	var steps := gen.z_steps + int(gen.reverse_margin_behind_start / 5.0) + int(gen.fog_margin_past_station / 5.0)

	for i in range(steps + 1):
		var z := z_start - (float(i) / float(steps)) * total_span
		var base_x := gen.get_track_x(z, stop_seed)
		var y := gen.get_track_height(z, stop_seed) + gen.track_ground_clearance
		curve.add_point(Vector3(base_x + get_fork_offset_x(gen, z), y, z))

	secondary_track_path.curve = curve
	var split_dist := gen.reverse_margin_behind_start + absf(split_z)
	if gen.track_builder != null:
		gen.track_builder.build_ballast(gen, curve, split_dist, secondary_ballast_mesh, "SecondaryBallastStaticBody", stop_seed + 8888)
		gen.track_builder.build_rails(gen, curve, split_dist, secondary_track_mesh, "SecondaryRailsStaticBody")
		gen.track_builder.build_ties(gen, curve, split_dist + 4.0, secondary_ties_multimesh)


func _clear_secondary(gen: StopGenerator) -> void:
	var ch: CollisionHelper = gen.get("collision_helper")
	if secondary_track_mesh != null:
		secondary_track_mesh.mesh = null
		if ch != null: ch.sync_trimesh(secondary_track_mesh, "SecondaryRailsStaticBody")
	if secondary_ballast_mesh != null:
		secondary_ballast_mesh.mesh = null
		if ch != null: ch.sync_trimesh(secondary_ballast_mesh, "SecondaryBallastStaticBody")
	if secondary_ties_multimesh != null:
		secondary_ties_multimesh.multimesh = null
		if ch != null: ch.sync_ties(secondary_ties_multimesh, Vector3.ONE)