extends Node3D
## Точка захвата (флаг). progress: от -1 (жёлтые) до +1 (белые), 0 = нейтрально.

const Team = preload("res://scripts/game/team.gd")
const CAPTURE_RADIUS := 7.0

var index := 0
var progress := 0.0
var owner_team: int = Team.NEUTRAL
var cloth_mat: StandardMaterial3D


func build(flag_index: int) -> void:
	index = flag_index

	var pole := MeshInstance3D.new()
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.06
	pole_mesh.bottom_radius = 0.06
	pole_mesh.height = 4.0
	pole.mesh = pole_mesh
	pole.position = Vector3(0.0, 2.0, 0.0)
	add_child(pole)

	var cloth := MeshInstance3D.new()
	var cloth_mesh := BoxMesh.new()
	cloth_mesh.size = Vector3(1.6, 1.0, 0.05)
	cloth.mesh = cloth_mesh
	cloth.position = Vector3(0.8, 3.4, 0.0)
	cloth_mat = StandardMaterial3D.new()
	cloth.material_override = cloth_mat
	add_child(cloth)

	var ring := MeshInstance3D.new()
	var ring_mesh := CylinderMesh.new()
	ring_mesh.top_radius = CAPTURE_RADIUS
	ring_mesh.bottom_radius = CAPTURE_RADIUS
	ring_mesh.height = 0.05
	ring.mesh = ring_mesh
	ring.position = Vector3(0.0, 0.03, 0.0)
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.18)
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring.material_override = ring_mat
	add_child(ring)

	var label := Label3D.new()
	label.text = str(index + 1)
	label.font_size = 96
	label.pixel_size = 0.01
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(0.0, 4.6, 0.0)
	add_child(label)

	refresh()


func refresh() -> void:
	if progress >= 0.999:
		owner_team = Team.WHITE
	elif progress <= -0.999:
		owner_team = Team.YELLOW
	else:
		owner_team = Team.NEUTRAL
	if cloth_mat:
		cloth_mat.albedo_color = Team.color_of(owner_team)
