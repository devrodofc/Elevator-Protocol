extends SceneTree
## Run with --headless --fixed-fps 60 --path <temporary project>
##   -s res://src/gameplay/day5/tests/day5_route_test.gd
## Joga a rota por teclas, com física real: E3, viagem, corredor, curva, sala e volta.

# Coordenadas locais ao Subsolo, no plano XZ.
const OUTBOUND: Array[Vector2] = [
	Vector2(0, 1), Vector2(0, 12.75), Vector2(13, 12.75), Vector2(16, 9.3)
]
const INBOUND: Array[Vector2] = [
	Vector2(13, 12.75), Vector2(0, 12.75), Vector2(0, 1), Vector2(0, -1.4)
]

var failures: int = 0
var checks: int = 0
var scene: Node3D
var player: CharacterBody3D
var _finished: bool = false


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func _key(code: Key, pressed: bool = true) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	root.push_input(event)


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame


func _face(point: Vector3) -> void:
	var offset: Vector3 = point - player.global_position
	player.rotation.y = atan2(-offset.x, -offset.z)


func _walk_to(origin: Node3D, point: Vector2) -> bool:
	var target: Vector3 = origin.to_global(Vector3(point.x, 0, point.y))
	_key(KEY_W)
	var reached := false
	for frame in 900:
		_face(target)
		await physics_frame
		var here: Vector3 = player.global_position
		if Vector2(here.x - target.x, here.z - target.z).length() < 0.15:
			reached = true
			break
	_key(KEY_W, false)
	return reached


func _run() -> void:
	await _scenario()
	_check(_finished, "O cenário chegou ao fim")
	if is_instance_valid(scene):
		scene.queue_free()
	for frame in 5:
		await process_frame
	print("DAY5_ROUTE_RESULT checks=", checks, " failures=", failures)
	quit(1 if failures else 0)


