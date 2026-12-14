extends RefCounted
## Загрузка моделей: сначала риг из assets/characters/rigged, иначе исходный GLB (без скелета).


static func load_model(base_name: String) -> PackedScene:
	var rigged := "res://assets/characters/rigged/%s.glb" % base_name
	var plain := "res://assets/characters/%s.glb" % base_name
	if ResourceLoader.exists(rigged):
		return load(rigged) as PackedScene
	if ResourceLoader.exists(plain):
		push_warning("Нет риггинга для %s: запусти tools/rig_characters.py. Модель будет без скелета." % base_name)
		return load(plain) as PackedScene
	push_error("Модель не найдена: " + base_name)
	return null


static func find_skeleton(root: Node) -> Skeleton3D:
	if root is Skeleton3D:
		return root as Skeleton3D
	for c in root.get_children():
		var s := find_skeleton(c)
		if s != null:
			return s
	return null
