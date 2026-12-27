extends MeshInstance3D

@export var shadow_ray: RayCast3D
@export var max_distance: float = 6.0 # Distance where shadow completely fades out
@export var base_scale: Vector3 = Vector3(1.0, 1.0, 1.2) # Oval shape
@export var surface_offset: float = 0.02 # Prevents z-fighting with the floor
@export var base_alpha: float = 0.55

var _mat: ShaderMaterial


func _ready() -> void:
	top_level = true
	_mat = material_override as ShaderMaterial


func _process(_delta: float) -> void:
	if shadow_ray == null or not shadow_ray.is_colliding():
		visible = false
		return

	visible = true
	var hit_point: Vector3 = shadow_ray.get_collision_point()
	var hit_normal: Vector3 = shadow_ray.get_collision_normal()
	var dist: float = shadow_ray.global_position.distance_to(hit_point)

	# 1. Position just above the surface to avoid z-fighting
	global_position = hit_point + hit_normal * surface_offset

	# 2. Align flat to the slope normal
	var up: Vector3 = hit_normal.normalized()
	var forward: Vector3 = Vector3.FORWARD
	if abs(up.dot(forward)) > 0.99:
		forward = Vector3.RIGHT
	var right: Vector3 = up.cross(forward).normalized()
	forward = right.cross(up).normalized()
	global_basis = Basis(right, up, forward)

	# 3. Shrink slightly & fade out as the player jumps higher
	var t: float = clamp(1.0 - (dist / max_distance), 0.0, 1.0)
	scale = base_scale * lerp(0.55, 1.0, t)

	if _mat != null:
		var col: Color = _mat.get_shader_parameter("shadow_color")
		col.a = base_alpha * t
		_mat.set_shader_parameter("shadow_color", col)