extends Node
## Сбор ввода для игрока: берёт данные из touch_controls.gd (телефон)
## или с клавиатуры/мыши (ПК, для теста). Игрок вызывает poll() каждый кадр.

var move := Vector2.ZERO    # x -- вправо, y -- вперёд (уже инвертирован)
var look := Vector2.ZERO    # пиксели за кадр
var jump := false
var touch = null


func _ready() -> void:
	touch = get_tree().get_first_node_in_group("touch_controls")


func poll() -> void:
	move = Vector2.ZERO
	look = Vector2.ZERO
	jump = false
	if touch == null:
		touch = get_tree().get_first_node_in_group("touch_controls")
	if touch != null:
		move = Vector2(touch.move_vector.x, -touch.move_vector.y)
		look = touch.look_delta
		touch.look_delta = Vector2.ZERO
		if touch.jump_requested:
			jump = true
			touch.jump_requested = false
	# клавиатура (ПК)
	var kb := Vector2.ZERO
	if Input.is_key_pressed(KEY_W):
		kb.y += 1.0
	if Input.is_key_pressed(KEY_S):
		kb.y -= 1.0
	if Input.is_key_pressed(KEY_D):
		kb.x += 1.0
	if Input.is_key_pressed(KEY_A):
		kb.x -= 1.0
	move += kb
	move = move.limit_length(1.0)
	if Input.is_key_pressed(KEY_SPACE):
		jump = true
