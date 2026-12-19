extends SceneTree
## Run with --headless --fixed-fps 60 --path <project>
##   -s res://src/gameplay/prologue/prologue_old_chairs_test.gd
## As cadeiras azuis antigas (waiting_chair.tscn: Chair01–04) não aparecem mais na cena final do
## prólogo nem na recepção do Dia 1; só ficam as cadeiras novas do Decor (ChairSouth/ChairNorth).

const OLD_CHAIR := "res://src/gameplay/reception_25d/scenes/waiting_chair.tscn"
const OLD_UPHOLSTERY := Color(0.12, 0.28, 0.31, 1)
const RECEPTION_3D := "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
const GAME := "res://src/gameplay/reception_25d/scripts/reception_3d.gd"

var checks := 0
var failures := 0


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FALHA: ", label)


func _initialize() -> void:
	root.get_node("Locale").call_deferred("apply_language", "pt_BR")
	call_deferred("_run")


## Nós visíveis que sejam as cadeiras antigas: por nome (Chair01–04), por cena de origem ou pelo
## estofado azul da cena antiga.
func _old_chairs(room: Node) -> Array[String]:
	var found: Array[String] = []
	for node in room.find_children("*", "", true, false):
		if not (node is Node3D) or not (node as Node3D).is_visible_in_tree():
			continue
		var is_old := node.name.begins_with("Chair0") or node.scene_file_path == OLD_CHAIR
		if node is MeshInstance3D:
			var material := (node as MeshInstance3D).mesh.surface_get_material(0) if (node as MeshInstance3D).mesh else null
			var standard := material as StandardMaterial3D
			if standard == null and (node as MeshInstance3D).mesh != null:
				standard = (node as MeshInstance3D).mesh.get("material") as StandardMaterial3D
			if standard != null and standard.albedo_color.is_equal_approx(OLD_UPHOLSTERY):
				is_old = true
		if is_old:
			found.append(str(room.get_path_to(node)))
	return found


func _run() -> void:
	# Cena final do prólogo (a recepção escura que acende).
	var prologue: Node = load("res://src/gameplay/prologue/prologue.tscn").instantiate()
	prologue.auto_start = false
	root.add_child(prologue)
	for frame in 3:
		await process_frame
	var prologue_room: Node3D = prologue.lobby["room"]
	var found := _old_chairs(prologue_room)
	_check(found.is_empty(), "prólogo: sem cadeiras azuis antigas %s" % [found])
	_check(prologue_room.get_node("Decor").find_child("ChairSouth", true, false) != null, "prólogo: cadeira nova ChairSouth presente")
	_check(prologue_room.get_node("Decor").find_child("ChairNorth", true, false) != null, "prólogo: cadeira nova ChairNorth presente")
	prologue.queue_free()
	for frame in 2:
		await process_frame

	# Recepção do Dia 1 (jogo).
	load(GAME)._retry_day = 1
	var game: Node = load(RECEPTION_3D).instantiate()
	root.add_child(game)
	current_scene = game
	game.story.set_process(false)
	for frame in 5:
		await process_frame
	var room: Node3D = game.get_node("RoomViewport/Room")
	found = _old_chairs(room)
	_check(found.is_empty(), "Dia 1: sem cadeiras azuis antigas %s" % [found])
	_check(room.get_node("Decor").find_child("ChairSouth", true, false) != null, "Dia 1: cadeira nova ChairSouth presente")
	_check(room.get_node("Decor").find_child("ChairNorth", true, false) != null, "Dia 1: cadeira nova ChairNorth presente")

	print("OLD_CHAIRS_RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)
