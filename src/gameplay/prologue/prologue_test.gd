extends SceneTree
## Teste isolado do prólogo (E1 a E5):
## godot --headless --fixed-fps 60 --path . -s res://src/gameplay/prologue/prologue_test.gd

const Lines = preload("res://src/gameplay/prologue/prologue_lines.gd")
const Pro = preload("res://src/gameplay/prologue/prologue.gd")
const ROTEIRO := "res://docs/game-design/Elevator_Protocol_Roteiro_v4_1.md"
const RECEPTION_3D := "res://src/gameplay/reception_25d/scripts/reception_3d.gd"
const World = preload("res://src/gameplay/prologue/prologue_world.gd")
const PrologueLinesAlias = preload("res://src/gameplay/prologue/prologue_lines.gd")
const Cast = preload("res://src/gameplay/prologue/prologue_cast.gd")
const Lobby = preload("res://src/gameplay/prologue/prologue_lobby.gd")
const Walk = preload("res://src/gameplay/prologue/prologue_walk.gd")
const BASE_SCENE := "res://src/gameplay/reception_25d/scenes/reception.tscn"

var checks := 0
var failures := 0


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FALHA: ", label)


func _initialize() -> void:
	# Os asserts comparam texto em português: pt_BR só nesta execução, sem gravar preferências.
	# Adiado: o _ready do Locale roda depois de _initialize e aplicaria o idioma salvo.
	root.get_node("Locale").call_deferred("apply_language", "pt_BR")
	call_deferred("_run")


func _run() -> void:
	_texts_match_script()
	_final_pose_matches_tutorial()
	await _plays_to_end()
	await _manual_dialogue()
	await _thoughts_by_time()
	await _marta_click_and_space()
	await _skip_ends_smoothly()
	await _street_and_facade()
	await _walk_and_phone()
	await _lobby_and_sit()
	await _city()
	await _obstacles()
	await _door_geometry()
	await _facade_support()
	await _lobby_ground()
	await _lobby_side_doors()
	await _desk_and_marta()
	await _audio_hooks()
	_pace()
	await _head_turn()
	await _phone_framing()
	await _single_music()
	await _menu_look()
	print("PROLOGUE_E5_RESULT checks=%d failures=%d" % [checks, failures])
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


## `reader`: simula o jogador, que aperta a seta direita a cada 10 quadros com uma fala aberta.
func _spawn(reader := true) -> Node:
	var packed: PackedScene = load("res://src/gameplay/prologue/prologue.tscn")
	var node = packed.instantiate()
	node.time_scale = 100.0
	root.add_child(node)
	if reader:
		var timer := Node.new()
		var frames := [0]
		var tick := func() -> void:
			frames[0] += 1
			if frames[0] % 10 == 0 and node._line < node._lines.size():
				_press(&"ui_right")
		process_frame.connect(tick)
		timer.tree_exiting.connect(func() -> void: process_frame.disconnect(tick))
		node.add_child(timer)
	return node


func _press(action: StringName) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		root.push_input(event)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


## Legendas por tempo, balões da Marta manuais: a cena não espera a leitura, as legendas de
## pensamento saem sozinhas até a Marta falar, a fala dela e os pensamentos seguintes esperam o
## jogador e o fim espera o último balão.
func _manual_dialogue() -> void:
	var node: Node = _spawn(false)
	var count := [0]
	node.prologue_finished.connect(func() -> void: count[0] += 1)
	var texts := Lines.spoken_texts()
	var frames := 0
	while node._lines.size() < texts.size() and frames < 6000:
		await process_frame
		frames += 1
	var arrived: Array[String] = []
	for line: Dictionary in node._lines:
		arrived.append(line["text"])
	check(arrived == texts, "sem leitura, as 22 falas entram na fila, na ordem")
	check(node.walk_time > node.walk.t_f, "a caminhada seguiu até sentar com o balão aberto")
	check(node.marta.ground.visible, "a virada da câmera e a Marta não esperam a leitura")
	var first_marta := -1
	for i in node._lines.size():
		if node._lines[i]["kind"] == Lines.MARTA:
			first_marta = i
			break
	await _frames(300)
	var label: Label = node._subtitles._label
	var dialogue: CanvasLayer = node.marta.paper.dialogue
	check(
		node._line == first_marta and node.marta.speaking and dialogue.is_open(),
		"sem tecla, as legendas saem sozinhas até a 1ª fala da Marta, no balão do jogo"
	)
	check(is_zero_approx(label.modulate.a), "legenda apagada enquanto a Marta fala")
	var hint: Label = node.marta.hint
	check(
		hint.visible and dialogue.is_open() and hint.text == "[Espaço/clique] continuar",
		"dica \"[Espaço/clique] continuar\" no primeiro balão da Marta"
	)
	var board: Control = dialogue.get_node("Board")
	var paper = node.marta.paper
	check(
		hint.get_parent() == board
		and not hint.get_rect().intersects(board.get_node("TextLabel").get_rect())
		and not hint.get_rect().intersects(paper._previous_page.get_rect())
		and not hint.get_rect().intersects(paper._next_page.get_rect()),
		"a dica fica no balão sem cobrir o texto nem as setas"
	)
	await _frames(300)
	check(
		node._line == first_marta and node.marta.speaking and dialogue.is_open(),
		"a fala da Marta não avança por tempo"
	)
	check(not node.finished and count[0] == 0, "não termina com falas por dispensar")
	_press(&"ui_left")
	check(
		node._line == first_marta - 1 and label.text == texts[first_marta - 1]
		and not node.marta.speaking,
		"esquerda na Marta: volta à legenda anterior"
	)
	_press(&"ui_right")
	check(node._line == first_marta and node.marta.speaking, "direita: próxima fala")
	_press(&"ui_left")
	_press(&"ui_accept")
	check(node._line == first_marta, "ui_accept (avanço do diálogo do jogo) adianta a legenda")
	_press(&"ui_left")
	frames = 0
	while node._line < first_marta and frames < 60:
		await process_frame
		frames += 1
	check(node._line == first_marta and node.marta.speaking, "legenda revista também sai sozinha")
	check(not dialogue._is_typing(), "fala já vista da Marta volta sem redigitar")
	_press(&"ui_right")
	check(
		node._line == first_marta + 1 and not node.marta.speaking and not dialogue.is_open()
		and label.text == texts[first_marta + 1],
		"pensamento seguinte fecha o balão da Marta"
	)
	check(not node.marta.hint.visible, "a dica some ao passar à fala seguinte")
	_press(&"ui_left")
	check(
		node._line == first_marta and dialogue.is_open() and not dialogue._is_typing(),
		"voltar à Marta: balão reaberto, sem redigitar"
	)
	_press(&"ui_right")
	# Depois da Marta, "QUE SUSTO!" e "De onde ela saiu?!" esperam clique/Espaço, como ela.
	var second_marta := first_marta + 3
	check(
		texts[first_marta + 1] == "QUE SUSTO!" and texts[first_marta + 2] == "De onde ela saiu?!",
		"os dois pensamentos depois da 1ª fala da Marta"
	)
	await _frames(300)
	check(
		node._line == first_marta + 1 and label.text == texts[first_marta + 1]
		and is_equal_approx(label.modulate.a, 1.0) and node._thought_left < 0.0,
		"\"QUE SUSTO!\" não avança por tempo"
	)
	_key(KEY_SPACE)
	check(
		node._line == first_marta + 2 and label.text == texts[first_marta + 2],
		"Espaço avança \"QUE SUSTO!\""
	)
	await _frames(300)
	check(
		node._line == first_marta + 2 and is_equal_approx(label.modulate.a, 1.0)
		and node._thought_left < 0.0,
		"\"De onde ela saiu?!\" não avança por tempo"
	)
	_press(&"ui_left")
	await _frames(300)
	check(node._line == first_marta + 1, "\"QUE SUSTO!\" revisto também espera o jogador")
	_click(Vector2(4.0, 4.0))
	check(node._line == first_marta + 2, "clique avança \"QUE SUSTO!\"")
	_click(Vector2(4.0, 4.0))
	check(
		node._line == second_marta and node._lines[second_marta]["kind"] == Lines.MARTA
		and node.marta.speaking,
		"clique avança \"De onde ela saiu?!\" até a próxima fala da Marta"
	)
	check(dialogue._is_typing(), "fala nova da Marta é digitada")
	check(not node.marta.hint.visible, "os balões seguintes da Marta não mostram a dica")
	_press(&"ui_right")
	check(
		node._line == second_marta and not dialogue._is_typing(),
		"direita durante a digitação só completa o texto"
	)
	_press(&"ui_right")
	check(
		node._line == second_marta + 1 and node.marta.speaking and dialogue._is_typing(),
		"direita: próxima fala da Marta"
	)

	var last: int = texts.size() - 1
	frames = 0
	while node._line < last and frames < 200:
		_press(&"ui_right")
		frames += 1
	await _frames(300)
	check(node._line == last and node.marta.speaking, "último balão permanece na tela")
	check(not node.finished and count[0] == 0, "não termina antes de o último balão ser dispensado")
	frames = 0
	while node._line < texts.size() and frames < 20:
		_press(&"ui_right")
		frames += 1
	check(not node.marta.speaking and not dialogue.is_open(), "último balão dispensado")
	frames = 0
	while not node.finished and frames < 600:
		await process_frame
		frames += 1
	check(node.finished and count[0] == 1, "termina depois do último balão, com um só sinal")
	node.queue_free()
	await process_frame

	# Leitor mais rápido que a cena: dispensa, fica sem balão, e a fala seguinte aparece ao chegar.
	var fast := _spawn_manual()
	await process_frame
	fast.time_scale = 100.0
	fast._say("a")
	_press(&"ui_right")
	check(fast._line == 1 and fast._lines.size() == 1, "dispensar sem próxima: nenhum balão aberto")
	_press(&"ui_right")
	check(fast._line == 1, "direita sem balão aberto não pula fala futura")
	fast._say("b")
	check(
		fast._line == 1 and fast._subtitles._label.text == "b",
		"fala nova aparece se não há balão aberto"
	)
	fast._say("c")
	check(
		fast._line == 1 and fast._subtitles._label.text == "b",
		"fala nova com balão aberto espera na fila"
	)
	await _frames(30)
	fast.queue_free()
	await process_frame


