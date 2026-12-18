extends SceneTree
## Run with --headless --fixed-fps 60 --path <project>
##   -s res://src/gameplay/day5/tests/day5_reception_cutscene_test.gd
## Fase 3 da recepção do Dia 5: a protagonista se levanta. A câmera passa à dela sem salto,
## recua com a cadeira e sobe da altura sentada à em pé; então o movimento livre começa com o
## tutorial W A S D / "Mover", que some quando ela anda. Nenhum personagem na recepção.

const Day5Reception = preload("res://src/gameplay/day5/scripts/day5_reception.gd")

var failures: int = 0
var checks: int = 0
var scene: Node2D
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
		await process_frame


func _run() -> void:
	TranslationServer.set_locale("pt_BR")
	await _scenario()
	_check(_finished, "O cenário chegou ao fim")
	if is_instance_valid(scene):
		scene.queue_free()
	for frame in 5:
		await process_frame
	print("DAY5_RECEPTION_CUTSCENE_RESULT checks=", checks, " failures=", failures)
	quit(1 if failures else 0)


func _scenario() -> void:
	scene = load("res://src/gameplay/day5/scenes/day5_reception.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await _frames(2)
	var player: CharacterBody3D = scene.player
	var seated: Transform3D = scene.seated_camera.global_transform
	var seat: Vector3 = player.position
	var rise: float = Day5Reception.STANDING_HEAD - Day5Reception.SEATED_HEAD
	_check(rise > 0.0, "Em pé é mais alto que sentada")
	_check(
		scene.room.to_local(seated.origin).is_equal_approx(Day5Reception.DESK_CAMERA_POSITION),
		"Sentada na vista de mesa oficial (0; 1,62; 2,4)"
	)
	_check(
		is_equal_approx(scene.seated_camera.rotation_degrees.x, Day5Reception.SEATED_PITCH_DEG),
		"Inclinação da vista oficial"
	)

	var chair := scene.room.get_node_or_null("DeskChair") as Node3D
	_check(chair != null and chair == scene.chair, "Cadeira de balcão da jogadora existe")
	if chair == null:
		return
	_check(chair.get_parent() == scene.room, "Cadeira na sala, não presa à jogadora")
	_check(absf(chair.position.x - seat.x) < 0.01, "Cadeira centrada sob a jogadora sentada")
	_check(
		chair.position.z > seat.z and chair.position.z - seat.z < 0.3,
		"Assento sob a jogadora, encosto atrás dela (+z)"
	)
	_check(chair.position.z + 0.25 + 0.025 < 3.0, "Cadeira sentada não passa do recuo da jogadora")
	_check(chair.find_children("*", "CollisionObject3D", true, false).is_empty(), "Cadeira só visual")
	var chair_seated_z: float = chair.position.z

	scene.start_standing()
	await _frames(1)
	_check(scene.stage == Day5Reception.Stage.STANDING, "Cutscene de levantar")
	_check(player.camera.current, "Câmera da protagonista ativa")
	_check(
		player.camera.global_position.distance_to(seated.origin) < 0.02,
		"Troca de câmera sem salto (mesma pose sentada)"
	)
	_check(player.process_mode == Node.PROCESS_MODE_DISABLED, "Sem controle durante a cutscene")

	await _frames(ceili(scene.stand_time * 30.0))
	var head_mid: float = player.head.position.y
	_check(
		(
			head_mid > Day5Reception.SEATED_HEAD + rise * 0.1
			and head_mid < Day5Reception.STANDING_HEAD - rise * 0.1
		),
		"A meio caminho, a câmera está subindo"
	)
	_check(player.position.z > seat.z + 0.01, "A cadeira é empurrada: recua")
	_check(
		chair.position.z > chair_seated_z + 0.01 and chair.position.z < Day5Reception.CHAIR_PUSHED_Z,
		"A cadeira recua junto, a meio caminho"
	)
	var pitch_mid: float = player.head.rotation_degrees.x
	_check(
		(
			pitch_mid > Day5Reception.SEATED_PITCH_DEG + 0.5
			and pitch_mid < Day5Reception.STANDING_PITCH_DEG - 0.5
		),
		"A meio caminho, o olhar se ergue da mesa"
	)

	var guard: int = 0
	while scene.stage == Day5Reception.Stage.STANDING and guard < 600:
		guard += 1
		await process_frame
	_check(scene.stage == Day5Reception.Stage.FREE, "Movimento livre depois de levantar")
	_check(is_equal_approx(player.head.position.y, Day5Reception.STANDING_HEAD), "Altura em pé")
	_check(
		absf(player.camera.global_position.y - (seated.origin.y + rise)) < 0.01,
		"Câmera subiu da sentada à em pé"
	)
	_check(
		is_equal_approx(player.head.rotation_degrees.x, Day5Reception.STANDING_PITCH_DEG),
		"Olhar à frente, em pé"
	)
	_check(is_equal_approx(player.position.z, seat.z + Day5Reception.STAND_BACKOFF), "Recuo final")
	_check(player.process_mode != Node.PROCESS_MODE_DISABLED, "Corpo ativo")
	_check(is_equal_approx(chair.position.z, Day5Reception.CHAIR_PUSHED_Z), "Cadeira empurrada no fim")
	_check(
		chair.position.z - 0.25 >= player.position.z + 0.25,
		"Cadeira empurrada fica atrás da jogadora, sem sobrepor a cápsula"
	)
	_check(scene.room.find_child("MartaGround", true, false) == null, "Nenhuma Marta na recepção")
	await _frames(20)
	_check(player.is_on_floor(), "Em pé no piso, fora da mesa")

	_check(scene.tutorial.visible, "Tutorial visível")
	_check(scene.move_label.text == tr(Day5Reception.MOVE_LABEL), "Rótulo Mover via tr()")
	var keys: Array[String] = []
	for name: String in ["KeyW", "KeyA", "KeyS", "KeyD"]:
		keys.append(scene.tutorial.get_node(name).text)
	_check(keys == ["W", "A", "S", "D"], "Só as teclas W A S D")
	await _frames(30)
	_check(scene.tutorial.visible, "Parada, o tutorial continua")
	_key(KEY_D)
	await _frames(20)
	_key(KEY_D, false)
	await _frames(2)
	_check(not scene.tutorial.visible, "Tutorial some quando a jogadora se mexe")
	_check(is_equal_approx(chair.position.z, Day5Reception.CHAIR_PUSHED_Z), "Cadeira fica empurrada")
	_finished = true
