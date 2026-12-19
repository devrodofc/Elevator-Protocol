extends SceneTree
## Run with --headless --fixed-fps 60 --path <project>
##   -s res://src/gameplay/day5/tests/day5_reception_descent_test.gd
## Fase 4 da recepção do Dia 5: andar até o E3 e clicar; fade, descida no escuro e chegada ao
## Subsolo da cena day5.tscn já existente (sala e perseguição intactas, ainda não iniciadas).

const Day5Reception = preload("res://src/gameplay/day5/scripts/day5_reception.gd")
const DAY5_SCENE := "res://src/gameplay/day5/scenes/day5.tscn"
const MARTA_NORMAL := preload("res://src/npcs/assets/marta/marta_1_frame.png")

var failures: int = 0
var scene_fade_time: float = 1.0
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


func _click() -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	root.push_input(event, true)
	var release := event.duplicate()
	release.pressed = false
	root.push_input(release, true)


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame


func _run() -> void:
	TranslationServer.set_locale("pt_BR")
	await _scenario()
	_check(_finished, "O cenário chegou ao fim")
	if is_instance_valid(current_scene):
		current_scene.queue_free()
	for frame in 5:
		await process_frame
	print("DAY5_RECEPTION_DESCENT_RESULT checks=", checks, " failures=", failures)
	quit(1 if failures else 0)


func _scenario() -> void:
	scene = load("res://src/gameplay/day5/scenes/day5_reception.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await _frames(2)
	scene.start_free_movement()
	var player: CharacterBody3D = scene.player
	await _frames(10)

	_check(not scene.can_board(), "Longe do E3, não embarca")
	_click()
	_key(KEY_E)
	_key(KEY_E, false)
	await _frames(5)
	_check(scene.stage == Day5Reception.Stage.FREE, "Clique e E longe do E3 não fazem nada")
	_check(not scene.prompt.visible, "Sem dica longe do E3")

	# Anda de verdade até a frente do E3.
	player.position = Vector3(4.0, 0.05, -8.6)
	player.rotation.y = -PI / 2.0
	player.reset_physics_interpolation()
	await _frames(3)
	_key(KEY_W)
	var guard: int = 0
	while not scene.can_board() and guard < 300:
		guard += 1
		await physics_frame
	_key(KEY_W, false)
	await _frames(3)
	_check(scene.can_board(), "Junto ao E3, pode embarcar")
	_check(
		scene.prompt.visible and scene.prompt.text == tr(Day5Reception.BOARD_PROMPT), "Dica do E3"
	)

	_click()
	await _frames(2)
	_check(scene.stage == Day5Reception.Stage.DESCENDING, "Clique no E3 inicia a descida")
	_check(player.locked, "Protagonista travada na descida")
	_check(not scene.prompt.visible and not scene.tutorial.visible, "Sem HUD na descida")
	await _frames(ceili(scene.fade_time * 60.0) + 2)
	_check(scene.fade.color.a > 0.99, "Tela escura")
	scene_fade_time = scene.fade_time
	_check(is_instance_valid(scene) and current_scene == scene, "Ainda descendo no escuro")

	guard = 0
	while current_scene == scene and guard < 600:
		guard += 1
		await process_frame
	var day5: Node = current_scene
	_check(day5 != null and day5.scene_file_path == DAY5_SCENE, "Entra na cena do Dia 5")
	await process_frame
	_check(not is_instance_valid(scene), "Recepção liberada")
	if day5 == null or day5.scene_file_path != DAY5_SCENE:
		return
	# D5-AJUSTES item 2: a recepção sai depois de o Subsolo entrar; o mouse continua preso.
	# O servidor headless não guarda Input.mouse_mode: confere o último pedido do Dia 5.
	var player_script: GDScript = day5.player.get_script()
	_check(
		player_script.mouse_request == Input.MOUSE_MODE_CAPTURED, "Mouse preso ao entrar no Subsolo"
	)
	player_script.mouse_request = Input.MOUSE_MODE_VISIBLE
	await _frames(ceili(scene_fade_time * 60.0) + 10)
	_check(
		player_script.mouse_request == Input.MOUSE_MODE_CAPTURED,
		"Mouse preso de novo após o clarão, sem clique"
	)
	_check(day5.stage == day5.Stage.SUBSOLO, "Chega direto ao Subsolo")
	_check(day5.subsolo.visible and not day5.lobby.visible, "Só o Subsolo visível")
	var local: Vector3 = day5.subsolo.to_local(day5.player.global_position)
	_check(
		absf(local.x) < 1.1 and local.z < -0.55 and local.z > -2.4, "Desembarca dentro da cabine"
	)
	_check(
		day5.room.step == day5.room.Step.WAITING and day5.chaser.state == day5.chaser.State.IDLE,
		"Sala e perseguição intactas, ainda não iniciadas"
	)
	var marta: Sprite3D = day5.room.marta.get_node(^"Sprite")
	_check(
		marta.source_texture == MARTA_NORMAL and marta.has_paper_animation(),
		"Marta no Subsolo com a aparência normal"
	)
	_check(marta._special_frame == null, "Marta sem pose de raiva nem sangue")
	await _frames(60)
	_check(day5.player.is_on_floor(), "No piso do Subsolo")
	_check(day5.subsolo_door.is_open(), "Porta do Subsolo abre")

	# Sai da cabine andando: controle restabelecido.
	var before: Vector3 = day5.player.global_position
	_key(KEY_W)
	await _frames(60)
	_key(KEY_W, false)
	_check(day5.player.global_position.distance_to(before) > 1.0, "Controle restabelecido")
	_finished = true
