extends Node3D
## Главный менеджер матча: карта, пять флагов, команды, очки, таймер, HUD.

const Team = preload("res://scripts/game/team.gd")
const CapturePoint = preload("res://scripts/game/capture_flag.gd")
const TouchControls = preload("res://scripts/player/touch_controls.gd")
const PLAYER_SCENE = preload("res://scenes/player/first_person_player.tscn")
const WHITE_SCENE = preload("res://scenes/characters/white_soldier.tscn")
const YELLOW_SCENE = preload("res://scenes/characters/yellow_soldier.tscn")

const MATCH_TIME := 300.0
const WIN_SCORE := 200.0
const CAPTURE_RATE := 0.08          # прогресса в секунду на одного солдата
const SQUAD_AI := 5                 # ИИ-солдат у белых (плюс игрок); у жёлтых на одного больше
const BASE_X := 52.0                # базы: белые x=-52, жёлтые x=+52
const FLAG_X := [-40.0, -20.0, 0.0, 20.0, 40.0]

var rng := RandomNumberGenerator.new()
var flags: Array = []
var scores := [0.0, 0.0]
var time_left := MATCH_TIME
var match_over := false
var score_tick := 0.0
var player = null
var hud_label: Label
var result_label: Label


func _ready() -> void:
	add_to_group("game")
	rng.randomize()
	_build_environment()
	_build_ground()
	_build_obstacles()
	_build_flags()
	_build_hud()
	_spawn_teams()
	_update_hud()


func _process(delta: float) -> void:
	if match_over:
		return
	time_left -= delta
	_update_capture(delta)
	score_tick += delta
	if score_tick >= 1.0:
		score_tick -= 1.0
		for f in flags:
			if f.owner_team == Team.WHITE:
				scores[Team.WHITE] += 1.0
			elif f.owner_team == Team.YELLOW:
				scores[Team.YELLOW] += 1.0
	_update_hud()
	_check_end()


# ---------- мир ----------

func _build_environment() -> void:
	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.68, 0.82)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.78, 0.8)
	env.ambient_light_energy = 0.8
	env_node.environment = env
	add_child(env_node)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55.0, 35.0, 0.0)
	sun.light_energy = 1.0
	sun.shadow_enabled = false   # тени на мобильных дорогие, включать по необходимости
	add_child(sun)


func _build_ground() -> void:
	_add_box(Vector3(170.0, 1.0, 170.0), Vector3(0.0, -0.5, 0.0), Color(0.36, 0.42, 0.28))
	var wall := Color(0.4, 0.38, 0.34)
	_add_box(Vector3(170.0, 4.0, 2.0), Vector3(0.0, 2.0, -60.0), wall)
	_add_box(Vector3(170.0, 4.0, 2.0), Vector3(0.0, 2.0, 60.0), wall)
	_add_box(Vector3(2.0, 4.0, 120.0), Vector3(-85.0, 2.0, 0.0), wall)
	_add_box(Vector3(2.0, 4.0, 120.0), Vector3(85.0, 2.0, 0.0), wall)
	# метки баз
	_add_box(Vector3(12.0, 0.06, 12.0), Vector3(-BASE_X, 0.03, 0.0), Color(0.85, 0.85, 0.85))
	_add_box(Vector3(12.0, 0.06, 12.0), Vector3(BASE_X, 0.03, 0.0), Color(0.9, 0.75, 0.15))


func _build_obstacles() -> void:
	for i in 36:
		var x := rng.randf_range(-62.0, 62.0)
		var z := rng.randf_range(-45.0, 45.0)
		if absf(x) < 14.0 and absf(z) < 8.0:
			continue
		if absf(absf(x) - BASE_X) < 10.0:
			continue
		var near_flag := false
		for fx in FLAG_X:
			if absf(x - fx) < 8.0 and absf(z) < 9.0:
				near_flag = true
		if near_flag:
			continue
		var size := Vector3(rng.randf_range(2.0, 5.0), rng.randf_range(1.2, 3.0), rng.randf_range(2.0, 5.0))
		_add_box(size, Vector3(x, size.y * 0.5, z), Color(0.45, 0.42, 0.35))


