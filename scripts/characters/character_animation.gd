extends RefCounted
## Процедурная анимация скелета (имена костей из ТЗ). Не требует клипов в GLB.
## Состояния: IDLE, WALK, RUN, JUMP, LAND, TURN_LEFT, TURN_RIGHT, CAPTURE, VICTORY, DEFEAT.
## Углы в радианах, оси локальные для кости. Вперёд модели = +Z, влево = +X.
## Знаки: rot.x < 0 -- нога/рука уходит вперёд; rot.x > 0 -- назад.

const BONES := [
	"Hips", "Spine", "Spine1", "Chest", "Neck", "Head",
	"LeftShoulder", "LeftUpperArm", "LeftLowerArm", "LeftHand",
	"RightShoulder", "RightUpperArm", "RightLowerArm", "RightHand",
	"LeftUpperLeg", "LeftLowerLeg", "LeftFoot",
	"RightUpperLeg", "RightLowerLeg", "RightFoot",
]

var skel: Skeleton3D
var bone_ids := {}
var cur := {}
var phase := 0.0


func _init(skeleton: Skeleton3D) -> void:
	skel = skeleton
	for n in BONES:
		var id := skel.find_bone(n)
		if id >= 0:
			bone_ids[n] = id
			cur[n] = Vector3.ZERO


func update(delta: float, state: String, speed_ratio: float) -> void:
	phase += delta * TAU * (1.1 + 2.0 * speed_ratio)
	var target := _targets(state, speed_ratio)
	var k := clampf(12.0 * delta, 0.0, 1.0)
	for n in bone_ids.keys():
		var goal: Vector3 = target.get(n, Vector3.ZERO)
		var now: Vector3 = cur[n]
		now = now.lerp(goal, k)
		cur[n] = now
		skel.set_bone_pose_rotation(bone_ids[n], Basis.from_euler(now).get_rotation_quaternion())


func _targets(state: String, s: float) -> Dictionary:
	var t := {}
	var sp := sin(phase)
	var cs := cos(phase)
	match state:
		"WALK", "RUN":
			var amp := lerpf(0.30, 0.75, s)
			var arm := lerpf(0.20, 0.65, s)
			var knee := lerpf(0.20, 0.95, s)
			t["LeftUpperLeg"] = Vector3(-sp * amp, 0.0, 0.0)
			t["RightUpperLeg"] = Vector3(sp * amp, 0.0, 0.0)
			t["LeftLowerLeg"] = Vector3(maxf(0.0, cs) * knee, 0.0, 0.0)
			t["RightLowerLeg"] = Vector3(maxf(0.0, -cs) * knee, 0.0, 0.0)
			t["LeftUpperArm"] = Vector3(sp * arm, 0.0, 0.0)
			t["RightUpperArm"] = Vector3(-sp * arm, 0.0, 0.0)
			t["LeftLowerArm"] = Vector3(-0.7, 0.0, 0.0)
			t["RightLowerArm"] = Vector3(-0.7, 0.0, 0.0)
			t["Spine"] = Vector3(0.12 if state == "RUN" else 0.03, 0.0, 0.0)
		"JUMP":
			t["LeftUpperLeg"] = Vector3(-0.5, 0.0, 0.0)
			t["RightUpperLeg"] = Vector3(-0.5, 0.0, 0.0)
			t["LeftLowerLeg"] = Vector3(0.8, 0.0, 0.0)
			t["RightLowerLeg"] = Vector3(0.8, 0.0, 0.0)
			t["LeftUpperArm"] = Vector3(-1.2, 0.0, 0.0)
			t["RightUpperArm"] = Vector3(-1.2, 0.0, 0.0)
		"LAND":
			t["LeftUpperLeg"] = Vector3(-0.35, 0.0, 0.0)
			t["RightUpperLeg"] = Vector3(-0.35, 0.0, 0.0)
			t["LeftLowerLeg"] = Vector3(0.9, 0.0, 0.0)
			t["RightLowerLeg"] = Vector3(0.9, 0.0, 0.0)
			t["Spine"] = Vector3(0.15, 0.0, 0.0)
		"TURN_LEFT":
			t["Spine"] = Vector3(0.0, 0.25, 0.0)
		"TURN_RIGHT":
			t["Spine"] = Vector3(0.0, -0.25, 0.0)
		"CAPTURE":
			t["LeftUpperArm"] = Vector3(-0.7, 0.0, 0.0)
			t["RightUpperArm"] = Vector3(-0.7, 0.0, 0.0)
			t["LeftLowerArm"] = Vector3(-1.1, 0.0, 0.0)
			t["RightLowerArm"] = Vector3(-1.1, 0.0, 0.0)
		"VICTORY":
			t["LeftUpperArm"] = Vector3(0.0, 0.0, 2.7)
			t["RightUpperArm"] = Vector3(0.0, 0.0, -2.7)
		"DEFEAT":
			t["Head"] = Vector3(0.5, 0.0, 0.0)
			t["Spine"] = Vector3(0.25, 0.0, 0.0)
		_:
			# IDLE: лёгкое дыхание
			t["Spine"] = Vector3(sin(phase * 0.4) * 0.02, 0.0, 0.0)
	return t
