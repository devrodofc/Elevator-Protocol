extends SceneTree
## Run with --headless --fixed-fps 60 --path <project>
##   -s res://src/gameplay/day5/tests/day5_front_door_test.gd
## A porta de entrada do Prólogo (vidro de duas folhas na parede esquerda) existe na recepção do
## Dia 5: mesma posição, escala e malhas, fechada, sem bloquear a parede nem tocar a decoração.

const World := preload("res://src/gameplay/prologue/prologue_world.gd")
const Lobby := preload("res://src/gameplay/prologue/prologue_lobby.gd")
const DAY5 := "res://src/gameplay/day5/scenes/day5_reception.tscn"
const EPILOGUE := "res://src/gameplay/day5/scenes/day5_epilogue.tscn"

var failures: int = 0
var checks: int = 0


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func _initialize() -> void:
	call_deferred("_run")


func _box(node: Node3D, room: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var box: AABB = room.global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
		out = box if first else out.merge(box)
		first = false
	return out


func _door_checks(scene: Node, label: String) -> void:
	var room: Node3D = scene.room
	var door := room.get_node_or_null("FrontDoor") as Node3D
	_check(door != null, "%s: porta de entrada existe" % label)
	if door == null:
		return
	var left := door.get_node_or_null("DoorLeafLeft") as Node3D
	var right := door.get_node_or_null("DoorLeafRight") as Node3D
	_check(left != null and right != null, "%s: duas folhas" % label)
	if left == null or right == null:
		return
	var at: Vector3 = room.to_local(left.global_position)
	# Posição do Prólogo: folhas fechadas, 1/4 da largura para cada lado de DOOR_Z.
	_check(is_equal_approx(at.x, World.FACADE_FRONT_X - 0.04), "%s: folha esquerda em x" % label)
	_check(
		is_equal_approx(at.z, World.DOOR_Z - World.DOOR_WIDTH * 0.25),
		"%s: folha esquerda fechada em z (%.2f)" % [label, at.z]
	)
	var at_right: Vector3 = room.to_local(right.global_position)
	_check(
		is_equal_approx(at_right.z, World.DOOR_Z + World.DOOR_WIDTH * 0.25),
		"%s: folha direita fechada em z" % label
	)
	var whole := _box(door, room)
	var frame := AABB()
	var posts: Array = []
	for part: MeshInstance3D in door.find_children("*", "MeshInstance3D", false, false):
		var size := (part.mesh as BoxMesh).size
		if is_equal_approx(size.y, World.DOOR_HEIGHT + 0.05) and is_equal_approx(size.x, 0.10):
			posts.append(part)
	_check(posts.size() == 2, "%s: dois batentes" % label)
	_check(door.get_node_or_null("DoorLintel") != null, "%s: verga" % label)
	var glass := (left.get_node("Glass") as MeshInstance3D).mesh as BoxMesh
	_check(
		is_equal_approx(glass.size.y, World.DOOR_HEIGHT), "%s: altura da porta %.2f" % [label, glass.size.y]
	)
	frame = whole
	_check(
		frame.size.z >= World.DOOR_WIDTH and frame.end.y >= World.GROUND_Y + World.DOOR_HEIGHT,
		"%s: vão de %.2f m x %.2f m" % [label, frame.size.z, frame.end.y]
	)
	# O vão está recortado na parede esquerda, fora das janelas.
	var cut := room.get_node_or_null("Structure/WindowWall") as MeshInstance3D
	_check(cut != null, "%s: parede recortada" % label)
	_check(room.get_node("Structure").find_children("WindowWall*", "", false, false).size() == 1,
		"%s: um único recorte de parede" % label)
	# Sem colisão própria: a parede esquerda segue sendo o colisor; a porta fechada não bloqueia
	# nada além dela.
	_check(door.find_children("*", "CollisionObject3D", true, false).is_empty(),
		"%s: porta sem corpo de colisão próprio" % label)
	# Não sobrepõe a decoração nem o resto da sala (soleira e escada incluídas).
	var entry := _box(room.get_node("EntryStairs"), room)
	var blockers: Array[Node] = []
	for path in ["Decor/Seating", "Decor/Plants", "Decor/Posters", "ReceptionDesk", "Elevators", "Entrances"]:
		blockers.append(room.get_node(path))
	var overlap := false
	for node in blockers:
		for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			if not mesh.is_visible_in_tree() or mesh.mesh == null:
				continue
			var box: AABB = room.global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
			if box.intersects(entry) or box.intersects(whole):
				overlap = true
				push_error("%s: sobreposição com %s" % [label, mesh.get_path()])
	_check(not overlap, "%s: porta e escada fora da decoração, mesa e elevadores" % label)
	# O caminho da jogadora: nenhuma das rotas de circulação toca a escada.
	var stairs := Rect2(entry.position.x, entry.position.z, entry.size.x, entry.size.z)
	for route: Array in [
		[Vector2(0, 1.2), Vector2(0, -1.5), Vector2(3.6, -9.4), Vector2(3.6, -11.0)],
		[Vector2(0, -1.5), Vector2(6.2, -8.6), Vector2(8.0, -8.6)],
		[Vector2(-3.0, 4.5), Vector2(3.0, 4.5), Vector2(3.0, -1.5)],
	]:
		for k in range(route.size() - 1):
			_check(not _segment_hits(route[k], route[k + 1], stairs.grow(0.45)),
				"%s: rota fora da escada de entrada" % label)


func _segment_hits(a: Vector2, b: Vector2, rect: Rect2) -> bool:
	for i in 101:
		if rect.has_point(a.lerp(b, i / 100.0)):
			return true
	return false


func _run() -> void:
	TranslationServer.set_locale("pt_BR")
	var scene: Node = load(DAY5).instantiate()
	root.add_child(scene)
	current_scene = scene
	for frame in 5:
		await process_frame
	_door_checks(scene, "Dia 5")
	# A parede esquerda continua bloqueando o corpo: o colisor cobre a parede inteira em x.
	var wall_blocked := false
	for shape: CollisionShape3D in scene.colliders.find_children("*", "CollisionShape3D", false, false):
		var box := shape.shape as BoxShape3D
		if box and absf(shape.position.x - (-7.5)) < 0.15 and box.size.z > 10.0:
			wall_blocked = true
	_check(wall_blocked, "Colisor da parede esquerda mantido sob a porta")
	scene.queue_free()
	for frame in 5:
		await process_frame
	print("DAY5_FRONT_DOOR_RESULT checks=", checks, " failures=", failures)
	quit(1 if failures else 0)
