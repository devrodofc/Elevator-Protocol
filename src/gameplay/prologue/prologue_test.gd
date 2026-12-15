extends SceneTree
## Teste isolado do prólogo (E1):
## godot --headless --fixed-fps 60 --path . -s res://src/gameplay/prologue/prologue_test.gd

const Lines = preload("res://src/gameplay/prologue/prologue_lines.gd")
const Pro = preload("res://src/gameplay/prologue/prologue.gd")
const ROTEIRO := "res://docs/game-design/Elevator_Protocol_Roteiro_v4_1.md"
const RECEPTION_3D := "res://src/gameplay/reception_25d/scripts/reception_3d.gd"
const World = preload("res://src/gameplay/prologue/prologue_world.gd")
const PrologueLinesAlias = preload("res://src/gameplay/prologue/prologue_lines.gd")
const Cast = preload("res://src/gameplay/prologue/prologue_cast.gd")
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
	await _street_and_facade()
	await _walk_and_phone()
	print("PROLOGUE_E2_RESULT checks=%d failures=%d" % [checks, failures])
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


func _spawn_manual() -> Node:
	var packed: PackedScene = load("res://src/gameplay/prologue/prologue.tscn")
	var node: Node = packed.instantiate()
	node.auto_start = false
	root.add_child(node)
	return node


func _street_and_facade() -> void:
	var node := _spawn_manual()
	await process_frame
	var w: Dictionary = node.world
	check(w["exterior"] != null and w["facade"] != null, "exterior reaproveitado e fachada criados")
	check(w["exterior"].scene_file_path.ends_with("reception_exterior.tscn"), "exterior = cena existente")
	var ped: Node = w["pedestrians"]
	check(ped.looks.size() == 6, "6 pedestres provisórios (%d)" % ped.looks.size())
	var no_marta := true
	var heights_ok := true
	for look in ped.looks:
		var anim = look.animation_profile()
		if anim == null or String(anim.resource_path).contains("marta"):
			no_marta = false
			continue
		var used: int = anim.front_idle.get_image().get_used_rect().size.y if anim.front_idle else 0
		if used > 0 and absf(used * look.pixel_size - Cast.FIGURE_HEIGHT) > 0.15:
			heights_ok = false
	check(no_marta, "pedestres têm PAPER e a Marta fica fora")
	check(heights_ok, "altura das figuras ~1,73 m")
	check(ped.fixed_route == Vector2(-23, 68), "rota fixa do exterior preservada")
	# Pedestres e carros andam sozinhos.
	for i in 400:
		await process_frame
	var walkers := 0
	for child in ped.get_children():
		if child is Node3D and child.visible:
			walkers += 1
	check(walkers >= 2, "há pedestres visíveis na rua (%d)" % walkers)
	var cars := 0
	for child in w["traffic"].get_children():
		if child is Node3D and child.visible:
			cars += 1
	check(cars >= 1, "há carros visíveis na rua (%d)" % cars)
	# Fachada: porta no vão, toldo acima da porta, janelas.
	var facade: Node = w["facade"]
	check(World.DOOR_Z > World.FACADE_Z_MIN + 1.5 and World.DOOR_Z < World.FACADE_Z_MAX - 1.5,
		"porta dentro da fachada")
	check(3.0 > World.DOOR_HEIGHT + 0.3, "toldo (3,0 m) acima da porta (2,5 m)")
	var windows := 0
	for child in facade.get_children():
		if String(child.scene_file_path).contains("enterprise_office_window"):
			windows += 1
	check(windows == World.GROUND_WINDOW_Z.size() + 2 * World.UPPER_WINDOW_Z.size(),
		"janelas da fachada (%d)" % windows)
	node.queue_free()
	await process_frame