func _scenario() -> void:
	scene = load("res://src/gameplay/day5/scenes/day5.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	var scene_id: int = scene.get_instance_id()
	player = scene.player
	var lobby: Node3D = scene.lobby
	var subsolo: Node3D = scene.subsolo
	await _frames(30)

	_check(subsolo.get_parent() == scene, "Subsolo é filho de Day5")
	_check(not subsolo.visible, "Subsolo oculto antes da chegada")
	_check(not scene.ambience.playing, "Ambiência parada antes da chegada")
	_check(player.is_on_floor(), "Spawn sobre o chão")
	_check(not scene.hud.prompt.visible, "Sem prompt longe do E3")
	_check(not scene.hud.bar.visible, "Barra oculta com stamina cheia e sem correr")

	_key(KEY_E)
	_key(KEY_E, false)
	await _frames(10)
	_check(scene.stage == scene.Stage.WAITING, "E fora do alcance não faz nada")

	# Porta fechada bloqueia.
	_face(lobby.to_global(Vector3(0, 0, -2)))
	_key(KEY_W)
	await _frames(240)
	_key(KEY_W, false)
	_check(player.global_position.z > 0.2, "Porta fechada bloqueia a passagem")
	_check(scene.hud.prompt.visible, "Prompt visível junto ao E3")

	_key(KEY_E)
	_key(KEY_E, false)
	await _frames(90)
	_check(scene.lobby_door.is_open(), "E abre o E3")
	_check(not scene.hud.prompt.visible, "Prompt some depois de usar")
	await _frames(240)
	_check(scene.lobby_door.is_open(), "Porta espera aberta enquanto ninguém entra")
	_check(scene.stage == scene.Stage.BOARDING, "Viagem não começa sem entrada física")

	_check(await _walk_to(lobby, Vector2(0, -1.4)), "Entra na cabine")
	for frame in 180:
		if scene.stage == scene.Stage.TRAVELING:
			break
		await physics_frame
	_check(scene.stage == scene.Stage.TRAVELING, "Entrada inicia a viagem")
	_check(scene.lobby_door.is_closed(), "Porta fechada ao partir")
	_check(scene.subsolo_door.is_closed(), "Porta de baixo fechada durante a viagem")
	_check(not subsolo.visible, "Destino oculto durante a viagem")

	var shook := false
	for frame in 420:
		if scene.stage == scene.Stage.SUBSOLO:
			break
		shook = shook or absf(player.camera.h_offset) + absf(player.camera.v_offset) > 0.005
		await physics_frame
	_check(shook, "Câmera treme na viagem")
	_check(scene.stage == scene.Stage.SUBSOLO, "Viagem termina no Subsolo")
	_check(player.camera.h_offset == 0.0 and player.camera.v_offset == 0.0, "Tremor zerado")
	_check(
		is_instance_valid(scene) and current_scene.get_instance_id() == scene_id,
		"Sem troca de cena"
	)
	_check(subsolo.visible, "Subsolo visível na chegada")
	_check(scene.ambience.playing, "ambience_basement toca na chegada")
	_check(
		scene.ambience.stream.resource_path == "res://sounds/ambience/ambience_basement.wav",
		"Arquivo de ambiência correto"
	)
	await _frames(90)
	_check(scene.subsolo_door.is_open(), "Porta abre no Subsolo")
	_check(player.is_on_floor(), "Sobre o chão do Subsolo")

	for point in OUTBOUND:
		_check(await _walk_to(subsolo, point), "Ida: chega a %s" % point)
		_check(
			absf(player.global_position.y - subsolo.global_position.y) < 0.2,
			"Ida: altura em %s" % point
		)

	# Parede da sala bloqueia (limite em x local = 25,5; era 24 antes do alargamento D5-CENA).
	_face(subsolo.to_global(Vector3(30, 0, 9.3)))
	_key(KEY_W)
	await _frames(240)
	_key(KEY_W, false)
	var local_x: float = subsolo.to_local(player.global_position).x
	_check(local_x > 24.5 and local_x < 25.5, "Parede da sala bloqueia")

	# Corrida no jogo: acelera, gasta e mostra a barra. D5-CENA: de volta pela mesma faixa z = 9,3
	# (a 1,8 m de Boris); a diagonal para a porta passava a 0,65 m dele e agora o faria gritar.
	_face(subsolo.to_global(Vector3(14, 0, 9.3)))
	_key(KEY_SHIFT)
	_key(KEY_W)
	await _frames(60)
	_check(Vector2(player.velocity.x, player.velocity.z).length() > 4.95, "Shift corre a 5 m/s")
	_check(player.stamina.value < 0.95, "Correr gasta stamina")
	await process_frame
	_check(scene.hud.bar.visible, "Barra aparece ao correr")
	_key(KEY_SHIFT, false)
	await _frames(10)
	_check(
		absf(Vector2(player.velocity.x, player.velocity.z).length() - 3.0) < 0.05,
		"Sem Shift anda a 3 m/s"
	)
	_key(KEY_W, false)

	# D5-AJUSTES: a porta do E3 fechou quando ela saiu da cabine; a volta para diante dela.
	for point in INBOUND.slice(0, INBOUND.size() - 1):
		_check(await _walk_to(subsolo, point), "Volta: chega a %s" % point)
		_check(
			absf(player.global_position.y - subsolo.global_position.y) < 0.2,
			"Volta: altura em %s" % point
		)
	_check(not await _walk_to(subsolo, INBOUND.back()), "Volta: porta fechada barra a cabine")
	_check(subsolo.to_local(player.global_position).z > 0.1, "Volta: fica do lado de fora")
	await _frames(60)
	_check(scene.stage == scene.Stage.SUBSOLO, "Voltar à porta não reinicia a viagem")
	_check(scene.subsolo_door.is_closed(), "E3 fechado no retorno (fechou na saída)")
	_finished = true
