extends SceneTree
## Run with --headless --fixed-fps 60 --path <project>
##   -s res://src/gameplay/day5/tests/day5_reception_opening_test.gd
## Fase 2 da recepção do Dia 5: recepção vazia, sentada com a câmera fixa, pensamentos, clique
## no telefone da mesa para ligar para Marta, "ligando", ninguém atende; só depois a cena
## avança. Os elevadores não ligam para ninguém.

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


func _frames(count: int) -> void:
	for frame in count:
		await process_frame


func _seconds(seconds: float) -> void:
	await _frames(ceili(seconds * 60.0) + 2)


func _mouse(event: InputEventMouse, view_point: Vector2) -> void:
	event.position = scene.room_view.get_global_transform_with_canvas() * view_point
	root.push_input(event, true)


func _click(view_point: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	_mouse(event, view_point)
	var release := event.duplicate()
	release.pressed = false
	_mouse(release, view_point)


func _run() -> void:
	TranslationServer.set_locale("pt_BR")
	await _scenario()
	_check(_finished, "O cenário chegou ao fim")
	if is_instance_valid(scene):
		scene.queue_free()
	for frame in 5:
		await process_frame
	print("DAY5_RECEPTION_OPENING_RESULT checks=", checks, " failures=", failures)
	quit(1 if failures else 0)


func _scenario() -> void:
	scene = load("res://src/gameplay/day5/scenes/day5_reception.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	var camera: Camera3D = scene.seated_camera
	var start_basis: Basis = camera.global_basis
	await _frames(2)

	_check(scene.stage == Day5Reception.Stage.INTRO, "Começa nos pensamentos")
	_check(camera.current, "Câmera do balcão ativa")
	_check(
		camera.global_transform.is_equal_approx(scene.player.camera.global_transform),
		"Câmera do balcão na pose da cabeça sentada"
	)
	_check(scene.player.process_mode == Node.PROCESS_MODE_DISABLED, "Protagonista sentada")
	_check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "Mouse livre para clicar")
	var visible_people: int = 0
	for sprite in scene.room.find_children("*", "Sprite3D", true, false):
		if (sprite as Sprite3D).is_visible_in_tree():
			visible_people += 1
	_check(visible_people == 0, "Recepção vazia: nenhum personagem visível")
	_check(scene.room.find_child("MartaGround", true, false) == null, "Sem Marta na recepção")
	_check(
		scene.thought.visible and scene.thought.text == tr(Day5Reception.INTRO_LINES[0]),
		"Primeiro pensamento via tr()"
	)
	var phone_point: Vector2 = camera.unproject_position(
		scene.room.to_global(scene.phone_box.get_center())
	)
	_check(not camera.is_position_behind(scene.phone.global_position), "Telefone à vista")
	_check(Rect2(0, 0, 640, 360).has_point(phone_point), "Telefone dentro do quadro")
	_check(not scene.click_at(phone_point), "Clique antes do pensamento terminar não liga")

	await _seconds(scene.thought_time)
	_check(scene.thought.text == tr(Day5Reception.INTRO_LINES[1]), "Segundo pensamento")
	await _seconds(scene.thought_time)
	_check(scene.stage == Day5Reception.Stage.CALL_READY, "Pronta para ligar")
	_check(scene.prompt.visible and scene.prompt.text == tr(Day5Reception.CALL_PROMPT), "Dica")
	var led_states: Dictionary = {}
	for frame in 60:
		await process_frame
		led_states[scene.devices._led.visible] = true
	_check(led_states.size() == 2, "LED do telefone pisca")
	await _seconds(1.0)
	_check(scene.stage == Day5Reception.Stage.CALL_READY, "Sem clique, a cena não avança")
	_check(camera.global_basis.is_equal_approx(start_basis), "Câmera fixa")

	var e3_point: Vector2 = camera.unproject_position(scene.e3.global_position + Vector3.UP * 1.3)
	_check(not scene.phone_at(e3_point), "O E3 não é o telefone")
	_click(e3_point)
	await _frames(2)
	_check(scene.stage == Day5Reception.Stage.CALL_READY, "Clique no elevador não liga")
	_click(Vector2(320, 40))
	await _frames(2)
	_check(scene.stage == Day5Reception.Stage.CALL_READY, "Clique fora do telefone não liga")

	_check(scene.phone_at(phone_point), "Hitbox do telefone sob o ponto projetado")
	_mouse(InputEventMouseMotion.new(), phone_point)
	await _frames(1)
	_check(scene.phone.hovered, "Telefone destaca sob o mouse")
	_click(phone_point)
	await _frames(2)
	_check(scene.stage == Day5Reception.Stage.CALLING, "Clique real no telefone liga")
	_check(not scene.prompt.visible, "Dica some ao ligar")
	_check(scene.thought.text == tr(Day5Reception.CALLING_TEXT), "Mostra ligando")
	_check(scene.devices.off_hook, "Fone fora do gancho")
	_check(scene.phone_audio.playing, "Som do telefone tocando")
	_check(scene.phone_audio.volume_db <= -15.0, "Som do telefone em volume baixo")

	await _seconds(scene.call_time)
	_check(scene.stage == Day5Reception.Stage.CALLING, "Ainda na tentativa")
	_check(scene.thought.text == tr(Day5Reception.NO_ANSWER), "Ninguém atende")
	_check(not scene.devices.off_hook and not scene.phone_audio.playing, "Desliga sem resposta")

	await _seconds(scene.thought_time)
	_check(scene.stage == Day5Reception.Stage.STANDING, "Depois da ligação, a cena avança")
	_finished = true