## (a) Legenda de pensamento: fica na tela pelo tempo dela (Lines.beat_seconds) e sai sozinha,
## sem tecla; a seguinte da fila entra no lugar. Espaço adianta a legenda atual.
func _thoughts_by_time() -> void:
	var node := _spawn_manual()
	await process_frame
	var label: Label = node._subtitles._label
	var first: String = Lines.SCENES[0]["beats"][0]["text"]
	var second: String = Lines.SCENES[0]["beats"][1]["text"]
	var seconds := Lines.beat_seconds({"kind": Lines.THOUGHT, "text": first})
	node.time_scale = 1.0
	node._say(first)
	node._say(second)
	# Metade do tempo da legenda, em quadros de 1/60 s (--fixed-fps 60).
	await _frames(int(seconds * 60.0 * 0.5))
	check(node._line == 0 and label.text == first, "legenda fica na tela durante o tempo dela")
	check(is_equal_approx(label.modulate.a, 1.0), "legenda visível no meio do tempo")
	await _frames(int(seconds * 60.0 * 0.5) + 10)
	check(node._line == 1 and label.text == second, "legenda sai sozinha e a seguinte entra")
	var fade_frames := int(Lines.TEXT_FADE * Lines.pace(Lines.THOUGHT) * 60.0) + 5
	await _frames(fade_frames)
	check(is_equal_approx(label.modulate.a, 1.0), "a legenda seguinte aparece por inteiro")
	_key(KEY_SPACE)
	check(node._line == 2 and node._thought_left < 0.0, "Espaço adianta a legenda atual")
	await _frames(fade_frames)
	check(is_zero_approx(label.modulate.a), "sem fala na fila, a legenda some")
	node.time_scale = 100.0
	node._say("c")
	await _frames(10)
	check(node._line == 3 and is_zero_approx(label.modulate.a), "legenda nova também sai sozinha")
	node.queue_free()
	await process_frame


## (b) Fala da Marta: não sai por tempo; clique (em qualquer ponto ou na seta do balão) e Espaço
## completam a digitação, trocam de página e passam à fala seguinte.
func _marta_click_and_space() -> void:
	var node := _spawn_manual()
	await process_frame
	node.walk.t_marta = node.walk.t_f + 2.0
	node.walk_time = node.walk.end_time()
	node._apply_walk(node.walk_time)
	node.marta.appear()
	var long := " ".join([
		Lines.SCENES[2]["beats"][5]["text"], Lines.SCENES[2]["beats"][6]["text"],
		Lines.SCENES[2]["beats"][7]["text"],
	])
	node._say(long, Lines.MARTA)
	node._say("Bom, vamos começar?", Lines.MARTA)
	var dialogue: CanvasLayer = node.marta.paper.dialogue
	await _frames(5)
	check(node.marta.speaking and dialogue._is_typing(), "Marta: fala digitada no balão")
	_click(Vector2(4.0, 4.0))
	check(
		node._line == 0 and not dialogue._is_typing(),
		"clique durante a digitação só completa o texto"
	)
	var pages: int = dialogue._pages.size()
	check(pages > 1, "fala longa da Marta em mais de uma página (%d)" % pages)
	await _frames(400)
	check(node._line == 0 and dialogue.visible_page == 0, "a fala da Marta não avança por tempo")
	var paper = node.marta.paper
	check(
		node.marta.arrow_at(_arrow_center(node, paper._next_page), node._view, node.camera) == 1,
		"a seta → do balão é clicável"
	)
	_click(_arrow_center(node, paper._next_page))
	check(node._line == 0 and dialogue.visible_page == 1, "clique na seta →: próxima página")
	_key(KEY_SPACE)
	_click(_arrow_center(node, paper._previous_page))
	check(node._line == 0 and dialogue.visible_page == 0, "clique na seta ←: página anterior")
	_click(Vector2(4.0, 4.0))
	check(node._line == 0 and dialogue.visible_page == 1, "clique fora das setas: página seguinte")
	var frames := 0
	while dialogue.can_browse(1) and frames < 10:
		_click(Vector2(4.0, 4.0))
		frames += 1
	frames = 0
	while dialogue._is_typing() and frames < 600:
		await process_frame
		frames += 1
	_click(Vector2(4.0, 4.0))
	check(node._line == 1 and node.marta.speaking, "clique na última página: próxima fala")
	_key(KEY_SPACE)
	check(
		node._line == 1 and not dialogue._is_typing(),
		"Espaço durante a digitação só completa o texto"
	)
	await _frames(400)
	check(node._line == 1 and dialogue.is_open(), "a última fala não sai por tempo")
	_key(KEY_SPACE)
	check(
		node._line == 2 and not node.marta.speaking and not dialogue.is_open(),
		"Espaço: fala dispensada"
	)
	node.queue_free()
	await process_frame


## Ponto de tela no centro de uma seta do balão (mesma conta de reception_click_advance_test).
func _arrow_center(node: Node, arrow: Label) -> Vector2:
	var paper = node.marta.paper
	var texel := arrow.get_rect().get_center() - Vector2(paper.viewport.size) * 0.5
	var local: Vector3 = Vector3(texel.x, -texel.y, 0.0) * paper.paper.pixel_size
	var projected: Vector2 = node.camera.unproject_position(paper.paper.to_global(local))
	return node._view.get_global_transform_with_canvas() * projected


func _click(at: Vector2) -> void:
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = at
		event.global_position = at
		root.push_input(event, true)


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)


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
	check(ped.looks.size() == 5, "5 perfis genéricos (%d)" % ped.looks.size())
	check(ped.max_pedestrians == World.PEDESTRIAN_POOL and World.PEDESTRIAN_POOL == 22, "pool de 22 na rota longa")
	var named := ["lucas", "manfredo", "godofredo", "boris", "rodolfo", "tiao", "geraldo", "marta"]
	var anonymous := true
	var directional := 0
	for look in ped.looks:
		var anim = look.animation_profile()
		var paths := String(look.resource_path) + String(anim.resource_path if anim else "")
		var generic := String(look.resource_path).contains("/pedestrians/male_") \
			or String(look.resource_path).contains("/pedestrians/woman_")
		if not generic:
			anonymous = false
		for name_part: String in named:
			if paths.to_lower().contains(name_part):
				anonymous = false
		if anim and anim.front_idle and anim.back_idle and anim.front_walk_01 and anim.front_walk_02 \
				and anim.back_walk_01 and anim.back_walk_02:
			directional += 1
	check(anonymous, "pedestres anônimos: nenhum personagem nomeado da história")
	check(directional == 5, "5 perfis com PAPER frente/costas, parado e andando (npc_male_1/2/3, npc_woman_1/2) (%d)" % directional)
	check(ped.fixed_route == World.route_local_x(), "rota dos pedestres = pontas calculadas")
	var traffic: Node = w["traffic"]
	check(Vector2(traffic.west_end_x, traffic.east_end_x) == World.route_local_x(), "rota dos carros = pontas calculadas")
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
	# Fachada: porta fora das janelas do saguão, toldo acima da porta, andares de cima.
	var facade: Node = w["facade"]
	check(World.DOOR_Z > World.FACADE_Z_MIN + 1.5 and World.DOOR_Z < World.FACADE_Z_MAX - 1.5,
		"porta dentro da fachada")
	var door_edges := [World.DOOR_Z - World.DOOR_WIDTH * 0.5, World.DOOR_Z + World.DOOR_WIDTH * 0.5]
	var free_of_windows := true
	for window in node.lobby["room"].get_node("WaitingArea/Windows").get_children():
		var z: float = window.position.z
		if door_edges[1] > z - 1.35 and door_edges[0] < z + 1.35:
			free_of_windows = false
	check(free_of_windows, "vão da porta não encosta nas janelas do saguão")
	check(facade.get_node_or_null("StreetEnd") == null, "sem parede no fim da rua")
	_company_checks(w["city"])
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
	check(is_equal_approx(walk.t_a, PrologueLinesAlias.FADE_IN + p01), "trecho A = fade + P-01")
	var speed_a: float = (walk.A_END_Z - walk.start_z) / walk.t_a
	check(is_equal_approx(speed_a, walk.SPEED), "velocidade em A = %.2f m/s" % speed_a)
	var b_len: float = Vector2(walk.STOP_X - lane, walk.STOP_Z - walk.A_END_Z).length()
	var speed_b: float = b_len / (walk.t_b - walk.t_a)
	check(absf(speed_b - walk.SPEED) < 0.25 * walk.SPEED, "velocidade média em B ~ A (%.2f)" % speed_b)
	check(walk.t_phone_away > 0.0 and walk.t_phone_away < walk.t_a, "celular guardado dentro de A")
	# Pose inicial e parada diante da porta.
	node._apply_walk(0.0)
	check(absf(cam.global_position.y - World.eye_y()) <= walk.BOB_VERTICAL + 0.001, "câmera na altura dos olhos")
	node._apply_walk(walk.t_b)
	var stop: Vector3 = node.rig.global_position
	check(absf(stop.x - walk.STOP_X) < 0.01 and absf(stop.z - walk.STOP_Z) < 0.01, "para diante da porta")
	var gap: float = absf(World.FACADE_FRONT_X - stop.x)
	check(gap > 2.0 and gap < 2.5, "a %.2f m da fachada" % gap)
	var look_dir: Vector3 = -cam.global_transform.basis.z
	check(look_dir.dot(Vector3.RIGHT) > 0.999, "olha para a fachada (+X)")
	check(stop.x < City.CANOPY_FRONT_X, "antes do toldo")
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


