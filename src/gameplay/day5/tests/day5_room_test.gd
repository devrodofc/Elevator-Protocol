extends SceneTree
## Run with --headless --fixed-fps 60 --path <temporary project>
##   -s res://src/gameplay/day5/tests/day5_room_test.gd
## A sala do Subsolo pela cena real e pela tecla E: ordem das etapas, golpe único e saída/retorno.

const SCRIPT_DOC := "res://docs/game-design/Elevator_Protocol_Roteiro_v4_1.md"

# Coordenadas locais ao Subsolo, no plano XZ.
const CORRIDOR := Vector2(6, 12.75)
const DOORSIDE := Vector2(15, 9.3)
const AT_GODOFREDO := Vector2(19, 17.6)
const AT_SHOVEL := Vector2(15.4, 15.4)
const BEHIND_MARTA := Vector2(17.8, 13.9)
const FAR_BEHIND_MARTA := Vector2(16.5, 13.9)
const BESIDE_MARTA := Vector2(19, 15.15)
const FRONT_OF_MARTA := Vector2(19.75, 13.9)

var failures: int = 0
var checks: int = 0
var scene: Node3D
var player: CharacterBody3D
var room: Node3D
var spoken: Array[String] = []
var steps: Array[int] = []
var chase_signals: int = 0
var _finished: bool = false


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func _press_e() -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = KEY_E
		event.pressed = pressed
		root.push_input(event)
	await _frames(3)


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame


func _place(point: Vector2) -> void:
	player.global_position = scene.subsolo.to_global(Vector3(point.x, 0.02, point.y))
	player.velocity = Vector3.ZERO
	await _frames(4)


func _try_at(point: Vector2, message: String) -> void:
	var before: int = room.step
	await _place(point)
	_check(not scene.hud.prompt.visible, "Sem prompt: " + message)
	await _press_e()
	_check(room.step == before, "E não faz nada: " + message)


func _wait_for_step(step: int, frames: int) -> bool:
	for frame in frames:
		if room.step == step:
			return true
		await physics_frame
	return room.step == step


func _script_lines() -> Array[String]:
	var text := FileAccess.get_file_as_string(SCRIPT_DOC)
	var start := text.find("### D5-04")
	var end := text.find("### D5-06")
	var lines: Array[String] = []
	for line in text.substr(start, end - start).split("\n"):
		if line.begins_with('> "') and line.ends_with('"'):
			lines.append(line.substr(3, line.length() - 4))
	return lines


func _run() -> void:
	await _scenario()
	_check(_finished, "O cenário chegou ao fim")
	if is_instance_valid(scene):
		scene.queue_free()
	for frame in 5:
		await process_frame
	print("DAY5_ROOM_RESULT checks=", checks, " failures=", failures)
	quit(1 if failures else 0)


