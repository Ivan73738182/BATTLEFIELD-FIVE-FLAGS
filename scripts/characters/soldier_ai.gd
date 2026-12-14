extends Node
## ИИ солдата: выбирает флаг, идёт к нему, обходит препятствия лучами,
## на точке стоит в позе CAPTURE. Выводит ai_move_dir в родительского солдата.

const CapturePoint = preload("res://scripts/game/capture_flag.gd")

var character = null          # родитель (character_base.gd)
var target_flag = null
var target_pos := Vector3.ZERO
var think_timer := 0.0
var stuck_timer := 0.0
var last_pos := Vector3.ZERO
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	character = get_parent()
	rng.randomize()
	last_pos = character.global_position
	think_timer = rng.randf_range(0.0, 0.5)


func _physics_process(delta: float) -> void:
	if not character.ai_active:
		character.ai_move_dir = Vector3.ZERO
		character.capturing = false
		return
	var game = get_tree().get_first_node_in_group("game")
	if game == null:
		return

	think_timer -= delta
	if think_timer <= 0.0 or target_flag == null or not is_instance_valid(target_flag):
		think_timer = 1.5
		_pick_target(game)

	var to_target: Vector3 = target_pos - character.global_position
	to_target.y = 0.0
	var dist: float = to_target.length()
	character.capturing = false
	if target_flag != null and dist < CapturePoint.CAPTURE_RADIUS * 0.7:
		character.capturing = true
		character.ai_move_dir = Vector3.ZERO
	elif dist > 0.6:
		character.ai_move_dir = _steer(to_target.normalized())
		character.ai_run = dist > 25.0
	else:
		character.ai_move_dir = Vector3.ZERO

	# если застряли, выбираем другую точку рядом с флагом
	stuck_timer += delta
	if stuck_timer >= 2.0:
		var moved: float = character.global_position.distance_to(last_pos)
		if moved < 0.6 and not character.capturing and target_flag != null:
			target_pos = _point_near(target_flag)
		last_pos = character.global_position
		stuck_timer = 0.0


func _pick_target(game) -> void:
	var best = null
	var best_score := INF
	for f in game.flags:
		var score: float = character.global_position.distance_to(f.global_position)
		if f.owner_team == character.team:
			score += 60.0          # свои флаги в приоритете ниже
		if score < best_score:
			best_score = score
			best = f
	target_flag = best
	if best != null:
		target_pos = _point_near(best)


func _point_near(flag) -> Vector3:
	return flag.global_position + Vector3(rng.randf_range(-3.0, 3.0), 0.0, rng.randf_range(-3.0, 3.0))


# Лучи в пяти направлениях: первое свободное -- туда. Все заняты -- поворот.
func _steer(dir: Vector3) -> Vector3:
	var space: PhysicsDirectSpaceState3D = character.get_world_3d().direct_space_state
	var origin: Vector3 = character.global_position + Vector3(0.0, 0.6, 0.0)
	for ang in [0.0, 0.6, -0.6, 1.2, -1.2]:
		var d: Vector3 = dir.rotated(Vector3.UP, ang)
		var query := PhysicsRayQueryParameters3D.create(origin, origin + d * 2.2)
		query.exclude = [character.get_rid()]
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			return d
	return dir.rotated(Vector3.UP, 1.57)