func _lobby_and_sit() -> void:
	var node := _spawn_manual()
	await process_frame
	var walk = node.walk
	var cam: Camera3D = node.camera
	var room: Node3D = node.lobby["room"]
	# Reaproveitamento: o saguão é a cena base, e a escada é calculada pela altura da calçada.
	check(room.get_node_or_null("ReceptionDesk/Countertop") != null, "saguão = reception.tscn (balcão presente)")
	check(room.get_node_or_null("ReceptionCamera") == null, "câmera da base descartada")
	check(not room.get_node("VisitorGround").visible, "visitante de teste da base oculto")
	check(is_equal_approx(Lobby.STAIR_RISER * Lobby.STAIR_STEPS, World.GROUND_Y), "4 degraus somam 0,68 m")
	check(Lobby.STAIR_RISER > 0.15 and Lobby.STAIR_RISER < 0.20, "degrau de %.3f m" % Lobby.STAIR_RISER)
	check(is_equal_approx(Lobby.floor_height(Lobby.STAIR_FOOT_X + 0.2), 0.0), "pé da escada no piso do saguão")
	check(is_equal_approx(Lobby.floor_height(World.FACADE_FRONT_X), World.GROUND_Y), "soleira na altura da calçada")
	# A parede ganhou o vão da porta e manteve as janelas.
	var cut: MeshInstance3D = room.get_node("Structure/WindowWall")
	check(cut != null and cut.mesh != null, "parede esquerda recortada (janelas + porta)")
	# Ritmo: tempos das falas e velocidades.
	var beats: Array = PrologueLinesAlias.SCENES[1]["beats"]
	check(beats[1]["text"] == "enter_building" and beats[4]["text"] == "sit_down", "ganchos de P-02 na ordem")
	check(is_equal_approx(walk.t_b - walk.t_a, PrologueLinesAlias.beat_seconds(beats[0])), "trecho B = fala 'decente'")
	check(is_equal_approx(walk.t_d - walk.t_c, PrologueLinesAlias.beat_seconds(beats[2])), "trecho D = 'Ué...'")
	check(is_equal_approx(walk.t_e - walk.t_d, PrologueLinesAlias.beat_seconds(beats[3])), "trecho E = 'Disseram...'")
	var stairs_speed: float = (Lobby.STAIR_FOOT_X - walk.STOP_X) / walk.enter_seconds
	check(is_equal_approx(stairs_speed, walk.SPEED), "porta e escada ao passo de %.2f m/s" % stairs_speed)
	check(walk.lobby_speed() > 1.0 / Walk.PACE and walk.lobby_speed() < 1.6 / Walk.PACE, "saguão a %.2f m/s" % walk.lobby_speed())
	check(walk.sit_seconds <= 2.0 * Walk.PACE, "puxar e sentar em %.1f s" % walk.sit_seconds)
	# Escada: olhos acompanham o degrau; nunca atravessam piso nem teto.
	var previous_y := 99.0
	var monotone := true
	var min_clear := 99.0
	var t: float = walk.t_b
	while t <= walk.t_c:
		node._apply_walk(t)
		var x: float = node.rig.global_position.x
		var ground := Lobby.floor_height(x)
		min_clear = minf(min_clear, node.rig.global_position.y - ground)
		if node.rig.global_position.y > previous_y + walk.BOB_VERTICAL * 2.0 + 0.001:
			monotone = false
		previous_y = node.rig.global_position.y
		t += 0.02
	check(monotone, "olhos só descem pela escada")
	check(min_clear > World.EYE_HEIGHT - 0.001, "olhos sempre 1,55 m acima do degrau")
	# Porta: fecha, abre ao se aproximar e fecha depois da passagem.
	check(walk.door_open_at(walk.t_b - 0.1) == 0.0, "porta fechada na aproximação")
	var crossing: float = walk.t_b + (World.FACADE_FRONT_X - walk.STOP_X) / walk.SPEED
	check(walk.door_open_at(crossing) > 0.99, "porta aberta na passagem")
	check(walk.door_open_at(walk.t_c + 1.0 * Walk.PACE) == 0.0, "porta fechada depois")
	# Clima: rua na porta de fora, saguão no pé da escada.
	check(walk.interior_at(walk.t_b) == 0.0 and walk.interior_at(walk.t_c) == 1.0, "clima troca na entrada")
	# Pose sentada: exatamente a do tutorial (antes da Marta, sem olhar os documentos).
	node._apply_walk(walk.t_f)
	check(cam.global_position.is_equal_approx(Walk.FINAL_POSITION), "posição final = jogo %s" % cam.global_position)
	var pitch_ok: bool = absf(cam.global_rotation_degrees.x - Walk.FINAL_PITCH_DEG) < 0.01
	check(pitch_ok, "inclinação final = -14° (%.3f)" % cam.global_rotation_degrees.x)
	var forward: Vector3 = -cam.global_transform.basis.z
	check(absf(cam.global_rotation_degrees.y) < 0.01 and absf(cam.global_rotation_degrees.z) < 0.01, "guinada e rolagem finais nulas")
	check(forward.z < -0.9, "olha para o balcão (-Z)")
	check(is_equal_approx(cam.fov, Pro.FINAL_CAMERA_FOV), "fov final = jogo")
	check(node.phone.raise_amount == 0.0, "celular guardado ao sentar")
	check(is_equal_approx(node.lobby["chair"].position.z, Lobby.CHAIR_PULLED_Z), "cadeira puxada ao sentar")
	check(node.world["environment_node"].environment == node.lobby["room_environment"], "ambiente final = o do jogo")
	check(walk.bob_at(walk.t_f).length() < 0.0001, "balanço zerado ao sentar")
	# Altura sentada: a cena termina na pose, mesmo se os olhos passarem por baixo dela antes.
	var lowest := 99.0
	t = walk.t_e
	while t <= walk.t_f:
		lowest = minf(lowest, walk.position_at(t).y)
		t += 0.01
	check(lowest > 1.2 and lowest < World.EYE_HEIGHT, "olhos descem ao sentar até %.2f m" % lowest)
	# O prólogo completo termina com a câmera sentada.
	node.queue_free()
	await process_frame
	var full := _spawn()
	var frames := 0
	while not full.finished and frames < 3000:
		await process_frame
		frames += 1
	check(full.finished, "prólogo completo termina")
	full.queue_free()
	await process_frame


const Desk = preload("res://src/gameplay/prologue/prologue_desk.gd")
const TUTORIAL_3D := "res://src/gameplay/reception_25d/scenes/tutorial_3d.tscn"


## E4: mesa idêntica à do tutorial, Marta no balcão, balão, tranco e pose final.
func _desk_and_marta() -> void:
	var node := _spawn_manual()
	await process_frame
	var room: Node3D = node.lobby["room"]
	var walk = node.walk
	# Mesa: os suportes têm os transforms aprovados do tutorial e o livro e a prancheta estão lá.
	var tutorial: Node = (load(TUTORIAL_3D) as PackedScene).instantiate()
	var tutorial_anchors := tutorial.get_node("RoomViewport/Room/ReceptionDesk/ServiceObjects")
	var anchors := room.get_node("ReceptionDesk/ServiceObjects")
	var same := true
	for rest_name in Desk.REST_NAMES:
		if not (anchors.get_node(rest_name) as Node3D).transform.is_equal_approx(
			(tutorial_anchors.get_node(rest_name) as Node3D).transform
		):
			same = false
	tutorial.free()
	check(same, "6 suportes da mesa = transforms do tutorial")
	var desk: Dictionary = node.lobby["desk"]
	for key in ["book", "clipboard"]:
		var body: Node3D = desk[key]
		check(body.is_inside_tree() and body.is_visible_in_tree(), "%s sobre a mesa" % key)
		check(body.global_position.y > 0.9 and body.global_position.y < 1.2, "%s à altura do balcão" % key)
	check(anchors.get_node("PanelRest").get_child_count() > 0, "painel de botões montado")
	check(anchors.get_node("PhoneRest").get_child_count() > 0, "telefone montado")
	check(anchors.get_node("AlarmRest").get_child_count() > 0, "alarme montado")
	check(room.get_node_or_null("ReceptionDesk/Documents") == null, "sem as folhas soltas antigas")
	# Luz e pós-processamento do Dia 1: o ambiente é o ajustado pelo diretor do jogo.
	var env: Environment = node.lobby["room_environment"]
	check(env.glow_enabled and env.adjustment_enabled, "glow e ajuste de cor do Dia 1")
	check(env.tonemap_mode == Environment.TONE_MAPPER_FILMIC, "tonemap filmic do jogo")
	check(env.fog_enabled and is_equal_approx(env.fog_density, 0.010), "névoa do Dia 1")
	check(node._view.material is ShaderMaterial, "pós-processamento (vinheta e grão) como no jogo")
	# Marta: posição do tutorial (ServicePoint), sprite do jogo, oculta até o surgimento.
	var marta = node.marta
	var service_point: Marker3D = room.get_node("VisitorPositions/ServicePoint")
	check(marta.ground.position.is_equal_approx(service_point.position), "Marta no ServicePoint")
	check(not marta.ground.visible, "Marta oculta antes do surgimento")
	var source_path: String = marta.sprite.source_texture.resource_path
	check(source_path.ends_with("marta_1_frame.png"), "sprite marta_1_frame")
	check(not source_path.contains("bloody"), "sem sprite ensanguentado")
	check(marta.sprite.has_paper_animation(), "animação PAPER da Marta")
	# Câmera: até a Marta surgir, olha os documentos; o tranco volta à pose final.
	check(is_inf(walk.t_marta), "tranco só depois de a Marta surgir")
	node._apply_walk(walk.t_f + walk.GLANCE_RISE + 0.1)
	check(node.camera.global_rotation_degrees.x < Walk.FINAL_PITCH_DEG - 3.0, "olha para baixo, para os documentos")
	walk.t_marta = walk.t_f + 2.0
	var peak := 0.0
	var t: float = walk.t_marta
	while t <= walk.end_time():
		node._apply_walk(t)
		peak = maxf(peak, absf(node.camera.global_rotation_degrees.x - Walk.FINAL_PITCH_DEG))
		t += 0.01
	check(peak > 1.0 and peak < 8.0, "tranco curto e pequeno (%.1f°)" % peak)
	check(walk.JOLT_SECONDS <= 0.6, "tranco de %.1f s" % walk.JOLT_SECONDS)
	node._apply_walk(walk.end_time())
	var cam: Camera3D = node.camera
	check(cam.global_position.is_equal_approx(Walk.FINAL_POSITION), "posição final intacta")
	check(absf(cam.global_rotation_degrees.x - Walk.FINAL_PITCH_DEG) < 0.001, "inclinação final intacta")
	check(absf(cam.global_rotation_degrees.y) < 0.001 and absf(cam.global_rotation_degrees.z) < 0.001, "guinada e rolagem finais nulas")
	node.queue_free()
	await process_frame
	# Execução completa: Marta aparece, fala no balão, a câmera termina na pose do jogo.
	var full := _spawn()
	var seen := {"visible": false, "balloon": false, "pose_at_signal": false}
	full.prologue_finished.connect(
		func() -> void:
			seen["pose_at_signal"] = (
				full.camera.global_position.is_equal_approx(Walk.FINAL_POSITION)
				and absf(full.camera.global_rotation_degrees.x - Walk.FINAL_PITCH_DEG) < 0.001
			)
	)
	var frames := 0
	while not full.finished and frames < 6000:
		await process_frame
		frames += 1
		if full.marta.ground.visible:
			seen["visible"] = true
		if full.marta.paper and full.marta.paper.visible:
			seen["balloon"] = true
	check(full.finished, "prólogo completo termina")
	check(seen["visible"], "Marta apareceu")
	check(seen["balloon"], "balão da Marta exibido")
	check(seen["pose_at_signal"], "câmera na pose do jogo quando prologue_finished é emitido")
	full.queue_free()
	await process_frame