func _scenario() -> void:
	scene = load("res://src/gameplay/day5/scenes/day5.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	player = scene.player
	room = scene.room
	# D5-CENA: ficar diante de Marta (FRONT_OF_MARTA, 0,75 m) agora faz Boris pegar a jogadora
	# (day5_alert_test). Aqui vale o contrato da sala: E pela frente não golpeia.
	scene.chaser.alert_range = 0.0
	var steps_of: Dictionary = room.get_script().get_script_constant_map()["Step"]
	room.line_base_time = 0.3
	room.reading_speed = 120.0
	room.pause_scale = 0.2
	room.line_shown.connect(func(_who: String, text: String) -> void: spoken.append(text))
	room.step_changed.connect(func(step: int) -> void: steps.append(step))
	scene.chase_ready.connect(func() -> void: chase_signals += 1)
	await _frames(30)

	# Antes da chegada a sala não existe para o jogo.
	await _place(AT_GODOFREDO)
	_check(room.step == steps_of.WAITING, "Sala inerte antes da viagem")

	scene.stage = scene.Stage.SUBSOLO
	await _place(CORRIDOR)
	scene._arrive()
	await _frames(90)
	_check(room.step == steps_of.WAITING, "Discussão não começa no corredor")

	# Discussão: nenhuma interação disponível.
	await _place(DOORSIDE)
	_check(room.step == steps_of.DISCUSSION, "Entrar na sala inicia a discussão")
	_check(scene.hud.speech.is_speaking(), "Balão visível durante a discussão")
	await _try_at(AT_GODOFREDO, "resgate durante a discussão")
	await _try_at(AT_SHOVEL, "pá durante a discussão")
	await _try_at(BEHIND_MARTA, "golpe durante a discussão")

	# Sair no meio suspende; voltar continua de onde parou.
	var heard := spoken.size()
	await _place(CORRIDOR)
	await _frames(600)
	_check(room.step == steps_of.DISCUSSION, "Fora da sala a discussão não avança de etapa")
	_check(spoken.size() == heard, "Fora da sala nenhuma fala nova")
	_check(not scene.hud.speech.is_speaking(), "Fora da sala sem balão")
	await _place(DOORSIDE)

	_check(await _wait_for_step(steps_of.TIAO_LEAVING, 3600), "Após as falas, Tião sai")
	var expected := _script_lines()
	_check(expected.size() == 14, "Roteiro tem 13 falas da discussão e 1 do resgate")
	_check(spoken == expected.slice(0, 13), "Discussão igual ao roteiro, em ordem e sem repetição")

	await _frames(30)
	_check(room.tiao.visible, "Tião ainda caminha")
	await _try_at(AT_GODOFREDO, "resgate antes de Tião sumir")
	await _place(CORRIDOR)
	var tiao_at: Vector3 = room.tiao.position
	await _frames(400)
	_check(room.tiao.position == tiao_at, "Saída de Tião suspensa fora da sala")
	_check(room.step == steps_of.TIAO_LEAVING, "Resgate não libera com a jogadora fora")
	await _place(DOORSIDE)
	_check(await _wait_for_step(steps_of.RESCUE, 900), "Tião chega à porta de serviço")
	_check(not room.tiao.visible, "Tião sumiu pela porta de serviço")

	# Resgate antes da pá e do golpe.
	await _try_at(AT_SHOVEL + Vector2(0, 0.9), "pá antes do resgate")
	await _try_at(BEHIND_MARTA, "golpe antes do resgate")
	await _try_at(DOORSIDE, "resgate fora do alcance")
	await _place(AT_GODOFREDO)
	_check(scene.hud.prompt.visible, "Prompt junto a Godofredo")
	await _press_e()
	_check(room.step == steps_of.SHOVEL, "E liberta Godofredo")
	_check(spoken.size() == 14 and spoken[13] == expected[13], "Fala de Godofredo igual ao roteiro")
	_check(not room.godofredo.get_node("Amarras").visible, "Amarras somem")
	_check(room.godofredo.get_node("Sprite").has_paper_animation(), "Godofredo usa o PAPER ferido")

	await _try_at(BEHIND_MARTA, "golpe sem a pá")
	await _place(AT_SHOVEL)
	_check(scene.hud.prompt.visible, "Prompt junto à pá")
	await _press_e()
	_check(room.step == steps_of.APPROACH, "E recolhe a pá")
	_check(not room.shovel.visible, "Pá some do chão")
	_check(player.camera.has_node("PaNaMao"), "Pá aparece na mão")

	# Sair e voltar com a pá.
	await _place(CORRIDOR)
	await _frames(120)
	await _try_at(CORRIDOR, "E no corredor com a pá")
	_check(room.step == steps_of.APPROACH, "Sair e voltar mantém a pá recolhida")
	_check(player.camera.get_children().size() == 1, "Uma só pá na mão")

	await _try_at(FRONT_OF_MARTA, "golpe pela frente")
	await _try_at(BESIDE_MARTA, "golpe pelo lado")
	await _try_at(FAR_BEHIND_MARTA, "golpe de longe")
	_check(chase_signals == 0, "Sem sinal antes do golpe")

	await _place(BEHIND_MARTA)
	_check(scene.hud.prompt.visible, "Prompt atrás de Marta")
	await _press_e()
	_check(room.step == steps_of.STRIKING, "E por trás inicia o golpe")
	_check(chase_signals == 0 and room.marta.visible, "Sem sinal nem queda antes de completar")
	_check(not scene.hud.prompt.visible, "Sem prompt durante o golpe")
	await _press_e()
	await _press_e()
	# Sair no meio do golpe não o cancela.
	await _place(CORRIDOR)
	_check(await _wait_for_step(steps_of.DONE, 180), "Golpe termina")
	_check(chase_signals == 1, "Sinal emitido uma vez")
	_check(not room.marta.visible and room.marta_down.visible, "Marta caída")

	await _place(BEHIND_MARTA)
	_check(not scene.hud.prompt.visible, "Sem prompt depois do golpe")
	for attempt in 5:
		await _press_e()
	await _frames(180)
	_check(chase_signals == 1, "Golpe não se repete")

	# Godofredo chega ao E3 sozinho, sem escolta.
	var open_when_entering := false
	for frame in 1200:
		if not room.godofredo.visible:
			break
		if room.godofredo.position.z < 0.0:
			open_when_entering = open_when_entering or scene.subsolo_door.is_open()
		await physics_frame
	_check(not room.godofredo.visible, "Godofredo termina a fuga")
	_check(open_when_entering, "Porta do E3 aberta quando Godofredo passa por ela")
	_check(room.godofredo.position.is_equal_approx(Vector3(0, 0, -1.6)), "Fuga termina no E3")
	# D5-AJUSTES: a porta abre para Godofredo e fecha depois que ele entra (jogadora longe).
	_check(await _until_door_closed(), "E3 fecha depois que Godofredo entra na cabine")

	# Sair e voltar depois de tudo.
	await _place(CORRIDOR)
	await _frames(120)
	await _place(DOORSIDE)
	await _frames(120)
	_check(room.step == steps_of.DONE, "Volta encontra a sala concluída")
	_check(not room.tiao.visible and not room.godofredo.visible, "Tião e Godofredo não voltam")
	_check(not room.shovel.visible and not player.camera.has_node("PaNaMao"), "Pá não volta")
	_check(room.marta_down.visible and not room.marta.visible, "Marta continua no chão")
	_check(spoken.size() == 14, "Nenhuma fala repetida")
	_check(chase_signals == 1, "Sinal continua único")
	_check(
		(
			steps
			== [
				steps_of.DISCUSSION,
				steps_of.TIAO_LEAVING,
				steps_of.RESCUE,
				steps_of.SHOVEL,
				steps_of.APPROACH,
				steps_of.STRIKING,
				steps_of.DONE,
			]
		),
		"Etapas na ordem do roteiro, cada uma uma vez: %s" % [steps]
	)
	_finished = true


func _until_door_closed() -> bool:
	for frame in 180:
		if scene.subsolo_door.is_closed():
			return true
		await physics_frame
	return scene.subsolo_door.is_closed()
