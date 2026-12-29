extends CharacterBody3D
## WASD move, Space jump, left click grab/drop, right click throw, E use.
 
@export var speed := 5.0
@export var jump_velocity := 4.5
@export var throw_speed := 8.0
@export var mouse_sensitivity := 0.0025
 
@onready var head: Node3D = $Head
@onready var ray: RayCast3D = $Head/Camera3D/Ray
@onready var hold_point: Node3D = $Head/Camera3D/HoldPoint
 
var held: Passenger
var pulling: Lever
 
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
 
func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta
	elif Input.is_physical_key_pressed(KEY_SPACE):
		velocity.y = jump_velocity
 
	var input := Vector2(
		int(Input.is_physical_key_pressed(KEY_D)) - int(Input.is_physical_key_pressed(KEY_A)),
		int(Input.is_physical_key_pressed(KEY_S)) - int(Input.is_physical_key_pressed(KEY_W))
	).normalized()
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
		pulling.drag(hold_point.global_position)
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
		pulling.grab(hold_point.global_position)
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
			remove_collision_exception_with(thrown))
