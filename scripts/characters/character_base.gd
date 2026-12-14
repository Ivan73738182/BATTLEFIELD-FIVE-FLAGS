extends CharacterBody3D
## Солдат (союзник или враг). Направление задаёт ИИ (soldier_ai.gd) через ai_move_dir.
## Модель грузится из rigged-GLB; анимация -- character_animation.gd.

const Team = preload("res://scripts/game/team.gd")
const ModelLoader = preload("res://scripts/characters/model_loader.gd")
const CharacterAnimation = preload("res://scripts/characters/character_animation.gd")

@export var team := 0
@export var model_scale := 1.0
@export var walk_speed := 3.2
@export var run_speed := 6.0
@export var gravity := 9.8

var ai_move_dir := Vector3.ZERO
var ai_run := false
var ai_active := true
var capturing := false
var match_result := -1        # -1 матч идёт; иначе команда-победитель
var anim_state := "IDLE"
var model: Node3D
var skeleton: Skeleton3D
var anim = null
var landing_timer := 0.0
var was_on_floor := true
var last_yaw := 0.0


func _ready() -> void:
	add_to_group("soldiers")
	model = Node3D.new()
	model.scale = Vector3.ONE * model_scale
	add_child(model)
	var base_name := "white_soldier" if team == Team.WHITE else "yellow_soldier"
	var scene: PackedScene = ModelLoader.load_model(base_name)
	if scene:
		var inst := scene.instantiate()
		model.add_child(inst)
		skeleton = ModelLoader.find_skeleton(inst)
	if skeleton:
		anim = CharacterAnimation.new(skeleton)
	last_yaw = model.rotation.y


func _physics_process(delta: float) -> void:
	var speed := run_speed if ai_run else walk_speed
	var planar := Vector3(ai_move_dir.x, 0.0, ai_move_dir.z)
	if ai_active and match_result == -1 and planar.length() > 0.01:
		velocity.x = planar.x * speed
		velocity.z = planar.z * speed
	else:
		velocity.x = move_toward(velocity.x, 0.0, 14.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 14.0 * delta)
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= gravity * delta
	move_and_slide()

	var hv := Vector2(velocity.x, velocity.z)
	if hv.length() > 0.2:
		model.rotation.y = lerp_angle(model.rotation.y, atan2(velocity.x, velocity.z), clampf(8.0 * delta, 0.0, 1.0))
	var turn := angle_difference(last_yaw, model.rotation.y) / maxf(delta, 0.0001)
	last_yaw = model.rotation.y
	_update_anim(delta, hv.length() / run_speed, turn)


func _update_anim(delta: float, speed_ratio: float, turn: float) -> void:
	if is_on_floor() and not was_on_floor:
		landing_timer = 0.25
	was_on_floor = is_on_floor()
	landing_timer = maxf(0.0, landing_timer - delta)

	var state := "IDLE"
	if match_result != -1:
		state = "VICTORY" if match_result == team else "DEFEAT"
	elif not is_on_floor():
		state = "JUMP"
	elif landing_timer > 0.0:
		state = "LAND"
	elif capturing:
		state = "CAPTURE"
	elif speed_ratio > 0.55:
		state = "RUN"
	elif speed_ratio > 0.06:
		state = "WALK"
	elif absf(turn) > 1.5:
		state = "TURN_LEFT" if turn > 0.0 else "TURN_RIGHT"
	anim_state = state
	if anim:
		anim.update(delta, state, clampf(speed_ratio, 0.0, 1.0))


func end_match(winner: int) -> void:
	match_result = winner
	ai_active = false
	ai_move_dir = Vector3.ZERO
	capturing = false
