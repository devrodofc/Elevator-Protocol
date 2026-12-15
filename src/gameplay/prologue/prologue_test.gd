extends SceneTree
## Teste isolado do prólogo (E1):
## godot --headless --fixed-fps 60 --path . -s res://src/gameplay/prologue/prologue_test.gd

const Lines = preload("res://src/gameplay/prologue/prologue_lines.gd")
const Pro = preload("res://src/gameplay/prologue/prologue.gd")
const ROTEIRO := "res://docs/game-design/Elevator_Protocol_Roteiro_v4_1.md"
const RECEPTION_3D := "res://src/gameplay/reception_25d/scripts/reception_3d.gd"
const BASE_SCENE := "res://src/gameplay/reception_25d/scenes/reception.tscn"

var checks := 0
var failures := 0


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FALHA: ", label)


func _initialize() -> void:
	_texts_match_script()
	_final_pose_matches_tutorial()
	await _plays_to_end()
	await _skip_ends_smoothly()
	print("PROLOGUE_E1_RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _texts_match_script() -> void:
	var file := FileAccess.open(ROTEIRO, FileAccess.READ)
	var lines := file.get_as_text().split("\n")
	var quoted: Array[String] = []
	# Prólogo: linhas 139-258 do roteiro (índice base 0: 138-257).
	for i in range(138, mini(258, lines.size())):
		var line := lines[i].strip_edges()
		if line.begins_with("> \"") and line.ends_with("\""):
			quoted.append(line.substr(3, line.length() - 4))
	var ours := Lines.spoken_texts()
	check(quoted.size() == 22, "roteiro: 22 falas/pensamentos no prólogo (%d)" % quoted.size())
	check(ours == quoted, "textos idênticos ao roteiro")


func _final_pose_matches_tutorial() -> void:
	var code := FileAccess.open(RECEPTION_3D, FileAccess.READ).get_as_text()
	var position_ok := code.contains("const CAMERA_POSITION := Vector3(0.0, 1.62, 2.4)")
	check(position_ok, "posição de jogo do tutorial inalterada")
	var pitch_ok := code.contains("const CAMERA_PITCH_DEG: float = -14.0")
	check(pitch_ok, "pitch de jogo do tutorial inalterado")
	var packed: PackedScene = load(BASE_SCENE)
	var room := packed.instantiate()
	var cam := room.get_node("RoomViewport/Room/ReceptionCamera") as Camera3D
	var fov: float = cam.fov
	room.free()
	check(is_equal_approx(fov, Pro.FINAL_CAMERA_FOV), "fov da base = prólogo (%s)" % fov)
	check(Pro.FINAL_CAMERA_POSITION == Vector3(0.0, 1.62, 2.4), "pose final do prólogo = jogo")


func _spawn() -> Node:
	var packed: PackedScene = load("res://src/gameplay/prologue/prologue.tscn")
	var node = packed.instantiate()
	node.time_scale = 100.0
	root.add_child(node)
	return node


func _plays_to_end() -> void:
	var node: Node = _spawn()
	var count := [0]
	node.prologue_finished.connect(func() -> void: count[0] += 1)
	var frames := 0
	while not node.finished and frames < 3000:
		await process_frame
		frames += 1
	await process_frame
	check(node.finished and count[0] == 1, "prologue_finished emitido uma vez ao terminar")
	check(node.camera.is_current(), "câmera do prólogo ativa")
	node.queue_free()
	await process_frame


func _skip_ends_smoothly() -> void:
	var node: Node = _spawn()
	var count := [0]
	node.prologue_finished.connect(func() -> void: count[0] += 1)
	await create_timer(0.05).timeout
	node.skip()
	node.skip()
	check(not node.finished, "pular escurece antes de emitir (não é corte seco)")
	var frames := 0
	while not node.finished and frames < 600:
		await process_frame
		frames += 1
	await process_frame
	check(node.finished and count[0] == 1, "Esc emite prologue_finished uma vez")
	node.queue_free()
	await process_frame
