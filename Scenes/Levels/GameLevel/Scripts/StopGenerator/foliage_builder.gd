class_name FoliageBuilder
extends Node

@export var foliage_types: Array[FoliageConfig] = []
@export var max_attempts_per_instance: int = 18
@export var station_clear_radius: float = 36.0 # Radius around each station where foliage cannot spawn

var _container: Node3D = null


func build(gen: StopGenerator, stop_seed: int, _biome: StopGenerator.Biome) -> void:
	clear_foliage()
	if foliage_types.is_empty():
		return

	_container = Node3D.new()
	_container.name = "FoliageContainer"
	gen.add_child(_container)

	var rng := RandomNumberGenerator.new()
	rng.seed = stop_seed * 8191 + 17

	var z_start := gen.reverse_margin_behind_start
	var z_end := - (gen.stop_length + gen.fog_margin_past_station)
	var split_z := -gen.stop_length * gen.current_fork_t
	var trans_start := split_z + 25.0 if gen.has_fork else -gen.stop_length * 0.25
	var trans_end := split_z - 95.0 if gen.has_fork else -gen.stop_length * 0.72

	# Collect all active station XZ positions to keep clear
	var station_positions: Array[Vector2] = _gather_station_positions(gen)

	# Shared list of placed positions: [{ "pos": Vector2, "min_dist": float }]
	var placed: Array[Dictionary] = []

	for cfg in foliage_types:
		if cfg == null or cfg.scene == null:
			continue

		var target_count := rng.randi_range(mini(cfg.min_count, cfg.max_count), maxi(cfg.min_count, cfg.max_count))
		var min_d := maxf(0.0, cfg.min_distance_between)
		var max_d := maxf(min_d, cfg.max_distance_between)
		var min_track_d := maxf(0.0, cfg.min_dist_from_tracks)
		var max_track_d := maxf(min_track_d, minf(cfg.max_dist_from_tracks, gen.flat_half_width))

		for _i in range(target_count):
			var spawn_pos := Vector3.ZERO
			var found := false

			for _attempt in range(max_attempts_per_instance):
				var z := rng.randf_range(z_end, z_start)
				var side := -1.0 if rng.randf() < 0.5 else 1.0

				# Match the active biome at this (side, z) position
				var z_t := smoothstep(trans_start, trans_end, z)
				var target_next := gen.left_next_biome if side < 0.0 else gen.right_next_biome
				var active_biome := gen.prev_biome if z_t < 0.5 else target_next
				if not cfg.allowed_biomes.is_empty() and not cfg.allowed_biomes.has(active_biome):
					continue

				var track_x := gen.get_track_x(z, stop_seed)
				var fork_offset := gen.fork_builder.get_fork_offset_x(gen, z) if (gen.has_fork and gen.fork_builder != null) else 0.0
				var dist_out := rng.randf_range(min_track_d, max_track_d)

				# Push outward from the right-hand fork track when on the right side
				var x := track_x + side * dist_out
				if side > 0.0 and fork_offset > 0.0:
					x = track_x + fork_offset + dist_out

				# Reject if too close to either the main track or fork track
				if absf(x - track_x) < min_track_d:
					continue
				if gen.has_fork and fork_offset > 0.0 and absf(x - (track_x + fork_offset)) < min_track_d:
					continue

				var pos_2d := Vector2(x, z)

				# Reject if inside any station's clearance radius
				var near_station := false
				for st_pos in station_positions:
					if pos_2d.distance_to(st_pos) < station_clear_radius:
						near_station = true
						break
				if near_station:
					continue

				# Overlap check against existing foliage when disallowed
				if not cfg.allow_overlap_with_other_foliage:
					var blocked := false
					for p in placed:
						var required_dist := maxf(min_d, float(p["min_dist"]))
						if pos_2d.distance_to(p["pos"]) < required_dist:
							blocked = true
							break
					if blocked:
						continue

				var y := gen.get_track_height(z, stop_seed) + cfg.y_offset
				spawn_pos = Vector3(x, y, z)
				found = true
				break

			if not found:
				continue

			var inst := cfg.scene.instantiate() as Node3D
			if inst == null:
				continue

			_container.add_child(inst)
			inst.global_position = spawn_pos
			if cfg.random_y_rotation:
				inst.rotation.y = rng.randf_range(0.0, TAU)
			var sc := rng.randf_range(minf(cfg.min_scale, cfg.max_scale), maxf(cfg.min_scale, cfg.max_scale))
			inst.scale = Vector3.ONE * sc

			if not cfg.allow_overlap_with_other_foliage:
				placed.append({
					"pos": Vector2(spawn_pos.x, spawn_pos.z),
					"min_dist": rng.randf_range(min_d, max_d) * 0.5,
				})


func _gather_station_positions(gen: StopGenerator) -> Array[Vector2]:
	var positions: Array[Vector2] = []

	# Check exact spawned station nodes if they already exist
	if gen.current_station != null and is_instance_valid(gen.current_station):
		var p := gen.current_station.global_position
		positions.append(Vector2(p.x, p.z))
	if gen.destination_station != null and is_instance_valid(gen.destination_station):
		var p := gen.destination_station.global_position
		positions.append(Vector2(p.x, p.z))

	# Fallback/safety: always keep the start (z=0) and end (z=-stop_length) station points clear
	positions.append(Vector2(0.0, 0.0))
	positions.append(Vector2(0.0, -gen.stop_length))
	if gen.has_fork and gen.fork_builder != null:
		positions.append(Vector2(gen.fork_builder.current_branch_offset_x, -gen.stop_length))

	return positions


func clear_foliage() -> void:
	if _container != null and is_instance_valid(_container):
		_container.queue_free()
	_container = null