## E5: cada gancho dispara uma vez, na ordem, e só os mapeados tocam. Headless: nada é ouvido,
## o que se verifica é o estado dos players do autoload Audio.
func _audio_hooks() -> void:
	var audio: Node = root.get_node("Audio")
	audio.stop_music()
	audio.stop_loop()
	for player: AudioStreamPlayer in audio._sfx:
		player.stop()
		player.stream = null
	var node := _spawn()
	node.time_scale = 20.0
	var fired: Array[String] = []
	var music_at := {}
	var sounds := {"marta_sfx": false}
	node.audio.hook_fired.connect(
		func(event: String) -> void:
			fired.append(event)
			music_at[event] = audio.current_track()
	)
	var frames := 0
	while not node.finished and frames < 12000:
		await process_frame
		frames += 1
		for player: AudioStreamPlayer in audio._sfx:
			if player.stream != null:
				sounds["marta_sfx"] = true
	check(node.finished, "execução com áudio termina")
	var expected: Array[String] = [
		"street", "steps_sidewalk", "phone_out", "phone_away", "enter_building", "door_open",
		"lobby_music", "steps_stairs", "steps_lobby", "door_close", "sit_down",
		"marta_appears", "settle_camera",
	]
	for event in expected:
		check(fired.count(event) == 1, "gancho %s dispara uma vez" % event)
	check(fired.size() == expected.size(), "nenhum gancho a mais: %s" % [fired])
	check(fired.find("door_open") < fired.find("lobby_music"), "porta abre antes da música")
	check(fired.find("lobby_music") < fired.find("door_close"), "música entra antes de a porta fechar")
	check(fired.find("steps_lobby") < fired.find("marta_appears"), "Marta depois da caminhada")
	check(music_at.get("street") == audio.TRACK_PROLOGO, "rua com a música do prólogo")
	check(music_at.get("door_open") == audio.TRACK_PROLOGO, "porta ainda com a do prólogo")
	check(music_at.get("steps_stairs") == audio.TRACK_DIA1E2, "dentro do prédio: a dos dias 1 e 2")
	check(audio.current_track() == audio.TRACK_DIA1E2,
		"música mapeada = dias 1 e 2 ao entregar ao tutorial")
	check(not sounds["marta_sfx"], "nenhum SFX: passos, porta, celular e Marta silenciosos")
	check(not audio._loop.playing, "nenhum loop de SFX")
	frames = 0
	while audio.is_music_fading() and frames < 600:
		await process_frame
		frames += 1
	check(is_equal_approx(audio._music.volume_db, audio.MUSIC_VOLUME_DB), "volume normal ao entregar ao tutorial")
	node.queue_free()
	await process_frame
	# Mesmo volume para todas as faixas; o Esc não troca nem reinicia a música.
	audio.stop_music()
	var skipped := _spawn_manual()
	await process_frame
	skipped.audio.fire("lobby_music", 1000.0)
	frames = 0
	while audio.is_music_fading() and frames < 600:
		await process_frame
		frames += 1
	check(is_equal_approx(audio._music.volume_db, audio.MUSIC_VOLUME_DB),
		"música no volume único do jogo")
	var position: float = audio._music.get_playback_position()
	skipped.skip()
	frames = 0
	while not skipped.finished and frames < 600:
		await process_frame
		frames += 1
	check(audio.current_track() == audio.TRACK_DIA1E2 and audio._music.playing, "Esc mantém a faixa")
	check(not audio.is_music_stopping(), "Esc não some com a música")
	check(audio._music.get_playback_position() >= position, "Esc não reinicia a faixa")
	skipped.queue_free()
	await process_frame
	audio.stop_music()


## Ajustes pós-teste manual: ritmo, virada da câmera, celular e música única.
func _pace() -> void:
	var p: float = Lines.PACE_SCALE
	check(is_equal_approx(p, 1.75), "PACE_SCALE = 1,75")
	for scene in Lines.SCENES:
		for beat: Dictionary in scene["beats"]:
			if beat["kind"] == "action":
				continue
			var base: float = 0.5 + 0.9 + 0.035 * String(beat["text"]).length()
			var factor: float = p if beat["kind"] == "thought" else 1.0
			check(is_equal_approx(Lines.beat_seconds(beat), base * factor), "tempo de: " + beat["text"])
	check(is_equal_approx(Walk.SPEED, 1.3 / p), "caminhada a 1,3 / PACE_SCALE")
	check(is_equal_approx(Walk.DOOR_SECONDS, 0.7 * p), "porta escalada")
	check(is_equal_approx(Walk.DOOR_CLOSE_DELAY, 0.8 * p), "espera da porta escalada")
	check(is_equal_approx(Walk.PULL_SECONDS, 0.5 * p), "puxar a cadeira escalado")
	check(is_equal_approx(Walk.SIT_SECONDS, 1.1 * p), "sentar escalado")
	check(is_equal_approx(Walk.LOOK_LEG_SECONDS, 1.35 * p), "trecho da virada escalado")
	check(Walk.BOB_VERTICAL == 0.018 and Walk.BOB_SWAY == 0.012 and Walk.BOB_ROLL_DEG == 0.5, "amplitudes do balanço iguais")


## Verdadeiro se existe um plano do frustum que deixa todos os pontos do lado de fora.
func _fully_outside(camera: Camera3D, points: PackedVector3Array) -> bool:
	for plane: Plane in camera.get_frustum():
		var out_count := 0
		for point in points:
			if plane.is_point_over(point):
				out_count += 1
		if out_count == points.size():
			return true
	return false


func _head_turn() -> void:
	var node := _spawn_manual()
	await process_frame
	var walk = node.walk
	var cam: Camera3D = node.camera
	var marta = node.marta
	var points: PackedVector3Array = marta.bounds_points(Walk.FINAL_POSITION)
	check(points.size() >= 16, "sprite e sombra entram no cálculo")
	var min_yaw: float = Walk.min_yaw_out(points, Pro.FINAL_CAMERA_FOV, 16.0 / 9.0)
	print("YAW mínimo=%.2f° usado=%.2f°" % [min_yaw, walk.look_yaw_deg])
	check(is_equal_approx(walk.look_yaw_deg, min_yaw + Walk.LOOK_MARGIN_DEG), "yaw = mínimo + margem")
	node.walk_time = walk.t_f + 4.0
	node._apply_walk(node.walk_time)
	check(not _fully_outside(cam, points), "de frente, o ServicePoint está no quadro")
	walk.t_look = node.walk_time
	walk.t_marta = walk.t_look + 3.0 * Walk.LOOK_LEG_SECONDS
	var early := false
	var appeared_at := -1.0
	var appeared_outside := false
	var min_seen := 0.0
	var max_seen := 0.0
	var max_step := 0.0
	var previous := 0.0
	var frames := 0
	while node.walk_time < walk.t_marta - 0.0001 and frames < 2000:
		node._step_walk(1.0 / 60.0)
		frames += 1
		var yaw: float = walk.look_yaw_deg_at(node.walk_time)
		max_step = maxf(max_step, absf(yaw - previous))
		previous = yaw
		if appeared_at < 0.0:
			min_seen = minf(min_seen, yaw)
			max_seen = maxf(max_seen, yaw)
			if marta.ground.visible:
				appeared_at = node.walk_time
				appeared_outside = _fully_outside(cam, marta.bounds_points(Walk.FINAL_POSITION))
			elif node.walk_time >= walk.appear_time():
				early = true
	check(not early, "Marta não fica pendente depois do extremo")
	check(is_equal_approx(appeared_at, walk.appear_time()), "Marta invisível até o extremo esquerdo")
	check(appeared_outside, "ao aparecer, Marta está fora do frustum (por projeção)")
	check(absf(min_seen + walk.look_yaw_deg) < 0.05, "olhou primeiro para a direita, até o fim")
	check(is_equal_approx(max_seen, walk.look_yaw_deg), "depois para a esquerda, até o fim")
	check(max_step < 2.5, "virada suave (máx. %.2f°/quadro)" % max_step)
	check(marta.ground.visible and not _fully_outside(cam, points), "ao fim da virada, Marta visível no quadro")
	check(absf(walk.look_yaw_deg_at(node.walk_time)) < 0.01, "câmera de volta ao centro")
	node.walk_time = walk.end_time()
	node._apply_walk(node.walk_time)
	check(cam.global_position.is_equal_approx(Walk.FINAL_POSITION), "posição final após a virada")
	check(absf(cam.global_rotation_degrees.x - Walk.FINAL_PITCH_DEG) < 0.001, "pitch final após a virada")
	check(absf(cam.global_rotation_degrees.y) < 0.001, "yaw final após a virada")
	# Um salto de tempo (quadro travado) não a faz surgir diante da câmera.
	marta.ground.hide()
	node.walk_time = walk.t_look
	node._step_walk(999.0)
	check(is_equal_approx(node.walk_time, walk.appear_time()), "salto de tempo para no extremo")
	check(_fully_outside(cam, points), "mesmo com salto, surge fora do frustum")
	node.queue_free()
	await process_frame


func _phone_framing() -> void:
	var node := _spawn_manual()
	await process_frame
	var phone: Node3D = node.phone
	var cam: Camera3D = node.camera
	for part in ["Palm", "Thumb", "Sleeve"]:
		check(phone.get_node_or_null(part) == null, "celular sem " + part)
	check(phone.get_child_count() == 2, "só corpo e tela")
	phone.raise_amount = 1.0
	var size: Vector2 = cam.get_viewport().get_visible_rect().size
	var body: MeshInstance3D = phone.get_node("Body")
	var half: Vector3 = phone.BODY_SIZE * 0.5
	var box := Rect2()
	for i in 4:
		var corner := Vector3(half.x if i & 1 else -half.x, half.y if i & 2 else -half.y, half.z)
		var p: Vector2 = cam.unproject_position(body.global_transform * corner) / size
		box = Rect2(p, Vector2.ZERO) if i == 0 else box.expand(p)
	print("CELULAR no quadro: ", box)
	var px := Rect2(box.position * Vector2(1920, 1080), box.size * Vector2(1920, 1080))
	print("CELULAR px 1920x1080: x %.0f..%.0f  y %.0f..%.0f" % [px.position.x, px.end.x, px.position.y, px.end.y])
	check(absf(box.size.y - 0.46) < 0.005, "corpo ocupa %.1f%% da altura" % (box.size.y * 100.0))
	var body_height: float = box.size.y * phone.BODY_SIZE.y / (
		phone.BODY_SIZE.y * cos(phone.rotation.z) + phone.BODY_SIZE.x * sin(phone.rotation.z)
	)
	check(box.end.y >= 1.0, "borda inferior colada no limite do quadro")
	check(box.end.y - 1.0 <= 0.03 * body_height + 0.0005, "corte de no máximo 3% do corpo")
	check(box.position.x >= 0.0 and box.end.x <= 1.0, "celular dentro do quadro lateralmente")
	check(box.position.y > 0.0, "topo do celular dentro do quadro")
	check(box.position.x > 0.5, "celular na lateral direita")
	check(phone.rotation_degrees.z > 3.0 and phone.rotation_degrees.z < 15.0, "levemente inclinado para o centro")
	var screen: MeshInstance3D = phone.get_node("Screen")
	var material := screen.material_override as StandardMaterial3D
	check(material.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED, "tela sem sombreamento")
	check(material.albedo_texture != null, "tela com o mapa")
	check(screen.global_basis.z.dot(cam.global_basis.z) > 0.99, "tela de frente para a câmera")
	node.queue_free()
	await process_frame


func _music_players_on() -> int:
	var count := 0
	for player: AudioStreamPlayer in root.find_children("*", "AudioStreamPlayer", true, false):
		if player.playing and player.bus == &"Music":
			count += 1
	return count


