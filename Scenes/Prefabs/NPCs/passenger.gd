class_name Passenger
extends RigidBody3D
## LOOSE uses physics, RIDING sticks to a car, HELD follows a player.
 
enum State { LOOSE, RIDING, HELD, STANDING }
 
@export var base_fare := 20
 
var state := State.LOOSE
var mood := 70.0   # 0 to 100
var car: TrainCar
var _local: Transform3D
var _settle := 0.0
var _last_velocity := Vector3.ZERO
var _face_time := 0.0
 
@onready var face: AnimatedSprite3D = find_child("Face", true, false)
@onready var anim: AnimationPlayer = find_child("AnimationPlayer", true, false)
 
func _ready() -> void:
	add_to_group("passengers")
	_move_scale_to_children()
	contact_monitor = true
	max_contacts_reported = 4
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	can_sleep = false
	for clip in ["Armature|Idle", "Armature|Flail"]:
		if anim and anim.has_animation(clip):
			anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
		else:
			push_warning("Passenger animation not found: " + clip)
 
## Physics resets a RigidBody3D's scale, so its children carry it instead.
func _move_scale_to_children() -> void:
	var s := scale
	scale = Vector3.ONE
	for child in get_children():
		if child is Node3D:
			child.position *= s
			child.scale *= s
 
func _physics_process(delta: float) -> void:
	_face_time -= delta
	if _face_time <= 0.0:
		_show_face("happy" if mood > 65.0 else "neutral" if mood > 35.0 else "angry")
 
	match state:
		State.RIDING:
			global_transform = car.global_transform.orthonormalized() * _local
			mood = move_toward(mood, 70.0, delta)   # slowly calms down
			if car.consist.is_derailed:
				release(Vector3.UP * 5.0)
		State.LOOSE:
			var jolt := (linear_velocity - _last_velocity).length()
			_last_velocity = linear_velocity
			if jolt > 5.0:
				upset(jolt * 2.0, "hurt")
			_try_settle(delta)
 
func _try_settle(delta: float) -> void:
	for body in get_colliding_bodies():
		# Don't settle on players or other loose physics objects.
		if body is CharacterBody3D or body is RigidBody3D:
			continue
		var surface := Vector3.ZERO
		if body is TrainCar:
			surface = body.velocity
		if (linear_velocity - surface).length() < 1.0:
			_settle += delta
			if _settle > 0.5:
				if body is TrainCar:
					_ride(body)
				else:
					_stand()
			return
	_settle = 0.0
	
func _stand() -> void:
	state = State.STANDING
	car = null
	freeze = true
	global_basis = Basis(Vector3.UP, global_basis.get_euler().y)
	_play("Armature|Idle")
 
func _center_springs(node: Node3D) -> void:
	var springs := find_child("SpringBoneSimulator3D", true, false) as SpringBoneSimulator3D
	if not springs:
		return
	for i in springs.setting_count:
		springs.set_center_from(i, SpringBoneSimulator3D.CENTER_FROM_NODE)
		springs.set_center_node(i, springs.get_path_to(node))

func _ride(new_car: TrainCar) -> void:
	car = new_car
	state = State.RIDING
	freeze = true
	var local := car.global_transform.orthonormalized().affine_inverse() * global_transform
	_local = Transform3D(Basis(Vector3.UP, local.basis.get_euler().y), local.origin)
	_play("Armature|Idle")
	_center_springs(new_car)
 
func pick_up() -> void:
	state = State.HELD
	car = null
	freeze = true
	collision_layer = 0
	collision_mask = 0
	_play("Armature|Flail")
	react("scared", 1.0)
 
func release(new_velocity: Vector3) -> void:
	state = State.LOOSE
	car = null
	_settle = 0.0
	collision_layer = 1
	collision_mask = 1
	freeze = false
	linear_velocity = new_velocity
	_last_velocity = new_velocity
 
func upset(amount: float, expression: String) -> void:
	mood = clampf(mood - amount, 0.0, 100.0)
	react(expression, 1.5)
 
func react(expression: String, time: float) -> void:
	_face_time = time
	_show_face(expression)
 
func fare() -> int:
	return roundi(base_fare * lerpf(0.25, 1.25, mood / 100.0))
 
## True if standing on, or held near, a car still joined to an engine.
func is_aboard() -> bool:
	for c: TrainCar in get_tree().get_nodes_in_group("cars"):
		var p := c.global_transform.orthonormalized().affine_inverse() * global_position
		if absf(p.x) < 3.0 and absf(p.z) < c.length * 0.5 and p.y > -1.0 and p.y < 4.0:
			return c.consist.has_engine()
	return false
 
func _show_face(expression: String) -> void:
	if face and face.sprite_frames and face.sprite_frames.has_animation(expression):
		face.play(expression)
 
func _play(animation: String) -> void:
	if anim and anim.has_animation(animation):
		anim.play(animation, 0.5)
 