func _build_flags() -> void:
	for i in FLAG_X.size():
		var f = CapturePoint.new()
		add_child(f)
		f.position = Vector3(FLAG_X[i], 0.0, rng.randf_range(-5.0, 5.0))
		f.build(i)
		flags.append(f)


func _add_box(size: Vector3, pos: Vector3, color: Color) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mi.material_override = mat
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	body.add_child(cs)
	add_child(body)


# ---------- команды ----------

func _spawn_teams() -> void:
	player = PLAYER_SCENE.instantiate()
	add_child(player)
	player.position = Vector3(-BASE_X, 0.0, 0.0)
	player.rotation.y = -PI * 0.5   # лицом к центру карты (+X)
	for i in SQUAD_AI:
		_spawn(WHITE_SCENE, Vector3(-BASE_X + rng.randf_range(-3.0, 3.0), 0.0, rng.randf_range(-6.0, 6.0)))
	for i in SQUAD_AI + 1:
		_spawn(YELLOW_SCENE, Vector3(BASE_X + rng.randf_range(-3.0, 3.0), 0.0, rng.randf_range(-6.0, 6.0)))


func _spawn(scene: PackedScene, pos: Vector3) -> void:
	var s: Node3D = scene.instantiate()
	add_child(s)
	s.position = pos


func _update_capture(delta: float) -> void:
	var soldiers: Array = get_tree().get_nodes_in_group("soldiers")
	for f in flags:
		var white := 0
		var yellow := 0
		for s in soldiers:
			if s.global_position.distance_to(f.global_position) <= CapturePoint.CAPTURE_RADIUS:
				if s.team == Team.WHITE:
					white += 1
				else:
					yellow += 1
		if white > 0 and yellow == 0:
			f.progress = minf(1.0, f.progress + CAPTURE_RATE * white * delta)
		elif yellow > 0 and white == 0:
			f.progress = maxf(-1.0, f.progress - CAPTURE_RATE * yellow * delta)
		f.refresh()


# ---------- конец матча ----------

func _check_end() -> void:
	var w: float = scores[Team.WHITE]
	var y: float = scores[Team.YELLOW]
	if w >= WIN_SCORE or y >= WIN_SCORE or time_left <= 0.0:
		_end_match(w, y)


func _end_match(w: float, y: float) -> void:
	match_over = true
	var winner := Team.NEUTRAL
	if w > y:
		winner = Team.WHITE
	elif y > w:
		winner = Team.YELLOW
	var soldiers: Array = get_tree().get_nodes_in_group("soldiers")
	for s in soldiers:
		s.end_match(winner)
	if winner == Team.WHITE:
		result_label.text = "ПОБЕДА!"
	elif winner == Team.YELLOW:
		result_label.text = "ПОРАЖЕНИЕ"
	else:
		result_label.text = "НИЧЬЯ"
	result_label.visible = true
	get_tree().create_timer(6.0).timeout.connect(get_tree().reload_current_scene)


# ---------- HUD ----------

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	hud_label = Label.new()
	hud_label.position = Vector2(20.0, 14.0)
	hud_label.add_theme_font_size_override("font_size", 24)
	layer.add_child(hud_label)

	var cross := Label.new()
	cross.text = "+"
	cross.add_theme_font_size_override("font_size", 40)
	cross.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cross.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cross.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	layer.add_child(cross)

	result_label = Label.new()
	result_label.add_theme_font_size_override("font_size", 56)
	result_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	result_label.visible = false
	layer.add_child(result_label)

	layer.add_child(TouchControls.new())


func _update_hud() -> void:
	var t: float = maxf(time_left, 0.0)
	var line := ""
	for i in flags.size():
		line += "   %d: %s" % [i + 1, Team.title_of(flags[i].owner_team)]
	hud_label.text = "БЕЛЫЕ %d : %d ЖЁЛТЫЕ\n%d:%02d%s" % [
		int(scores[Team.WHITE]), int(scores[Team.YELLOW]),
		floori(t / 60.0), int(t) % 60, line]