func _single_music() -> void:
	var audio: Node = root.get_node("Audio")
	var menu: AudioStreamPlayer = root.get_node("MusicMenu")
	menu.play_if_stopped()
	check(audio.current_track() == audio.TRACK_MENU and _music_players_on() == 1,
		"pré-condição: música do menu")
	var node := _spawn()
	node.time_scale = 20.0
	check(audio.current_track() == audio.TRACK_PROLOGO, "ao iniciar, pede a música do prólogo")
	check(_music_players_on() == 1, "ao iniciar, a do menu ainda sumindo (uma só)")
	var state := {"door": false, "before": [], "max": 0}
	node.audio.hook_fired.connect(
		func(event: String) -> void:
			if event == "lobby_music":
				state["door"] = true
	)
	var frames := 0
	while not node.finished and frames < 12000:
		await process_frame
		frames += 1
		var on := _music_players_on()
		state["max"] = maxi(state["max"], on)
		if not state["door"] and not state["before"].has(audio.current_track()):
			state["before"].append(audio.current_track())
	check(node.finished, "execução termina")
	check(state["before"] == [audio.TRACK_PROLOGO],
		"só a do prólogo até cruzar a porta: %s" % [state["before"]])
	check(state["max"] == 1, "nunca duas músicas ao mesmo tempo")
	check(not menu.playing and audio.current_track() != audio.TRACK_MENU,
		"música do menu parada no fim")
	frames = 0
	while audio.is_music_fading() and frames < 600:
		await process_frame
		frames += 1
	check(is_equal_approx(audio._music.volume_db, audio.MUSIC_VOLUME_DB), "volume restaurado no fim")
	node.queue_free()
	await process_frame
	audio.stop_music()
	menu.play_if_stopped()
	var skipped := _spawn()
	skipped.skip()
	frames = 0
	while not skipped.finished and frames < 600:
		await process_frame
		frames += 1
	check(skipped.finished and _music_players_on() == 1, "Esc antes da porta: uma música só")
	check(audio.current_track() == audio.TRACK_PROLOGO, "Esc antes da porta: segue a do prólogo")
	frames = 0
	while audio.is_music_fading() and frames < 600:
		await process_frame
		frames += 1
	check(is_equal_approx(audio._music.volume_db, audio.MUSIC_VOLUME_DB), "Esc: volume normal")
	skipped.queue_free()
	await process_frame
	audio.stop_music()


const City = preload("res://src/gameplay/prologue/prologue_city.gd")


## Prédio do menu: 6 andares acima do saguão, marquise acima da porta, nada dentro do saguão.
func _company_checks(city: Node3D) -> void:
	var scene: Node3D = (load(City.ENTERPRISE) as PackedScene).instantiate()
	var floors := scene.get_node("OfficeFloors").get_children()
	check(floors.size() == 6, "o modelo tem 6 andares")
	var lowest := 999.0
	for window in scene.get_node("OfficeFloors/Floor02").get_children():
		if not String(window.scene_file_path).contains("enterprise_office_window"):
			continue
		for part: MeshInstance3D in window.find_children("*", "MeshInstance3D", true, false):
			var pose: Transform3D = scene.get_node("OfficeFloors").transform \
				* window.get_parent().transform * window.transform * part.transform
			lowest = minf(lowest, (pose * part.mesh.get_aabb()).position.y + World.GROUND_Y)
	check(lowest > World.LOBBY_WALL_TOP_Y, "1º andar de janelas acima da parede do saguão (%.2f)" % lowest)
	var soffit := scene.get_node("MainEntrance/CanopySoffit") as MeshInstance3D
	var underside: float = (soffit.transform * soffit.mesh.get_aabb()).position.y + World.GROUND_Y
	var door_top: float = World.GROUND_Y + World.DOOR_HEIGHT
	check(underside > door_top + 0.3, "marquise (%.2f m) acima da porta (%.2f m) + 0,3" % [underside, door_top])
	scene.free()
	var company := city.get_node("Company") as MeshInstance3D
	var top: float = (company.transform * company.mesh.get_aabb()).end.y
	check(top > World.GROUND_Y + 19.0, "os 6 andares estão na malha fundida (topo %.1f m)" % top)
	var inside := 0
	for surface in company.mesh.get_surface_count():
		var vertices: PackedVector3Array = company.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
		for vertex in vertices:
			if City.LOBBY_VOLUME.grow(-0.02).has_point(company.transform * vertex):
				inside += 1
	check(inside == 0, "nada do prédio dentro do saguão (%d vértices)" % inside)
	for part_name in ["CompanyCore", "CompanySpandrel"]:
		var part := city.get_node(part_name) as MeshInstance3D
		check(not (part.transform * part.mesh.get_aabb()).intersects(City.LOBBY_VOLUME), part_name + " fora do saguão")


func _city() -> void:
	var node := _spawn_manual()
	await process_frame
	var city: Node3D = node.world["city"]
	var walk = node.walk
	# Rua longa, nos dois sentidos, sem nada atravessado nela.
	var asphalt := city.get_node("Asphalt") as MeshInstance3D
	var road: AABB = asphalt.transform * asphalt.mesh.get_aabb()
	check(road.position.z < City.CAMERA_Z_MIN - City.FOG_END, "pista continua além da névoa atrás")
	check(road.end.z > City.CAMERA_Z_MAX + City.FOG_END, "pista continua além da névoa à frente")
	var corridor := AABB(Vector3(-19.6, 0.9, -200.0), Vector3(5.6, 2.0, 360.0))
	var blocking: Array[String] = []
	for part: MeshInstance3D in city.find_children("*", "MeshInstance3D", true, false):
		if (part.transform * part.mesh.get_aabb()).intersects(corridor):
			blocking.append(String(part.name))
	check(blocking.is_empty(), "nenhuma parede atravessando a pista: %s" % [blocking])
	var plaza := city.get_node("Plaza") as MeshInstance3D
	var plaza_box: AABB = plaza.transform * plaza.mesh.get_aabb()
	check(plaza_box.end.x < City.STREET_X, "pracinha do outro lado da rua")
	# Névoa do prólogo e LOD.
	var env: Environment = node.world["environment"]
	check(env.fog_mode == Environment.FOG_MODE_DEPTH, "névoa por profundidade")
	check(env.fog_depth_begin == City.FOG_BEGIN and env.fog_depth_end == City.FOG_END, "névoa de 50 a 240 m")
	check(is_equal_approx(env.fog_depth_curve, City.FOG_CURVE) and env.fog_density == 1.0, "névoa total no fim")
	check(City.fog_transmittance(100.0) > 0.85, "névoa fraca: mais de 85%% passa a 100 m (%.2f)" % City.fog_transmittance(100.0))
	check(World.SPAWN_DISTANCE > City.FOG_END, "spawn além do fim da névoa")
	check(node.camera.far > City.FOG_END + 50.0, "plano far além do fim da névoa")
	check(road.position.z < World.ROUTE_Z_MIN and road.end.z > World.ROUTE_Z_MAX, "há pista sob os dois pontos de spawn")
	check(env.background_mode == Environment.BG_SKY, "céu por shader")
	var clouds: ShaderMaterial = env.sky.sky_material
	check(clouds.shader.resource_path == "res://src/ui/menus/assets/menu_urban_clouds.gdshader", "shader de nuvens da tela inicial")
	check(clouds.resource_path.is_empty(), "material de nuvens é do prólogo, não o do menu")
	check(clouds.get_shader_parameter(&"horizon_color") == World.SKY, "horizonte no cinza da névoa")
	node._apply_walk(5.0)
	check(is_equal_approx(clouds.get_shader_parameter(&"cloud_time"), 5.0), "nuvens andam com o tempo")
	check(City.fog_transmittance(World.SPAWN_DISTANCE) == 0.0, "transmitância 0 na distância de spawn")
	var full := 0
	var simple := 0
	var ranged: Array[String] = []
	for part: GeometryInstance3D in city.find_children("*", "GeometryInstance3D", true, false):
		if part.visibility_range_begin != 0.0 or part.visibility_range_end != 0.0 \
				or part.visibility_range_fade_mode != GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED:
			ranged.append(String(part.name))
		if String(part.name).ends_with("_Simple"):
			simple += 1
		elif String(part.name).begins_with("Casa"):
			full += 1
	check(ranged.is_empty(), "LOD à frente: nenhum fade nem corte por distância: %s" % [ranged])
	check(full >= 4 and simple >= 4, "há casas completas e simplificadas (%d, %d)" % [full, simple])
	# Ao longo de toda a caminhada: nada à frente oculto, e o que se oculta está fora do frustum.
	var ahead_hidden: Array[String] = []
	var seen_hidden: Array[String] = []
	var culled := 0
	for i in 121:
		node._apply_walk((walk.t_c - 0.01) * i / 120.0)
		var cam_z: float = node.camera.global_position.z
		for part: Node3D in city.get_children():
			if part.visible or not part is MeshInstance3D:
				continue
			culled += 1
			var mesh_part := part as MeshInstance3D
			var box: AABB = mesh_part.global_transform * mesh_part.mesh.get_aabb()
			if box.end.z >= cam_z:
				ahead_hidden.append(String(part.name))
			var points := PackedVector3Array()
			for k in 8:
				points.append(box.get_endpoint(k))
			if not _fully_outside(node.camera, points):
				seen_hidden.append("%s@%d" % [part.name, i])
	check(ahead_hidden.is_empty(), "LOD à frente nunca oculta: %s" % [ahead_hidden.slice(0, 6)])
	check(seen_hidden.is_empty(), "nada oculto dentro do frustum: %s" % [seen_hidden.slice(0, 6)])
	check(culled > 0, "o que ficou atrás é ocultado")
	City.cull_behind(city, 1000.0)
	check(not (city.get_node("Plaza") as Node3D).visible, "ocultação atrás: pracinha some depois de passada")
	City.cull_behind(city, -1000.0)
	check((city.get_node("Plaza") as Node3D).visible, "ocultação só atrás: pracinha visível quando está à frente")
	check(city.get_node_or_null("FarSilhouettes") is MultiMeshInstance3D, "silhuetas ao fundo em MultiMesh")
	# Entradas: todo carro e todo pedestre que aparece, aparece a >= 250 m do trajeto da câmera.
	for kind in ["traffic", "pedestrians"]:
		var controller: Node3D = node.world[kind]
		controller.set_process(false)
		var before := {}
		for child: Node3D in controller.get_children():
			before[child] = [child.visible, child.global_position.z]
		var spawned := 0
		var closest := INF
		var dt := 0.25
		for i in 8000:
			controller._process(dt)
			for child: Node3D in controller.get_children():
				var z: float = child.global_position.z
				var was: Array = before[child]
				if child.visible and (not was[0] or absf(z - was[1]) > 50.0):
					spawned += 1
					closest = minf(closest, City.distance_to_camera_path(z))
				before[child] = [child.visible, z]
			if spawned >= 12:
				break
		check(spawned >= 3, "%s: houve entradas novas (%d)" % [kind, spawned])
		check(closest >= World.SPAWN_DISTANCE - 1.0, "%s: entrada mais próxima a %.1f m" % [kind, closest])
		check(City.fog_transmittance(closest + 1.0) == 0.0, "%s: transmitância 0 ao surgir" % kind)
	# Troca cidade -> exterior do tutorial, no pé da escada.
	var exterior: Node3D = node.world["exterior"]
	var buildings: Node3D = exterior.get_node("Street/Buildings")
	node._apply_walk(walk.t_c - 0.01)
	check(city.visible and not buildings.visible, "do lado de fora: cidade nova")
	node._apply_walk(walk.t_c)
	check(not city.visible and buildings.visible, "no pé da escada: exterior do tutorial")
	var cam: Camera3D = node.camera
	var window_seen := false
	for window in node.lobby["room"].get_node("WaitingArea/Windows").get_children():
		var pane := window.get_node("Pane") as MeshInstance3D
		var box := pane.get_aabb()
		var points := PackedVector3Array()
		for i in 8:
			points.append(pane.global_transform * box.get_endpoint(i))
		if not _fully_outside(cam, points):
			window_seen = true
	check(not window_seen, "nenhuma janela do saguão no frustum no quadro da troca")
	walk.t_marta = walk.t_f + 2.0
	node._apply_walk(walk.end_time())
	check(not city.visible and buildings.visible, "quadro final com o exterior do tutorial")
	node.queue_free()
	await process_frame


