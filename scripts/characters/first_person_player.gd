extends CharacterBody3D
## Игрок от первого лица. Команда белых. Ввод -- PlayerController (телефон или ПК).

const GRAVITY := 9.8

@export var team := 0
@export var walk_speed := 6.0
@export var jump_velocity := 5.2
@export var look_sensitivity := 0.0045
@export var max_pitch_deg := 80.0

@onready var camera_pivot: Node3D = $CameraPivot
@onready var camera: Camera3D = $CameraPivot/Camera3D
@onready var arms = $CameraPivot/Camera3D/FirstPersonArms
@onready var controller = $PlayerController

var pitch := 0.0
var match_over := false


func _ready() -> void:
	add_to_group("soldiers")
	camera.current = true


func _physics_process(delta: float) -> void:
	controller.poll()
	if not match_over:
		rotate_y(-controller.look.x * look_sensitivity)
		pitch = clampf(pitch - controller.look.y * look_sensitivity,
			deg_to_rad(-max_pitch_deg), deg_to_rad(max_pitch_deg))
		camera_pivot.rotation.x = pitch

	var dir := transform.basis * Vector3(controller.move.x, 0.0, -controller.move.y)
	dir.y = 0.0
	if not match_over and dir.length() > 1.0:
		dir = dir.normalized()
	velocity.x = dir.x * walk_speed if not match_over else 0.0
	velocity.z = dir.z * walk_speed if not match_over else 0.0
	if is_on_floor():
		velocity.y = 0.0
		if controller.jump and not match_over:
			velocity.y = jump_velocity
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()

	var planar := Vector2(velocity.x, velocity.z).length()
	arms.set_motion(planar / walk_speed, is_on_floor())


func end_match(_winner: int) -> void:
	match_over = true