func _walk_and_phone() -> void:
	var node := _spawn_manual()
	await process_frame
	var walk = node.walk
	var cam: Camera3D = node.camera
	# Alturas e distâncias calculadas.
	check(is_equal_approx(World.GROUND_Y, 0.68), "topo da calçada 0,68 m")
	check(is_equal_approx(World.eye_y(), 2.23), "olhos a 2,23 m (0,68 + 1,55)")
	var lane := World.walk_lane_x()
	var sidewalk := World.near_sidewalk_x_range()
	check(lane > sidewalk.x + 0.4 and lane < sidewalk.y, "caminhada sobre a calçada, >0,4 m do meio-fio")
	var ped_x: float = World.STREET_ORIGIN_X + World.PEDESTRIAN_LANE_LOCAL_Z
	check(absf(ped_x - lane) > 1.0, "pedestres passam a >1 m da protagonista")
	check(walk.start_z > World.STREET_Z_MIN and walk.start_z < World.STREET_Z_MAX, "início dentro da rua")
	# Ritmo: o trecho A dura o fade + as legendas de P-01; a velocidade é constante.
	var p01 := PrologueLinesAlias.scene_seconds(0)
	check(is_equal_approx(walk.seconds_a, PrologueLinesAlias.FADE_IN + p01), "trecho A = fade + P-01")
	var speed_a: float = (walk.A_END_Z - walk.start_z) / walk.seconds_a
	check(is_equal_approx(speed_a, walk.SPEED), "velocidade em A = %.2f m/s" % speed_a)
	var b_len: float = Vector2(walk.STOP_X - lane, walk.STOP_Z - walk.A_END_Z).length()
	var speed_b: float = b_len / walk.seconds_b
	check(absf(speed_b - walk.SPEED) < 0.25 * walk.SPEED, "velocidade média em B ~ A (%.2f)" % speed_b)
	check(walk.seconds_phone_away > 0.0 and walk.seconds_phone_away < walk.seconds_a, "celular guardado dentro de A")
	# Pose inicial e final.
	node._apply_walk(0.0)
	check(absf(cam.global_position.y - World.eye_y()) <= walk.BOB_VERTICAL + 0.001, "câmera na altura dos olhos")
	node._apply_walk(walk.end_time())
	var stop: Vector3 = node.rig.global_position
	check(absf(stop.x - walk.STOP_X) < 0.01 and absf(stop.z - walk.STOP_Z) < 0.01, "para diante da porta")
	var gap: float = absf(World.FACADE_FRONT_X - stop.x)
	check(gap > 2.0 and gap < 2.5, "a %.2f m da fachada" % gap)
	var look_dir: Vector3 = -cam.global_transform.basis.z
	check(look_dir.dot(Vector3.RIGHT) > 0.999, "olha para a fachada (+X)")
	check(stop.x < World.FACADE_FRONT_X - World.AWNING_DEPTH, "antes do toldo")
	# Balanço: some na chegada.
	var bob_end: Vector3 = walk.bob_at(walk.end_time())
	check(bob_end.length() < 0.0001, "balanço zerado ao parar")
	var bob_mid: Vector3 = walk.bob_at(10.0)
	check(bob_mid.length() > 0.005, "balanço presente andando")
	# Celular: medidas, enquadramento e ganchos.
	var phone: Node3D = node.phone
	phone.raise_amount = 1.0
	check(phone.visible and cam.is_position_in_frustum(phone.global_position), "celular lido dentro do quadro")
	check(is_equal_approx(phone.BODY_SIZE.y, 0.15), "celular com 15 cm")
	phone.raise_amount = 0.0
	check(not phone.visible, "celular guardado fica invisível")
	node.time_scale = 100.0
	await node._perform("phone_out")
	await create_timer(0.1).timeout
	check(is_equal_approx(phone.raise_amount, 1.0), "gancho phone_out levanta o celular")
	await node._perform("phone_away")
	await create_timer(0.1).timeout
	check(is_equal_approx(phone.raise_amount, 0.0), "gancho phone_away guarda o celular")
	node.queue_free()
	await process_frame