const POLE_RADIUS := 0.15  # metade do pé do poste do menu (0,30 m); o fuste tem até 0,127
const TRUNK_RADIUS := 0.16
const CAMERA_POLE_CLEARANCE := 0.6


## Malhas de mobiliário da cidade cujo primeiro material é o do poste ("Pole") ou o do tronco ("Bark").
func _furniture(city: Node3D, material_name: String) -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	for child in city.get_children():
		var part := child as MeshInstance3D
		if part and part.mesh is ArrayMesh:
			var material: Material = part.mesh.surface_get_material(0)
			if material and material.resource_name == material_name:
				result.append(part)
	return result


## Metade da maior largura opaca dos sprites de pedestre, na estatura máxima do controlador.
func _pedestrian_half_width() -> float:
	var widest := 0.0
	var scene := load("res://src/ui/menus/scenes/urban_pedestrian.tscn") as PackedScene
	for look in load("res://src/gameplay/prologue/prologue_cast.gd").looks():
		var person: Node3D = scene.instantiate()
		root.add_child(person)
		person.configure(look, 1.06, 0.0)
		for k in 40:
			person.animate(0.05, 1.2)
			var sprite: Sprite3D = person.get_node("Sprite")
			if not sprite.texture:
				continue
			var image := sprite.texture.get_image()
			if image.is_compressed():
				image.decompress()
			if sprite.region_enabled:
				image = image.get_region(Rect2i(sprite.region_rect))
			elif sprite.hframes * sprite.vframes > 1:
				var size := Vector2i(image.get_width() / sprite.hframes, image.get_height() / sprite.vframes)
				image = image.get_region(Rect2i(sprite.frame_coords * size, size))
			var width: float = image.get_used_rect().size.x * sprite.pixel_size
			widest = maxf(widest, width * sprite.global_transform.basis.x.length())
		person.free()
	return widest * 0.5


func _obstacles() -> void:
	var node := _spawn_manual()
	await process_frame
	var city: Node3D = node.world["city"]
	var walk = node.walk
	var poles := _furniture(city, "Pole")
	var trees := _furniture(city, "Bark")
	check(poles.size() >= 5, "postes encontrados (%d)" % poles.size())
	check(trees.size() >= 5, "árvores da rua encontradas (%d)" % trees.size())

	# 1. Pedestres: as duas faixas, com a largura real do sprite.
	var half := _pedestrian_half_width()
	check(half > 0.2, "largura do sprite medida (%.3f m)" % half)
	var ped: Node3D = node.world["pedestrians"]
	var street: Node3D = ped.get_parent()
	var pole_gap := INF
	var trunk_gap := INF
	for lane: float in [ped.near_sidewalk_z, ped.far_sidewalk_z]:
		var lane_x: float = street.to_global(Vector3(0, 0, lane)).x
		for pole in poles:
			pole_gap = minf(pole_gap, absf(pole.global_position.x - lane_x))
		for tree in trees:
			trunk_gap = minf(trunk_gap, absf(tree.global_position.x - lane_x))
	check(pole_gap > half + POLE_RADIUS, "nenhum pedestre cruza poste (%.2f m > %.2f)" % [pole_gap, half + POLE_RADIUS])
	check(trunk_gap > half + TRUNK_RADIUS, "nenhum pedestre cruza tronco (%.2f m > %.2f)" % [trunk_gap, half + TRUNK_RADIUS])

	# 2. Câmera: da calçada até sentar, com o balanço aplicado.
	var closest := INF
	for i in 4001:
		node._apply_walk(walk.t_f * i / 4000.0)
		var eye: Vector3 = node.camera.global_position
		for pole in poles:
			var at := pole.global_position
			closest = minf(closest, Vector2(eye.x - at.x, eye.z - at.z).length())
	check(closest > CAMERA_POLE_CLEARANCE, "caminho da câmera livre de postes (mínimo %.2f m)" % closest)

	# 3. Teto: nenhuma face voltada para baixo, de outro nó, no plano da face inferior do teto.
	node._apply_walk(walk.t_b)
	check(city.visible, "a cidade está visível ao entrar")
	var room: Node3D = node.lobby["room"]
	var ceiling := room.get_node("Structure/Ceiling") as MeshInstance3D
	var slab: AABB = ceiling.global_transform * ceiling.mesh.get_aabb()
	var low: float = slab.position.y
	var coplanar: Array[String] = []
	var candidates: Array[Node] = room.find_children("*", "MeshInstance3D", true, false)
	candidates.append_array(city.find_children("*", "MeshInstance3D", true, false))
	candidates.append_array(node.world["facade"].find_children("*", "MeshInstance3D", true, false))
	for part: MeshInstance3D in candidates:
		if part == ceiling or part.mesh == null or not part.is_visible_in_tree():
			continue
		var box: AABB = part.global_transform * part.mesh.get_aabb()
		if box.end.y < low - 0.01 or box.position.y > low + 0.01:
			continue
		var faces: PackedVector3Array = part.mesh.get_faces()
		for f in range(0, faces.size(), 3):
			var a: Vector3 = part.global_transform * faces[f]
			var b: Vector3 = part.global_transform * faces[f + 1]
			var c: Vector3 = part.global_transform * faces[f + 2]
			if absf(a.y - low) > 0.01 or absf(b.y - low) > 0.01 or absf(c.y - low) > 0.01:
				continue
			if (c - a).cross(b - a).y >= 0.0:
				continue
			var min_x := minf(a.x, minf(b.x, c.x))
			var max_x := maxf(a.x, maxf(b.x, c.x))
			var min_z := minf(a.z, minf(b.z, c.z))
			var max_z := maxf(a.z, maxf(b.z, c.z))
			if max_x > slab.position.x + 0.01 and min_x < slab.end.x - 0.01 \
					and max_z > slab.position.z + 0.01 and min_z < slab.end.z - 0.01:
				coplanar.append(String(part.name))
				break
	check(coplanar.is_empty(), "teto sem planos coplanares sobrepostos: %s" % [coplanar])

	# 4. Árvores fora das caixas das construções.
	var buildings: Array[MeshInstance3D] = []
	for child in city.get_children():
		var part := child as MeshInstance3D
		if not part:
			continue
		var label := String(part.name)
		for prefix in ["Casa", "Sobrado", "Padaria", "Mercado", "Company"]:
			if label.begins_with(prefix):
				buildings.append(part)
				break
	check(buildings.size() >= 10, "caixas das construções encontradas (%d)" % buildings.size())
	var tree_boxes: Array[AABB] = []
	for tree in trees:
		tree_boxes.append(tree.global_transform * tree.mesh.get_aabb())
	for child: Node in node.world["facade"].get_children():
		if not String(child.scene_file_path).contains("urban_tree"):
			continue
		var merged := AABB()
		var first := true
		for part: MeshInstance3D in child.find_children("*", "MeshInstance3D", true, false):
			var box: AABB = part.global_transform * part.mesh.get_aabb()
			merged = box if first else merged.merge(box)
			first = false
		tree_boxes.append(merged)
	var hits: Array[String] = []
	for tree_box in tree_boxes:
		for building in buildings:
			if tree_box.intersects(building.global_transform * building.mesh.get_aabb()):
				hits.append("z=%.0f em %s" % [tree_box.get_center().z, building.name])
	check(hits.is_empty(), "árvores fora das construções: %s" % [hits])
	node.queue_free()
	await process_frame


func _door_geometry() -> void:
	var node := _spawn_manual()
	await process_frame
	node._apply_walk(node.walk.t_b)  # porta fechada, cidade visível
	var facade: Node3D = node.world["facade"]
	var city: Node3D = node.world["city"]
	var door: Array[MeshInstance3D] = []
	var around: Array[MeshInstance3D] = []
	for part: MeshInstance3D in facade.find_children("*", "MeshInstance3D", true, false):
		var owner_name := String(part.get_parent().name)
		if owner_name.begins_with("DoorLeaf") or String(part.name) == "DoorLintel" \
				or ((part.mesh as BoxMesh).size.is_equal_approx(Vector3(0.1, (part.mesh as BoxMesh).size.y, 0.1))):
			door.append(part)
		else:
			around.append(part)
	for part: Node in node.lobby["room"].get_node("EntryStairs").find_children("*", "MeshInstance3D", true, false):
		around.append(part as MeshInstance3D)
	for child in city.get_children():
		if String(child.name).contains("NearPaving"):
			around.append(child as MeshInstance3D)
	check(door.size() == 7, "folhas, puxadores, batentes e verga encontrados (%d)" % door.size())

	var inside_out: Array[String] = []
	for part in door + around:
		var size: Vector3 = (part.mesh as BoxMesh).size
		if size.x <= 0.0 or size.y <= 0.0 or size.z <= 0.0:
			inside_out.append("%s %s" % [part.name, size])
	check(inside_out.is_empty(), "nenhuma caixa do avesso (tamanho negativo): %s" % [inside_out])

	var below: Array[String] = []
	var crossing: Array[String] = []
	for part in door:
		var box: AABB = part.global_transform * part.mesh.get_aabb()
		if box.position.y < World.GROUND_Y - 0.001:
			below.append("%s em y=%.3f" % [part.name, box.position.y])
		for other in around:
			var hit: AABB = box.intersection((other.global_transform * other.mesh.get_aabb()).abs())
			if hit.size.x > 0.002 and hit.size.y > 0.002 and hit.size.z > 0.002:
				crossing.append("%s/%s x %s" % [part.get_parent().name, part.name, other.name])
	check(below.is_empty(), "nenhuma face da porta ou do batente abaixo do piso: %s" % [below])
	check(crossing.is_empty(), "porta e batente não atravessam rodapé, piso nem degraus: %s" % [crossing])

	# Faces de mesma orientação, no mesmo plano (3 mm) e com área em comum.
	var coplanar: Array[String] = []
	var all := door + around
	for i in all.size():
		var p: AABB = (all[i].global_transform * all[i].mesh.get_aabb()).abs()
		for j in range(i + 1, all.size()):
			var q: AABB = (all[j].global_transform * all[j].mesh.get_aabb()).abs()
			for axis in 3:
				var u := (axis + 1) % 3
				var v := (axis + 2) % 3
				if minf(p.end[u], q.end[u]) - maxf(p.position[u], q.position[u]) < 0.005:
					continue
				if minf(p.end[v], q.end[v]) - maxf(p.position[v], q.position[v]) < 0.005:
					continue
				if absf(p.position[axis] - q.position[axis]) < 0.003 \
						or absf(p.end[axis] - q.end[axis]) < 0.003:
					coplanar.append("%s | %s (eixo %d)" % [all[i].name, all[j].name, axis])
	check(coplanar.is_empty(), "porta, batentes, rodapé, piso e degraus sem faces coplanares sobrepostas: %s" % [coplanar])

	# Há piso sob a porta, sem fresta entre a calçada e a soleira.
	var gaps: Array[String] = []
	var x := -10.49
	while x < -7.31:
		var covered := false
		for part in around:
			var size: Vector3 = (part.mesh as BoxMesh).size
			var box: AABB = (part.global_transform * part.mesh.get_aabb()).abs()
			if size.x > 0.0 and absf(box.end.y - World.GROUND_Y) < 0.003 \
					and x >= box.position.x - 0.001 and x <= box.end.x + 0.001 \
					and World.DOOR_Z >= box.position.z and World.DOOR_Z <= box.end.z:
				covered = true
		if not covered:
			gaps.append("%.2f" % x)
		x += 0.01
	check(gaps.is_empty(), "piso contínuo da calçada à soleira (%d cm sem piso: %s)" % [gaps.size(), gaps.slice(0, 6)])
	node.queue_free()
	await process_frame


