class_name ForkBuilder
extends Node

@export var fork_branch_offset_x: float = 68.0
@export var fork_divider_cliff_height: float = 28.0
@export var fork_divider_cliff_width: float = 18.0 # Max half-width of the ridge once fully separated
@export var fork_track_margin: float = 10.0 # Safe keep-out distance from EACH track centerline
@export var secondary_track_path: Path3D
@export var secondary_track_mesh: MeshInstance3D
@export var secondary_ballast_mesh: MeshInstance3D
@export var secondary_ties_multimesh: MultiMeshInstance3D


func sample_divider_ridge(gen: StopGenerator, base_x: float, z_base: float) -> float:
	if not gen.has_fork or z_base >= -gen.stop_length * gen.current_fork_t:
		return 0.0

	var along := clampf(absf(z_base + gen.stop_length * gen.current_fork_t) / (gen.stop_length * (1.0 - gen.current_fork_t)), 0.0, 1.0)
	var branch_cx := smoothstep(0.0, 1.0, along) * fork_branch_offset_x

	# Available space strictly between the two tracks after subtracting the margin on BOTH sides
	var safe_half_width := (branch_cx * 0.5) - fork_track_margin
	if safe_half_width <= 0.0:
		return 0.0

	# Never grow wider than either the safe gap or the configured max cliff width
	var actual_half_width := minf(safe_half_width, fork_divider_cliff_width)
	var mid_x := branch_cx * 0.5
	var dist_to_mid := absf(base_x - mid_x)
	if dist_to_mid >= actual_half_width:
		return 0.0

	# Smoothly ramp height up from 0 as soon as the gap opens past the margin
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
		var offset_x := 0.0
		if z < split_z:
			var t := clampf(absf(z - split_z) / (gen.stop_length * (1.0 - fork_t)), 0.0, 1.0)
			var end_straight := 1.0 - smoothstep(gen.stop_length - gen.station_flat_zone_length, gen.stop_length - gen.station_flat_zone_length * 0.5, absf(z))
			offset_x = lerpf(smoothstep(0.0, 1.0, t) * fork_branch_offset_x, fork_branch_offset_x, 1.0 - end_straight)
		curve.add_point(Vector3(base_x + offset_x, y, z))

	secondary_track_path.curve = curve
	var split_dist := gen.reverse_margin_behind_start + absf(split_z)
	if gen.track_builder != null:
		gen.track_builder.build_ballast(gen, curve, split_dist, secondary_ballast_mesh, "SecondaryBallastStaticBody", stop_seed + 8888)
		gen.track_builder.build_rails(gen, curve, split_dist, secondary_track_mesh, "SecondaryRailsStaticBody")
		gen.track_builder.build_ties(gen, curve, split_dist + 4.0, secondary_ties_multimesh)


func _clear_secondary(gen: StopGenerator) -> void:
	if secondary_track_mesh != null:
		secondary_track_mesh.mesh = null
		if gen.collision_helper != null: gen.collision_helper.sync_trimesh(secondary_track_mesh, "SecondaryRailsStaticBody")
	if secondary_ballast_mesh != null:
		secondary_ballast_mesh.mesh = null
		if gen.collision_helper != null: gen.collision_helper.sync_trimesh(secondary_ballast_mesh, "SecondaryBallastStaticBody")
	if secondary_ties_multimesh != null:
		secondary_ties_multimesh.multimesh = null
		if gen.collision_helper != null: gen.collision_helper.sync_ties(secondary_ties_multimesh, Vector3.ONE)