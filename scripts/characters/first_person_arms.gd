extends Node3D
## Руки игрока (вид от первого лица). Модель player_arms из rigged-папки.
## Положение, поворот и масштаб -- экспортные параметры в инспекторе.
## Покачивание при ходьбе лёгкое и плавно гаснет на остановке.

const ModelLoader = preload("res://scripts/characters/model_loader.gd")

@export var arms_position := Vector3(0.18, -0.36, -0.55)
@export var arms_rotation_deg := Vector3(0.0, 180.0, 0.0)
@export var arms_scale := 0.9
@export var bob_speed := 9.0
@export var bob_amount := 0.012
@export var sway_amount := 0.02
@export var smooth := 8.0

var model_root: Node3D
var skeleton: Skeleton3D
var phase := 0.0
var speed_ratio := 0.0
var grounded := true
var offset := Vector3.ZERO


func _ready() -> void:
	model_root = Node3D.new()
	add_child(model_root)
	model_root.position = arms_position
	model_root.rotation_degrees = arms_rotation_deg
	model_root.scale = Vector3.ONE * arms_scale
	var scene: PackedScene = ModelLoader.load_model("player_arms")
	if scene:
		var inst := scene.instantiate()
		model_root.add_child(inst)
		skeleton = ModelLoader.find_skeleton(inst)


func set_motion(ratio: float, on_ground: bool) -> void:
	speed_ratio = clampf(ratio, 0.0, 1.0)
	grounded = on_ground


func _process(delta: float) -> void:
	phase += delta * bob_speed * (0.4 + speed_ratio)
	var target := Vector3.ZERO
	if speed_ratio > 0.05 and grounded:
		target.x = cos(phase * 0.5) * sway_amount * speed_ratio
		target.y = -absf(sin(phase)) * bob_amount * speed_ratio
	else:
		target.y = sin(Time.get_ticks_msec() * 0.0012) * 0.002
	offset = offset.lerp(target, clampf(smooth * delta, 0.0, 1.0))
	model_root.position = arms_position + offset