## Peças do prédio mantidas no prólogo que começam abaixo de 2 m: {nome: caixa global no modelo}.
## Vêm da cena do menu, e não de uma lista, para que nenhuma fique de fora.
func _low_company_parts() -> Dictionary:
	var result := {}
	var source: Node3D = (load(City.ENTERPRISE) as PackedScene).instantiate()
	var pose := Transform3D(
		Basis(Vector3.UP, -PI * 0.5),
		Vector3(-7.6 + City.BUILDING_FRONT_LOCAL_Z, World.GROUND_Y, City.BUILDING_Z)
	)
	for part: MeshInstance3D in source.find_children("*", "MeshInstance3D", true, false):
		var local := part.transform
		var parent: Node = part.get_parent()
		while parent != source:
			local = (parent as Node3D).transform * local
			parent = parent.get_parent()
		var path := String(source.get_path_to(part))
		var part_name := path.get_slice("/", 1)
		var main := path.begins_with("MainEntrance/")
		if main:
			local.origin.x += City.ENTRY_SHIFT
		var box: AABB = pose * (local * part.mesh.get_aabb())
		var kept := not box.intersects(City.LOBBY_VOLUME)
		if main:
			kept = City.ENTRY_PARTS.any(func(prefix: String) -> bool: return part_name.begins_with(prefix))
		if kept and box.position.y < 2.0:
			result[part_name] = box
	source.free()
	return result


func _facade_support() -> void:
	var node := _spawn_manual()
	await process_frame
	node._apply_walk(node.walk.t_b)
	var city: Node3D = node.world["city"]
	var facade: Node3D = node.world["facade"]
	var floors: Array[MeshInstance3D] = []
	for child in city.get_children() + facade.get_children():
		var label := String(child.name)
		if label.contains("Paving") or label.begins_with("CompanyApron") or label.begins_with("Ground"):
			floors.append(child as MeshInstance3D)
	for child in node.lobby["room"].get_node("EntryStairs").get_children():
		floors.append(child as MeshInstance3D)
	var floor_boxes: Array[AABB] = []
	for part in floors:
		floor_boxes.append((part.global_transform * part.mesh.get_aabb()).abs())

	# Caixa real de cada peça. As do prédio estão fundidas: a base é o vértice mais baixo da malha
	# fundida sobre os cantos (em planta) que a peça tem no modelo.
	var pieces := {}
	var company := city.get_node("Company") as MeshInstance3D
	var vertices: PackedVector3Array = company.mesh.get_faces()
	var source_parts := _low_company_parts()
	for part_name: String in source_parts:
		var box: AABB = source_parts[part_name]
		var bottom := INF
		for raw in vertices:
			var v: Vector3 = company.global_transform * raw
			if v.y > 2.0 or v.y >= bottom:
				continue
			if minf(absf(v.x - box.position.x), absf(v.x - box.end.x)) < 0.005 \
					and minf(absf(v.z - box.position.z), absf(v.z - box.end.z)) < 0.005:
				bottom = v.y
		check(bottom < INF, "peça localizada na malha do prédio: " + part_name)
		pieces[part_name] = AABB(
			Vector3(box.position.x, bottom, box.position.z),
			Vector3(box.size.x, box.end.y - bottom, box.size.z)
		)
	for wanted in ["WestEntryPier", "EastEntryPier", "WestPierFoot", "EastPierFoot"]:
		check(pieces.has(wanted), "pilar ou plinto da porta coberto pelo teste: " + wanted)
	for part: MeshInstance3D in facade.find_children("*", "MeshInstance3D", true, false):
		var label := String(part.name)
		if label.begins_with("Plinth") or label == "Glass" \
				or (part.mesh as BoxMesh).size.is_equal_approx(Vector3(0.1, 2.55, 0.1)) \
				or (part.mesh as BoxMesh).size.is_equal_approx(Vector3(0.1, 2.6, 0.1)):
			var key := "%s/%s" % [part.get_parent().name, label]
			pieces[key] = (part.global_transform * part.mesh.get_aabb()).abs()

	var same_plane: Array[String] = []
	for key: String in pieces:
		var box: AABB = pieces[key]
		var top := -INF
		for floor_box in floor_boxes:
			if minf(box.end.x, floor_box.end.x) - maxf(box.position.x, floor_box.position.x) < 0.01:
				continue
			if minf(box.end.z, floor_box.end.z) - maxf(box.position.z, floor_box.position.z) < 0.01:
				continue
			top = maxf(top, floor_box.end.y)
			if absf(box.end.y - floor_box.end.y) < 0.003:
				same_plane.append(key)
		var gap: float = box.position.y - top
		check(absf(gap) <= 0.01, "%s assenta no piso (base %.3f, piso %.3f, vão %+.3f)" % [key, box.position.y, top, gap])
	check(same_plane.is_empty(), "nenhuma peça com face sobreposta à do piso: %s" % [same_plane])

	var overlapping: Array[String] = []
	for i in floors.size():
		for j in range(i + 1, floors.size()):
			var p := floor_boxes[i]
			var q := floor_boxes[j]
			if absf(p.end.y - World.GROUND_Y) < 0.01 and absf(p.end.y - q.end.y) < 0.003 \
					and minf(p.end.x, q.end.x) - maxf(p.position.x, q.position.x) > 0.005 \
					and minf(p.end.z, q.end.z) - maxf(p.position.z, q.position.z) > 0.005:
				overlapping.append("%s | %s" % [floors[i].name, floors[j].name])
	check(overlapping.is_empty(), "pisos sem faces sobrepostas entre si: %s" % [overlapping])

	# Sem fresta entre o meio-fio interno da calçada e a soleira.
	var curb: float = World.near_sidewalk_x_range().y
	for z: float in [-0.37, World.DOOR_Z, 4.37]:
		var open := 0
		var x := curb + 0.005
		while x < World.FACADE_FRONT_X:
			var covered := false
			for floor_box in floor_boxes:
				if absf(floor_box.end.y - World.GROUND_Y) < 0.003 \
						and x >= floor_box.position.x - 0.001 and x <= floor_box.end.x + 0.001 \
						and z >= floor_box.position.z and z <= floor_box.end.z:
					covered = true
			if not covered:
				open += 1
			x += 0.01
		check(open == 0, "piso contínuo da calçada à fachada em z=%.2f (%d cm abertos)" % [z, open])
	node.queue_free()
	await process_frame


## Diferença máxima por canal (0 a 255) na cor média do piso do saguão entre os dois quadros.
const FLOOR_COLOR_LIMIT := 8.0
## Pontos do piso, fora da mesa. Só entram os que caem dentro do quadro.
const FLOOR_SAMPLES: Array[Vector3] = [
	Vector3(-3.5, 0, -2), Vector3(-2.5, 0, -4), Vector3(-1.5, 0, -6), Vector3(3.5, 0, -2),
	Vector3(4, 0, -4), Vector3(-4.5, 0, -5), Vector3(-4, 0, 0), Vector3(-3, 0, 0.5),
	Vector3(3, 0, 0), Vector3(3.5, 0, 3.5), Vector3(0, 0, -3), Vector3(5, 0, 1),
]


func _floor_color(node: Node) -> Vector3:
	return await _floor_color_in(node.get_node("StreetViewport"), node.camera)


## `room`: transform do nó Room no mundo da câmera (no prólogo, a identidade).
func _floor_color_in(
	viewport: SubViewport, camera: Camera3D, room := Transform3D.IDENTITY
) -> Vector3:
	for k in 30:
		await process_frame
	var image: Image = viewport.get_texture().get_image()
	var sum := Vector3.ZERO
	var count := 0
	for sample in FLOOR_SAMPLES:
		var point: Vector3 = room * sample
		if camera.is_position_behind(point):
			continue
		var at := Vector2i(camera.unproject_position(point))
		if not Rect2i(Vector2i.ZERO, image.get_size()).has_point(at):
			continue
		var color := image.get_pixelv(at)
		sum += Vector3(color.r, color.g, color.b) * 255.0
		count += 1
	check(count >= 4, "pontos do piso dentro do quadro (%d)" % count)
	return sum / maxi(count, 1)


func _max_channel(a: Vector3, b: Vector3) -> float:
	var d := (a - b).abs()
	return maxf(d.x, maxf(d.y, d.z))


func _lobby_ground() -> void:
	var node := _spawn_manual()
	await process_frame
	var walk = node.walk
	node._apply_walk(walk.t_b)
	var city: Node3D = node.world["city"]
	var room: Node3D = node.lobby["room"]
	var exterior: Node = node.world["exterior"]
	var floor_part := room.get_node("Structure/Floor") as MeshInstance3D
	var floor_box: AABB = (floor_part.global_transform * floor_part.mesh.get_aabb()).abs()
	# Volume do saguão: tudo o que a sala desenha, cabines dos elevadores inclusive.
	var lobby_box := floor_box
	for part: MeshInstance3D in room.find_children("*", "MeshInstance3D", true, false):
		if exterior.is_ancestor_of(part) or part.mesh == null or not part.is_visible_in_tree():
			continue
		lobby_box = lobby_box.merge((part.global_transform * part.mesh.get_aabb()).abs())
	var pieces := 0
	var inside: Array[String] = []
	for child in city.get_children():
		if not String(child.name).begins_with("Ground"):
			continue
		pieces += 1
		var part := child as MeshInstance3D
		var box: AABB = (part.global_transform * part.mesh.get_aabb()).abs()
		if box.intersects(lobby_box) or box.intersects(floor_box.grow(0.01)):
			inside.append("%s y %.3f..%.3f" % [part.name, box.position.y, box.end.y])
	check(pieces > 0, "terreno da cidade encontrado (%d peças)" % pieces)
	check(inside.is_empty(), "o Ground não intersecta o volume do saguão: %s" % [inside])

	if DisplayServer.get_name() == "headless":
		print("PULADO (sem renderer): cor do piso do saguão. Rode sem --headless para medir.")
	else:
		node.get_node("Overlay/Black").color.a = 0.0
		root.get_node("MusicMenu").stop_music()
		node.phone.process_mode = Node.PROCESS_MODE_DISABLED
		for item: CanvasItem in node.get_node("StreetViewport").find_children("*", "CanvasItem", true, false):
			item.visible = false
		for kind in ["pedestrians", "traffic"]:
			node.world[kind].visible = false
		node._apply_walk(walk.t_c - 0.15)
		node.phone.visible = false
		var shown: Vector3 = await _floor_color(node)
		city.visible = false
		var hidden: Vector3 = await _floor_color(node)
		var same_frame := _max_channel(shown, hidden)
		check(same_frame <= FLOOR_COLOR_LIMIT, "piso igual com a cidade visível e oculta (diferença %.1f/255)" % same_frame)
		node._apply_walk(walk.t_c - 1.0 / 60.0)
		node.phone.visible = false
		check(city.visible, "um quadro antes do pé da escada a cidade está visível")
		var before: Vector3 = await _floor_color(node)
		node._apply_walk(walk.t_c)
		node.phone.visible = false
		check(not city.visible, "no pé da escada a cidade é ocultada")
		var after: Vector3 = await _floor_color(node)
		var jump := _max_channel(before, after)
		check(jump <= FLOOR_COLOR_LIMIT, "sem salto de cor no pé da escada (diferença %.1f/255)" % jump)
	node.queue_free()
	await process_frame


