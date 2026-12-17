extends SceneTree
## Run with --headless --fixed-fps 60 --path <project>
##   -s res://src/gameplay/day5/tests/day5_reception_opening_test.gd
## Fase 2 da recepção do Dia 5: sentada com a câmera fixa, pensamentos, clique num elevador
## para ligar para Marta, "ligando", ninguém atende; só depois a cena avança.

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


func _click(view_point: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = scene.room_view.get_global_transform_with_canvas() * view_point
	root.push_input(event, true)
	var release := event.duplicate()
	release.pressed = false
	root.push_input(release, true)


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
	_check(scene.player.process_mode == Node.PROCESS_MODE_DISABLED, "Protagonista sentada")
	_check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "Mouse livre para clicar")
	_check(not scene.marta_ground.visible, "Marta ainda não aparece")
	_check(
		scene.thought.visible and scene.thought.text == tr(Day5Reception.INTRO_LINES[0]),
		"Primeiro pensamento via tr()"
	)
	# Centro da porta (a caixa inteira inclui a cabine, atrás da parede).
	var e3_point: Vector2 = camera.unproject_position(scene.e3.global_position + Vector3.UP * 1.3)
	_check(not scene.click_at(e3_point), "Clique antes do pensamento terminar não liga")

	await _seconds(scene.thought_time)
	_check(scene.thought.text == tr(Day5Reception.INTRO_LINES[1]), "Segundo pensamento")
	await _seconds(scene.thought_time)
	_check(scene.stage == Day5Reception.Stage.CALL_READY, "Pronta para ligar")
	_check(scene.prompt.visible and scene.prompt.text == tr(Day5Reception.CALL_PROMPT), "Dica")
	await _seconds(2.0)
	_check(scene.stage == Day5Reception.Stage.CALL_READY, "Sem clique, a cena não avança")
	_check(camera.global_basis.is_equal_approx(start_basis), "Câmera fixa")

	_check(scene.elevator_at(Vector2(320, 350)) == -1, "Ponto no balcão não é elevador")
	_check(scene.elevator_at(e3_point) == 2, "O ponto projetado do E3 acerta o E3")
	var e1_point: Vector2 = camera.unproject_position(
		scene.room.get_node(^"Elevators/Elevator01").global_position + Vector3.UP * 1.3
	)
	_check(scene.elevator_at(e1_point) == 0, "O ponto projetado do E1 acerta o E1")
	_click(Vector2(320, 350))
	await _frames(2)
	_check(scene.stage == Day5Reception.Stage.CALL_READY, "Clique fora dos elevadores não liga")

	_click(e3_point)
	await _frames(2)
	_check(scene.stage == Day5Reception.Stage.CALLING, "Clique real no elevador liga")
	_check(not scene.prompt.visible, "Dica some ao ligar")
	_check(scene.thought.text == tr(Day5Reception.CALLING_TEXT), "Mostra ligando")

	await _seconds(scene.call_time)
	_check(scene.stage == Day5Reception.Stage.CALLING, "Ainda na tentativa")
	_check(scene.thought.text == tr(Day5Reception.NO_ANSWER), "Ninguém atende")
	_check(not scene.marta_ground.visible, "Nenhuma resposta nem Marta durante a ligação")

	await _seconds(scene.thought_time)
	_check(scene.stage == Day5Reception.Stage.CUTSCENE, "Depois da ligação, a cena avança")
	_finished = true
