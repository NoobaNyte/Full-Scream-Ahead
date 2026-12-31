extends CharacterBody3D
## WASD move, Space jump (double-tap to fly in creative mode), Shift/Ctrl fly down, left click grab/drop, right click throw, E use.

@export var speed := 5.0
@export var jump_velocity := 5.5
@export var throw_speed := 8.0
@export var mouse_sensitivity := 0.0025

@export_group("Creative Mode Flight")
@export var creative_flight_enabled := false
@export var fly_speed := 18.0
@export var fly_vertical_speed := 12.0
@export var double_tap_window := 0.3
@export var fly_speed_step := 4.0
@export var min_fly_speed := 4.0
@export var max_fly_speed := 120.0

@onready var head: Node3D = $Head
@onready var ray: RayCast3D = $Head/Camera3D/Ray
@onready var hold_point: Node3D = $Head/Camera3D/HoldPoint

var held: Passenger
var pulling: Lever
var is_flying := false
var _last_space_tap_time := -1.0


func _ready() -> void:
	ray.add_exception(self)


func _unhandled_input(event: InputEvent) -> void:
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseMotion and captured:
		rotate_y(-event.relative.x * mouse_sensitivity)
		head.rotation.x = clampf(head.rotation.x - event.relative.y * mouse_sensitivity, -1.4, 1.4)
	elif event is InputEventMouseButton and not event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT and pulling:
			_release_lever()
	elif event is InputEventMouseButton:
		if not captured: # browsers only allow capture after a click
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and creative_flight_enabled and is_flying:
			fly_speed = clampf(fly_speed + fly_speed_step, min_fly_speed, max_fly_speed)
			print("[player] fly_speed: ", fly_speed)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and creative_flight_enabled and is_flying:
			fly_speed = clampf(fly_speed - fly_speed_step, min_fly_speed, max_fly_speed)
			print("[player] fly_speed: ", fly_speed)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if held:
				_let_go(0.0)
			else:
				_grab()
		elif event.button_index == MOUSE_BUTTON_RIGHT and held:
			_let_go(throw_speed)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif event.physical_keycode == KEY_E:
			var target := ray.get_collider()
			if target and target.has_method("interact"):
				target.interact()
		elif event.physical_keycode == KEY_SPACE and creative_flight_enabled:
			var now := Time.get_ticks_msec() / 1000.0
			if _last_space_tap_time >= 0.0 and (now - _last_space_tap_time) <= double_tap_window:
				is_flying = not is_flying
				velocity = Vector3.ZERO
				_last_space_tap_time = -1.0
			else:
				_last_space_tap_time = now

func _physics_process(delta: float) -> void:
	var input := Vector2(
		int(Input.is_physical_key_pressed(KEY_D)) - int(Input.is_physical_key_pressed(KEY_A)),
		int(Input.is_physical_key_pressed(KEY_S)) - int(Input.is_physical_key_pressed(KEY_W))
	).normalized()

	if is_flying and creative_flight_enabled:
		var move := transform.basis * Vector3(input.x, 0, input.y) * fly_speed
		var vert := 0.0
		if Input.is_physical_key_pressed(KEY_SPACE):
			vert += fly_vertical_speed
		if Input.is_physical_key_pressed(KEY_SHIFT) or Input.is_physical_key_pressed(KEY_CTRL):
			vert -= fly_vertical_speed
		velocity = Vector3(move.x, vert, move.z)
	else:
		if is_flying:
			is_flying = false
		if not is_on_floor():
			velocity += get_gravity() * delta
		elif Input.is_physical_key_pressed(KEY_SPACE):
			velocity.y = jump_velocity

		var move := transform.basis * Vector3(input.x, 0, input.y) * speed
		if is_on_floor():
			velocity.x = move.x
			velocity.z = move.z
		elif input != Vector2.ZERO:
			# Gentle air control that doesn't wipe out the train's momentum.
			velocity += move * delta

	move_and_slide()

	if held:
		held.global_transform = hold_point.global_transform
	if pulling:
		pulling.drag($Head/Camera3D)
		if global_position.distance_to(pulling.global_position) > 3.5:
			print("[player] too far from lever, letting go")
			_release_lever()


func _grab() -> void:
	var target := ray.get_collider()
	var lever_node: Lever = null
	if target is Lever:
		lever_node = target
	elif target != null and target.get_parent() is Lever:
		lever_node = target.get_parent() as Lever

	print("[player] click hit: ", target.get_path() if target else "nothing",
		" is Lever=", lever_node != null)

	if lever_node != null and not lever_node.held:
		pulling = lever_node
		pulling.grab($Head/Camera3D)
	elif target is Passenger:
		held = target
		held.pick_up()
		add_collision_exception_with(held)


func _release_lever() -> void:
	pulling.let_go()
	pulling = null


func _let_go(power: float) -> void:
	var carry := get_platform_velocity() if is_on_floor() else Vector3.ZERO
	var aim := -hold_point.global_basis.z
	held.release(velocity + carry + aim * power)
	var thrown := held
	held = null
	# Wait briefly so it doesn't collide with us on the way out.
	get_tree().create_timer(0.3).timeout.connect(func():
		if is_instance_valid(thrown):
			remove_collision_exception_with(thrown)
)