## Portas laterais do saguão (visitantes): nada do que o prólogo desenha do lado de fora pode
## atravessar a moldura, as folhas ou o nicho, nem ficar no mesmo plano de uma face deles.
func _lobby_side_doors() -> void:
	var node := _spawn_manual()
	await process_frame
	var walk = node.walk
	node._apply_walk(walk.t_b + (walk.t_c - walk.t_b) * 0.78)
	var city: Node3D = node.world["city"]
	check(city.visible, "cidade visível ao olhar o saguão pela entrada")
	var door_boxes: Array[AABB] = []
	for door: Node in node.lobby["room"].get_node("Entrances").get_children():
		var before := door_boxes.size()
		for part: MeshInstance3D in door.find_children("*", "MeshInstance3D", true, false):
			if part.mesh != null and part.is_visible_in_tree():
				door_boxes.append((part.global_transform * part.mesh.get_aabb()).abs().grow(0.003))
		check(door_boxes.size() - before >= 10, "peças da porta lateral encontradas: " + door.name)
	var reach := door_boxes[0]
	for box in door_boxes:
		reach = reach.merge(box)
	var offenders := {}
	var candidates: Array[Node] = city.find_children("*", "MeshInstance3D", true, false)
	candidates.append_array(node.world["facade"].find_children("*", "MeshInstance3D", true, false))
	var tested := 0
	for part: MeshInstance3D in candidates:
		if part.mesh == null or not part.is_visible_in_tree():
			continue
		if not (part.global_transform * part.mesh.get_aabb()).abs().intersects(reach):
			continue
		tested += 1
		var faces: PackedVector3Array = part.mesh.get_faces()
		for f in range(0, faces.size(), 3):
			var a: Vector3 = part.global_transform * faces[f]
			var b: Vector3 = part.global_transform * faces[f + 1]
			var c: Vector3 = part.global_transform * faces[f + 2]
			var low := a.min(b).min(c)
			var high := a.max(b).max(c)
			for box in door_boxes:
				var inside := true
				for axis in 3:
					var overlap: float = minf(high[axis], box.end[axis]) - maxf(low[axis], box.position[axis])
					var flat: bool = high[axis] - low[axis] < 0.001
					if overlap < (0.0 if flat else 0.005):
						inside = false
						break
				if inside:
					offenders[String(part.name)] = int(offenders.get(String(part.name), 0)) + 1
					break
	check(tested >= 1, "há geometria do prólogo ao redor das portas laterais (%d malhas)" % tested)
	check(offenders.is_empty(), "nenhuma interseção ou face coplanar com as portas laterais (triângulos por malha: %s)" % [offenders])
	node.queue_free()
	await process_frame


const Look = preload("res://src/gameplay/prologue/prologue_look.gd")
const MENU_SCENE := "res://src/ui/menus/scenes/menu_urban_blockout.tscn"
const EXTERIOR_SCENE := "res://src/gameplay/reception_25d/scenes/reception_exterior.tscn"
const ROOM_POST := "res://src/gameplay/reception_25d/shaders/room_post.gdshader"
## Maior variação aceita entre dois quadros seguidos (60 fps), em energia, cor ou peso.
const MAX_LOOK_STEP := 0.02


func _scene_property(state: SceneState, node_name: String, property: String) -> Variant:
	for i in state.get_node_count():
		if state.get_node_name(i) != node_name:
			continue
		for j in state.get_node_property_count(i):
			if state.get_node_property_name(i, j) == property:
				return state.get_node_property_value(i, j)
	return null


func _energy(light: Light3D) -> float:
	return light.light_energy if light.visible else 0.0


## [luz-chave, luz do exterior, ambiente r, g, b, peso do pós da rua], como valem no quadro.
func _look_sample(node: Node) -> Array[float]:
	var env: Environment = node.world["environment_node"].environment
	var ambient: Color
	if env == node.lobby["room_environment"]:
		ambient = env.background_color  # ambiente por sky, sem sky: vale a cor de fundo
	else:
		ambient = env.ambient_light_color * env.ambient_light_energy
	var material: ShaderMaterial = node._view.material
	var street := 0.0
	if material == node.look.post:
		street = material.get_shader_parameter(&"street")
	var street_light: Light3D = node.world["exterior"].get_node("Street/StreetLight")
	return [_energy(node.look.key), _energy(street_light), ambient.r, ambient.g, ambient.b, street]


## Look da tela inicial no exterior, convergência quadro a quadro e último quadro igual ao tutorial.
func _menu_look() -> void:
	var state: SceneState = (load(MENU_SCENE) as PackedScene).get_state()
	var menu: Environment = _scene_property(state, "Environment", "environment")
	check(Look.AMBIENT_COLOR.is_equal_approx(menu.ambient_light_color), "cor ambiente = menu")
	check(is_equal_approx(Look.AMBIENT_ENERGY, menu.ambient_light_energy), "energia ambiente = menu")
	check(
		Look.KEY_COLOR.is_equal_approx(_scene_property(state, "OvercastKey", "light_color")),
		"cor da luz-chave = menu"
	)
	check(
		is_equal_approx(Look.KEY_ENERGY, _scene_property(state, "OvercastKey", "light_energy")),
		"energia da luz-chave = menu"
	)
	var menu_key: Transform3D = _scene_property(state, "OvercastKey", "transform")
	var turned := Basis(Vector3.UP, -PI * 0.5) * menu_key.basis

	var node := _spawn_manual()
	await process_frame
	var walk = node.walk
	var key: DirectionalLight3D = node.look.key
	check(key.global_basis.z.dot(turned.z) > 0.9999, "direção da luz-chave = menu, girada com o prédio")
	check(not key.shadow_enabled, "sombra da luz-chave desligada (orçamento)")
	node._apply_walk(0.0)
	var env: Environment = node.world["environment_node"].environment
	check(env.ambient_light_color.is_equal_approx(Look.AMBIENT_COLOR), "rua: cor ambiente do menu")
	check(is_equal_approx(env.ambient_light_energy, Look.AMBIENT_ENERGY), "rua: energia ambiente do menu")
	check(is_equal_approx(_energy(key), Look.KEY_ENERGY), "rua: luz-chave do menu")
	var street_light: DirectionalLight3D = node.world["exterior"].get_node("Street/StreetLight")
	check(_energy(street_light) == 0.0, "rua: sem a luz do exterior da recepção somada")
	check(node._view.material == node.look.post, "rua: pós-processamento do menu")
	var warm := 0
	for part: MeshInstance3D in node.world["city"].find_children("*", "MeshInstance3D", true, false):
		if not part.mesh is ArrayMesh:
			continue
		for surface in part.mesh.get_surface_count():
			var material := part.mesh.surface_get_material(surface) as StandardMaterial3D
			if material and Look.WINDOW_EMISSION.has(material.resource_name):
				warm += 1
				if not is_equal_approx(
					material.emission_energy_multiplier, Look.WINDOW_EMISSION[material.resource_name]
				):
					check(false, "janela acesa sem a emissão do menu: " + part.name)
	check(warm > 0, "janelas acesas com a emissão do menu (%d superfícies)" % warm)

	var names := ["luz-chave", "luz do exterior", "ambiente r", "ambiente g", "ambiente b", "pós"]
	var worst: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	var t: float = walk.t_b - 1.0
	node._apply_walk(t)
	var previous := _look_sample(node)
	var frames := 0
	while t < walk.t_c + 1.0:
		t += 1.0 / 60.0
		node._apply_walk(t)
		var sample := _look_sample(node)
		for i in sample.size():
			worst[i] = maxf(worst[i], absf(sample[i] - previous[i]))
		previous = sample
		frames += 1
	check(frames > 120, "entrada amostrada em quadros consecutivos (%d)" % frames)
	for i in names.size():
		check(worst[i] < MAX_LOOK_STEP, "sem salto de %s (maior passo %.4f)" % [names[i], worst[i]])

	walk.t_marta = walk.t_f + 2.0
	node.walk_time = walk.end_time()
	node._apply_walk(node.walk_time)
	check(
		node.world["environment_node"].environment == node.lobby["room_environment"],
		"último quadro: ambiente do jogo"
	)
	check(_energy(key) == 0.0, "último quadro: luz-chave desligada")
	var exterior: Node = (load(EXTERIOR_SCENE) as PackedScene).instantiate()
	var original: float = (exterior.get_node("Street/StreetLight") as Light3D).light_energy
	exterior.free()
	check(street_light.visible and street_light.light_energy == original, "último quadro: luz do exterior original")
	var post: ShaderMaterial = node._view.material
	check(post.shader.resource_path == ROOM_POST, "último quadro: pós-processamento do jogo")
	check(
		is_equal_approx(post.get_shader_parameter(&"vignette"), Pro.POST_VIGNETTE)
		and is_equal_approx(post.get_shader_parameter(&"grain"), Pro.POST_GRAIN),
		"último quadro: vinheta e grão do Dia 1"
	)
	if DisplayServer.get_name() == "headless":
		print("PULADO (sem renderer): cor do último quadro contra o tutorial.")
		node.queue_free()
		await process_frame
		return
	node.get_node("Overlay/Black").color.a = 0.0
	for kind in ["pedestrians", "traffic"]:
		node.world[kind].visible = false
	var last: Vector3 = await _floor_color(node)
	node.queue_free()
	await process_frame
	var tutorial: Node = (load(TUTORIAL_3D) as PackedScene).instantiate()
	root.add_child(tutorial)
	for i in 30:
		await process_frame
	tutorial.director.lights_now(true)
	for i in 90:
		await process_frame
	var reference: Vector3 = await _floor_color_in(
		tutorial.get_node("RoomViewport"), tutorial.get_node("RoomViewport/Room/ReceptionCamera"),
		(tutorial.get_node("RoomViewport/Room") as Node3D).global_transform
	)
	var difference := _max_channel(last, reference)
	print("PISO último quadro %s | tutorial %s | diferença %.1f/255" % [last, reference, difference])
	check(difference <= FLOOR_COLOR_LIMIT, "último quadro: cor do piso = tutorial (diferença %.1f/255)" % difference)
	tutorial.queue_free()
	for i in 4:
		await process_frame
	root.get_node("Audio").stop_music()
