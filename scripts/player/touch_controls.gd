extends Control
## Экранное управление: левая половина -- джойстик движения, правая -- обзор,
## правый нижний угол -- прыжок. Для теста на ПК: мышь (правая половина, ЛКМ) и WASD.

const STICK_RADIUS := 90.0
const JUMP_SIZE := 200.0

var move_index := -1
var move_origin := Vector2.ZERO
var move_vector := Vector2.ZERO   # -1..1; +y = вниз по экрану
var look_index := -1
var look_delta := Vector2.ZERO    # копится между кадрами, игрок забирает
var jump_index := -1
var jump_requested := false


func _ready() -> void:
	add_to_group("touch_controls")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_on_touch(event as InputEventScreenTouch)
	elif event is InputEventScreenDrag:
		_on_drag(event as InputEventScreenDrag)
	elif event is InputEventMouseMotion:
		_on_mouse(event as InputEventMouseMotion)


func _on_mouse(e: InputEventMouseMotion) -> void:
	# ПК: тянем мышью с зажатой ЛКМ на правой половине экрана
	var vp := get_viewport_rect().size
	if (e.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0 and e.position.x > vp.x * 0.5:
		look_delta += e.relative


func _jump_rect() -> Rect2:
	var vp := get_viewport_rect().size
	return Rect2(vp - Vector2(JUMP_SIZE + 30.0, JUMP_SIZE + 30.0), Vector2(JUMP_SIZE, JUMP_SIZE))


func _on_touch(e: InputEventScreenTouch) -> void:
	var vp := get_viewport_rect().size
	if e.pressed:
		if _jump_rect().has_point(e.position) and jump_index == -1:
			jump_index = e.index
			jump_requested = true
		elif e.position.x < vp.x * 0.5 and move_index == -1:
			move_index = e.index
			move_origin = e.position
			move_vector = Vector2.ZERO
		elif look_index == -1:
			look_index = e.index
	else:
		if e.index == move_index:
			move_index = -1
			move_vector = Vector2.ZERO
		if e.index == look_index:
			look_index = -1
		if e.index == jump_index:
			jump_index = -1


func _on_drag(e: InputEventScreenDrag) -> void:
	if e.index == move_index:
		var d: Vector2 = e.position - move_origin
		move_vector = (d / STICK_RADIUS).limit_length(1.0)
	elif e.index == look_index:
		look_delta += e.relative


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var jr := _jump_rect()
	var jc := jr.get_center()
	draw_circle(jc, JUMP_SIZE * 0.45, Color(1.0, 1.0, 1.0, 0.15))
	draw_arc(jc, JUMP_SIZE * 0.45, 0.0, TAU, 48, Color(1.0, 1.0, 1.0, 0.5), 3.0)
	draw_string(ThemeDB.fallback_font, jc + Vector2(-42.0, 8.0), "ПРЫЖОК",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1.0, 1.0, 1.0, 0.8))
	if move_index != -1:
		draw_circle(move_origin, STICK_RADIUS, Color(1.0, 1.0, 1.0, 0.12))
		draw_arc(move_origin, STICK_RADIUS, 0.0, TAU, 48, Color(1.0, 1.0, 1.0, 0.4), 3.0)
		draw_circle(move_origin + move_vector * STICK_RADIUS, 34.0, Color(1.0, 1.0, 1.0, 0.45))
