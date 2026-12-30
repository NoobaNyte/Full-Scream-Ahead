class_name MapOverlay
extends Control

var _run_map: RunMap = null


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func setup(run_map: RunMap) -> void:
	_run_map = run_map
	queue_redraw()


func refresh() -> void:
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_M or event.keycode == KEY_TAB:
			visible = not visible
			if visible:
				queue_redraw()
			get_viewport().set_input_as_handled()


func _draw() -> void:
	if _run_map == null or _run_map.layers.is_empty():
		return

	# Subtle dark backdrop
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.06, 0.05, 0.04, 0.85))

	var layer_count: int = _run_map.layers.size()
	var margin_x := 160.0 # Increased left/right padding
	var margin_y := 80.0
	var usable_w := size.x - margin_x * 2.0
	var usable_h := size.y - margin_y * 2.0

	var node_positions: Dictionary = {}

	# Compute bottom-to-top positions (layer 0 at bottom, finale at top)
	for l in range(layer_count):
		var layer_arr: Array = _run_map.layers[l]
		var count := layer_arr.size()
		var t_y := float(l) / float(maxi(1, layer_count - 1))
		var y := size.y - margin_y - t_y * usable_h

		for j in range(count):
			var node_data: Dictionary = layer_arr[j]
			var x := size.x * 0.5
			if count > 1:
				var t_x := float(j) / float(count - 1)
				x = margin_x + t_x * usable_w
			node_positions[node_data["id"]] = Vector2(x, y)

	# 1. Draw track lines with mid-segment forks
	for l in range(layer_count - 1):
		for node_data in _run_map.layers[l]:
			var from_pos: Vector2 = node_positions[node_data["id"]]
			var next_ids: Array = node_data["next"]
			if next_ids.is_empty():
				continue

			var is_curr: bool = int(node_data["id"]) == _run_map.current_node_id
			var line_col := Color(1.0, 0.78, 0.32) if is_curr else Color(0.65, 0.62, 0.56, 0.85)
			var line_w := 4.0 if is_curr else 2.5

			if next_ids.size() == 1:
				var to_pos: Vector2 = node_positions[next_ids[0]]
				draw_line(from_pos, to_pos, line_col, line_w)
			else:
				# Draw trunk to fork point at fork_t (33%-80%), then split to Left/Right
				var target_l: Vector2 = node_positions[next_ids[0]]
				var target_r: Vector2 = node_positions[next_ids[1]]
				var avg_target := (target_l + target_r) * 0.5
				var fork_t := float(node_data["fork_t"])
				var fork_pos := from_pos.lerp(avg_target, fork_t)

				draw_line(from_pos, fork_pos, line_col, line_w)
				draw_line(fork_pos, target_l, line_col, line_w)
				draw_line(fork_pos, target_r, line_col, line_w)

				# Small diamond marker at the fork split
				var d := 6.0
				var diamond := PackedVector2Array([
					fork_pos + Vector2(0, -d),
					fork_pos + Vector2(d, 0),
					fork_pos + Vector2(0, d),
					fork_pos + Vector2(-d, 0),
				])
				draw_colored_polygon(diamond, Color(0.95, 0.55, 0.22))

	# 2. Draw stop circles
	for l in range(layer_count):
		for node_data in _run_map.layers[l]:
			var id: int = int(node_data["id"])
			var pos: Vector2 = node_positions[id]
			var is_curr: bool = (id == _run_map.current_node_id)
			var is_start: bool = bool(node_data.get("is_start", false))
			var is_final: bool = bool(node_data.get("is_final", false))

			var radius := 18.0 if (is_final or is_start) else (15.0 if is_curr else 11.0)
			var col := _biome_color(int(node_data["biome"]))
			if is_final:
				col = Color(0.9, 0.25, 0.2)
			elif is_start:
				col = Color(0.28, 0.8, 0.45)

			draw_circle(pos, radius + 3.0, Color.WHITE if is_curr else Color(0.15, 0.12, 0.1))
			draw_circle(pos, radius, col)

func _biome_color(biome: int) -> Color:
	match biome:
		StopGenerator.Biome.DESERT:
			return Color(0.92, 0.72, 0.38)
		StopGenerator.Biome.PLAINS:
			return Color(0.42, 0.72, 0.34)
		StopGenerator.Biome.SNOW:
			return Color(0.86, 0.92, 0.98)
	return Color.GRAY