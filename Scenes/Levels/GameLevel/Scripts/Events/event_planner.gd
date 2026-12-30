class_name EventPlanner
extends Node
## Rolls 1-3 deterministic events per stop across Pre-Fork/Middle, Left Branch, and Right Branch.

var active_events: Array[Dictionary] = [] # [{ "slot": String, "z": float, "config": EventConfig }]


func roll_stop_events(gen: StopGenerator, config: StopConfig, stop_seed: int, biome: StopGenerator.Biome) -> Array[Dictionary]:
	active_events.clear()
	if config == null or config.event_pool.is_empty():
		print("[EventPlanner] No event_pool configured for stop seed ", stop_seed)
		return active_events

	var rng := RandomNumberGenerator.new()
	rng.seed = stop_seed * 9973 + 41

	# Build valid slots: always 1 pre-fork/mid slot, plus 2 branch slots if forked
	var slots: Array[Dictionary] = []
	var split_z := -gen.stop_length * gen.current_fork_t
	if gen.has_fork:
		slots.append({"name": "pre_fork", "z": split_z * 0.55})
		slots.append({"name": "left_branch", "z": lerpf(split_z, -gen.stop_length, 0.52)})
		slots.append({"name": "right_branch", "z": lerpf(split_z, -gen.stop_length, 0.52)})
	else:
		slots.append({"name": "middle_a", "z": - gen.stop_length * 0.35})
		slots.append({"name": "middle_b", "z": - gen.stop_length * 0.65})

	var target_count := clampi(config.min_events, 1, mini(config.max_events, slots.size()))
	while target_count < mini(config.max_events, slots.size()):
		if rng.randf() <= config.extra_event_chance:
			target_count += 1
		else:
			break

	# Shuffle slots deterministically so the guaranteed event can land anywhere
	for i in range(slots.size() - 1, 0, -1):
		var swap_i := rng.randi_range(0, i)
		var tmp: Dictionary = slots[i]
		slots[i] = slots[swap_i]
		slots[swap_i] = tmp

	for i in range(target_count):
		var slot: Dictionary = slots[i]
		var is_branch := String(slot["name"]).ends_with("branch")
		var picked := _pick_weighted_event(config.event_pool, biome, is_branch, rng)
		if picked == null:
			continue
		var entry := {
			"slot": slot["name"],
			"z": slot["z"],
			"config": picked,
		}
		active_events.append(entry)
		print("[EventPlanner] Stop ", stop_seed, " | Slot: ", slot["name"], " | Event: ", picked.display_name, " (z=", snappedf(slot["z"], 0.1), ")")

	return active_events


func _pick_weighted_event(pool: Array[EventConfig], biome: StopGenerator.Biome, is_branch: bool, rng: RandomNumberGenerator) -> EventConfig:
	var valid: Array[EventConfig] = []
	var total_w := 0.0
	for ev in pool:
		if ev == null:
			continue
		if not ev.allowed_biomes.is_empty() and not ev.allowed_biomes.has(biome):
			continue
		if is_branch and not ev.can_spawn_on_branch:
			continue
		if not is_branch and not ev.can_spawn_pre_fork:
			continue
		valid.append(ev)
		total_w += maxf(0.01, ev.weight)

	if valid.is_empty():
		return null

	var roll := rng.randf_range(0.0, total_w)
	var acc := 0.0
	for ev in valid:
		acc += maxf(0.01, ev.weight)
		if roll <= acc:
			return ev
	return valid[-1]