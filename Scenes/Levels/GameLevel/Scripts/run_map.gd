class_name RunMap
extends RefCounted

## Each entry in `layers` is an Array of node Dictionaries:
## {
##   "id": int,
##   "layer": int,
##   "index": int,
##   "biome": StopGenerator.Biome,
##   "time_limit": float,
##   "is_final": bool,
##   "next": Array[int],   # 1 entry = no fork, 2 entries = [left_id, right_id]
##   "fork_t": float,      # 0.33..0.80 where the fork appears along the track
##   "stop_seed": int,
## }
var run_seed: int = 0
var layers: Array = []
var nodes_by_id: Dictionary = {}
var current_node_id: int = 0
var final_node_id: int = -1


func generate(seed_val: int, stop_configs: Array[StopConfig], final_config: StopConfig) -> void:
	run_seed = seed_val
	layers.clear()
	nodes_by_id.clear()

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var next_id := 0

	# 1. Create nodes for each StopConfig tier
	for layer_idx in range(stop_configs.size()):
		var cfg := stop_configs[layer_idx]
		var count := rng.randi_range(mini(cfg.min_stop_count, cfg.max_stop_count), maxi(cfg.min_stop_count, cfg.max_stop_count))
		var layer_arr: Array = []

		for j in range(count):
			var biome := StopGenerator.Biome.DESERT
			if not cfg.allowed_biomes.is_empty():
				biome = cfg.allowed_biomes[rng.randi_range(0, cfg.allowed_biomes.size() - 1)]

			var node_data := {
				"id": next_id,
				"layer": layer_idx,
				"index": j,
				"biome": biome,
				"time_limit": cfg.time_limit_seconds,
				"is_final": false,
				"next": [],
				"fork_t": rng.randf_range(0.33, 0.80),
				"stop_seed": rng.randi(),
			}
			layer_arr.append(node_data)
			nodes_by_id[next_id] = node_data
			next_id += 1

		layers.append(layer_arr)

	# 2. Create the guaranteed final stop layer (1 node)
	var final_biome := StopGenerator.Biome.DESERT
	if final_config != null and not final_config.allowed_biomes.is_empty():
		final_biome = final_config.allowed_biomes[rng.randi_range(0, final_config.allowed_biomes.size() - 1)]

	var final_node := {
		"id": next_id,
		"layer": layers.size(),
		"index": 0,
		"biome": final_biome,
		"time_limit": final_config.time_limit_seconds if final_config != null else 120.0,
		"is_final": true,
		"next": [],
		"fork_t": 0.5,
		"stop_seed": rng.randi(),
	}
	nodes_by_id[next_id] = final_node
	final_node_id = next_id
	layers.append([final_node])

	# 3. Connect layers left-to-right (max 2 outgoing branches, never crossing)
	for l in range(layers.size() - 1):
		var curr: Array = layers[l]
		var nxt: Array = layers[l + 1]
		var curr_n := curr.size()
		var nxt_n := nxt.size()

		# Special case: final layer has 1 node -> everything connects directly (no fork)
		if nxt_n == 1:
			for c in curr:
				c["next"] = [nxt[0]["id"]]
			continue

		var reached: Dictionary = {}
		var last_target_idx := 0

		for i in range(curr_n):
			var c: Dictionary = curr[i]
			# Normalized target index in the next layer so left stays left and right stays right
			var ideal := 0
			if curr_n > 1:
				ideal = roundi((float(i) / float(curr_n - 1)) * float(nxt_n - 1))
			else:
				ideal = 0

			var primary := clampi(maxi(ideal, last_target_idx), 0, nxt_n - 1)
			var targets: Array[int] = [nxt[primary]["id"]]
			reached[primary] = true

			# Optionally fork to the immediate right neighbor (never skips across the web)
			var can_fork := (primary + 1 < nxt_n)
			var must_fork := (curr_n == 1 and nxt_n >= 2)
			if can_fork and (must_fork or rng.randf() < 0.55):
				targets.append(nxt[primary + 1]["id"])
				reached[primary + 1] = true

			c["next"] = targets
			last_target_idx = primary

		# Guarantee every node in `nxt` has at least one incoming path
		for j in range(nxt_n):
			if not reached.has(j):
				var closest_i := 0
				if nxt_n > 1 and curr_n > 1:
					closest_i = clampi(roundi((float(j) / float(nxt_n - 1)) * float(curr_n - 1)), 0, curr_n - 1)
				var owner: Dictionary = curr[closest_i]
				var owner_next: Array = owner["next"]
				if owner_next.size() < 2 and not owner_next.has(nxt[j]["id"]):
					owner_next.append(nxt[j]["id"])
					# Keep left-to-right ordering
					owner_next.sort_custom(func(a: int, b: int) -> bool:
						return nodes_by_id[a]["index"] < nodes_by_id[b]["index"]
					)

	current_node_id = layers[0][0]["id"] if not layers.is_empty() and not layers[0].is_empty() else -1


func get_node_data(node_id: int) -> Dictionary:
	return nodes_by_id.get(node_id, {})


func get_current_node() -> Dictionary:
	return get_node_data(current_node_id)


func get_next_options(node_id: int) -> Array[int]:
	var d := get_node_data(node_id)
	var out: Array[int] = []
	for id_val in d.get("next", []):
		out.append(int(id_val))
	return out