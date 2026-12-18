extends SceneTree
## Toque simulado: InputEventScreenTouch/ScreenDrag, sem aparelho. Confere estado: controles
## virtuais só com toque e somem com mouse/teclado/controle, pausa pelo botão, joystick e olhar do
## Dia 5 pelos eixos do controle, nada anda sem toque, soltar zera e a troca não duplica ação.
## Exige user:// isolado:
##   qa="$(mktemp -d)"
##   ELEVATOR_QA_DIR="$qa" ELEVATOR_REPLAY_QA_DIR="$qa" XDG_DATA_HOME="$qa/data" \
##     XDG_CONFIG_HOME="$qa/config" XDG_CACHE_HOME="$qa/cache" \
##     godot --headless --fixed-fps 60 --path . -s res://tests/input/touch_support_test.gd

const RECEPTION := "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
const DAY5 := "res://src/gameplay/day5/scenes/day5.tscn"
const PAUSE := "res://src/ui/menus/scenes/pause.tscn"
const PLAYER := "res://src/gameplay/day5/scripts/day5_player.gd"
const LEFT := Vector2(150.0, 250.0)
const RIGHT := Vector2(420.0, 150.0)


## Registra o mouse que chega às cenas (o do toque usa o aparelho da emulação).
class Probe:
	extends Node

	var clicks := 0
	var releases := 0
	var wheel_up := 0
	var wheel_down := 0

	func _input(event: InputEvent) -> void:
		var button := event as InputEventMouseButton
		if button == null or button.device != InputEvent.DEVICE_ID_EMULATION:
			return
		if button.button_index == MOUSE_BUTTON_LEFT:
			if button.pressed:
				clicks += 1
			else:
				releases += 1
		elif button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_UP:
			wheel_up += 1
		elif button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			wheel_down += 1


var _checks := 0
var _failures := 0
var _support: Node
var _gamepad: Node
var _probe: Probe
var _scene: Node


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)


func _frames(count: int) -> void:
	for frame in count:
		await process_frame


func _physics(count: int) -> void:
	for frame in count:
		await physics_frame


func _window(point: Vector2) -> Vector2:
	return root.get_final_transform() * point


func _touch(index: int, point: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = _window(point)
	event.pressed = pressed
	Input.parse_input_event(event)


func _drag(index: int, point: Vector2, relative: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = _window(point)
	event.relative = root.get_final_transform().basis_xform(relative)
	event.screen_relative = event.relative
	Input.parse_input_event(event)


func _tap(index: int, point: Vector2) -> void:
	_touch(index, point, true)
	await _frames(2)
	_touch(index, point, false)
	await _frames(2)


func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	Input.parse_input_event(event)
	var up := event.duplicate()
	up.pressed = false
	Input.parse_input_event(up)


func _use_mouse() -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(10, 10)
	motion.relative = Vector2(4, 0)
	Input.parse_input_event(motion)
	await _frames(2)


func _fake_scene(path: String) -> void:
	if _scene:
		_scene.free()
	_scene = Node.new()
	_scene.scene_file_path = path
	root.add_child(_scene)
	current_scene = _scene


func _center(pad: Control) -> Vector2:
	return pad.get_global_rect().get_center()


func _run() -> void:
	_support = root.get_node_or_null(^"TouchSupport")
	_gamepad = root.get_node_or_null(^"GamepadSupport")
	_check(_support != null, "autoload TouchSupport registrado")
	if _support == null:
		_finish()
		return
	_probe = Probe.new()
	root.add_child(_probe)
	await _frames(2)
	await _activation()
	await _pointer_scene()
	await _day5()
	_finish()


func _activation() -> void:
	_fake_scene(RECEPTION)
	await _frames(2)
	_check(not _support.active, "começa sem toque (headless, sem tela de toque)")
	_check(not _support._layer.visible, "sem toque, nenhum controle virtual")
	_check(Input.emulate_mouse_from_touch, "emulação da Godot ligada sem toque")
	var clicks := _probe.clicks
	await _tap(0, LEFT)
	_check(_support.active, "primeiro toque liga")
	_check(_support._layer.visible, "com toque, camada visível")
	_check(
		not Input.emulate_mouse_from_touch, "com toque, o mouse do dedo é feito pelo TouchSupport"
	)
	_check(
		_probe.clicks == clicks + 1,
		"toque que liga ainda clica uma vez (%d)" % (_probe.clicks - clicks)
	)
	_check(_probe.releases >= 1 and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT), "e solta")
	# Mouse real desliga e devolve a emulação.
	await _use_mouse()
	_check(not _support.active and not _support._layer.visible, "mouse desliga o toque")
	_check(Input.emulate_mouse_from_touch, "mouse devolve a emulação")
	await _tap(0, LEFT)
	_key(KEY_A)
	await _frames(2)
	_check(not _support.active, "teclado desliga o toque")
	await _tap(0, LEFT)
	var button := InputEventJoypadButton.new()
	button.button_index = JOY_BUTTON_B
	button.pressed = true
	Input.parse_input_event(button)
	await _frames(1)
	button = button.duplicate()
	button.pressed = false
	Input.parse_input_event(button)
	await _frames(2)
	_check(not _support.active, "controle desliga o toque")


func _pointer_scene() -> void:
	_fake_scene(RECEPTION)
	var pause: CanvasLayer = (load(PAUSE) as PackedScene).instantiate()
	_scene.add_child(pause)
	await _frames(3)
	_check(not _support._pause_button.visible, "sem toque, sem botão de pausa")
	await _tap(0, LEFT)
	await _frames(1)
	_check(_support._pause_button.visible, "com toque, botão de pausa onde há pausa")
	_check(not _support._run_button.visible, "fora do Dia 5, sem Correr")
	_check(not _support._stick_base.visible, "fora do Dia 5, sem joystick")
	var target: Rect2 = _support._target(_support._pause_button)
	_check(target.size.x >= 64.0 and target.size.y >= 64.0, "alvo da pausa >= 64 px: %s" % target)
	_check(_support._visible_rect().encloses(target.grow(-8.0)), "pausa dentro da tela")
	# Tocar fora dos controles clica uma vez (press e release).
	var clicks := _probe.clicks
	var releases := _probe.releases
	await _tap(0, Vector2(300, 200))
	_check(
		_probe.clicks == clicks + 1 and _probe.releases == releases + 1, "toque comum = um clique"
	)
	# Arrastar com um dedo rola como a roda (dedo sobe → conteúdo desce).
	_touch(0, Vector2(300, 250), true)
	await _frames(1)
	for step in 4:
		_drag(0, Vector2(300, 250 - 20 * (step + 1)), Vector2(0, -20))
		await _frames(1)
	_touch(0, Vector2(300, 170), false)
	await _frames(2)
	_check(
		_probe.wheel_down >= 4 and _probe.wheel_up == 0,
		"arrastar para cima rola para baixo (%d)" % _probe.wheel_down
	)
	_check(not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT), "soltar o dedo solta o mouse")
	# Botão de pausa: pausa, sem clicar no que está por baixo.
	clicks = _probe.clicks
	await _tap(0, _center(_support._pause_button))
	_check(paused and pause.overlay.visible, "toque na pausa abre a pausa")
	_check(_probe.clicks == clicks, "toque na pausa não clica por baixo")
	_check(not _support._pause_button.visible, "pausado, botão de pausa some")
	_check(_gamepad == null or not _gamepad.using_joypad, "pausa por toque não liga o controle")
	pause.resume_game()
	await _frames(2)
	_check(not paused, "retoma")
	_check(_support._pause_button.visible, "retomado, botão volta")
	pause.queue_free()
	await _frames(2)
	_check(not _support._pause_button.visible, "sem menu de pausa na cena, sem botão")


func _day5() -> void:
	_fake_scene(DAY5)
	var world := Node3D.new()
	_scene.add_child(world)
	var player := CharacterBody3D.new()
	var head := Node3D.new()
	head.name = "Head"
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	head.add_child(camera)
	player.add_child(head)
	player.set_script(load(PLAYER))
	player.gravity = 0.0
	world.add_child(player)
	var interacts := [0]
	player.interact_pressed.connect(func(): interacts[0] += 1)
	await _use_mouse()
	await _frames(1)
	_check(not _support._stick_base.visible, "Dia 5 sem toque: sem joystick")
	await _tap(0, Vector2(320, 20))
	await _frames(1)
	_check(
		_support._stick_base.visible and _support._run_button.visible,
		"Dia 5 com toque: joystick e Correr"
	)
	_check(_support._interact_button.visible, "Dia 5 com toque: Interagir")
	for pad: Control in [_support._run_button, _support._interact_button]:
		_check(
			_support._safe_rect().encloses(pad.get_global_rect()), "%s na área segura" % pad.label
		)
	var origin := player.global_position
	var yaw := player.rotation.y
	await _physics(10)
	_check(player.global_position.is_equal_approx(origin), "Dia 5: parado sem toque")
	_check(is_equal_approx(player.rotation.y, yaw), "Dia 5: sem giro sem toque")
	# Joystick: arrastar para cima = analógico esquerdo para a frente.
	var clicks := _probe.clicks
	_touch(0, LEFT, true)
	await _frames(1)
	_drag(0, LEFT + Vector2(0, -48), Vector2(0, -48))
	await _physics(10)
	_check(
		is_equal_approx(player._joy_axes.get(JOY_AXIS_LEFT_Y, 0.0), -1.0),
		"joystick = eixo Y do analógico esquerdo"
	)
	_check(is_zero_approx(player._joy_axes.get(JOY_AXIS_LEFT_X, 1.0)), "joystick = eixo X zero")
	_check(
		player._joy_stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y).is_equal_approx(Vector2(0, -1)),
		"mesmo vetor que o controle"
	)
	var walked := player.global_position
	_check(walked.z < origin.z - 0.1, "joystick anda para a frente: %s" % walked)
	_check(not player.running, "anda sem correr")
	_check(_probe.clicks == clicks, "joystick não clica")
	# Correr (segundo dedo).
	_touch(1, _center(_support._run_button), true)
	await _physics(3)
	_check(player.running, "Correr = RB")
	_touch(1, _center(_support._run_button), false)
	await _physics(3)
	_check(not player.running, "soltar Correr para de correr")
	_touch(0, LEFT + Vector2(0, -48), false)
	await _physics(3)
	_check(
		is_zero_approx(player._joy_axes.get(JOY_AXIS_LEFT_Y, 1.0)), "soltar o joystick zera o eixo"
	)
	var stopped := player.global_position
	await _physics(10)
	_check(player.global_position.is_equal_approx(stopped), "soltar o joystick para")
	# Olhar: arrastar na metade direita gira pelo analógico direito; soltar para.
	_touch(0, RIGHT, true)
	await _frames(1)
	for step in 3:
		_drag(0, RIGHT + Vector2(10 * (step + 1), 0), Vector2(10, 0))
		await _frames(1)
	await _physics(2)
	var turned := player.rotation.y
	_check(not is_equal_approx(turned, yaw), "arrastar à direita gira")
	_check(turned < yaw, "gira para a direita (yaw diminui)")
	_touch(0, RIGHT + Vector2(30, 0), false)
	await _physics(3)
	turned = player.rotation.y
	await _physics(10)
	_check(is_equal_approx(player.rotation.y, turned), "soltar o olhar para de girar")
	_check(
		is_zero_approx(player._joy_axes.get(JOY_AXIS_RIGHT_X, 1.0)),
		"soltar zera o analógico direito"
	)
	_check(_probe.clicks == clicks, "arrastar para olhar não clica")
	# Tocar sem arrastar na metade direita clica (passa a fala).
	await _tap(0, RIGHT)
	_check(_probe.clicks == clicks + 1, "toque sem arrasto à direita = um clique")
	# Interagir.
	await _tap(0, _center(_support._interact_button))
	_check(interacts[0] == 1, "Interagir = A (%d)" % interacts[0])
	# Troca de dispositivo com o dedo apertado: solta tudo e não repete a ação.
	_touch(0, LEFT, true)
	await _frames(1)
	_drag(0, LEFT + Vector2(0, -48), Vector2(0, -48))
	_touch(1, _center(_support._run_button), true)
	await _physics(3)
	_check(player.running, "segurando joystick e Correr")
	_key(KEY_F10)
	await _physics(3)
	_check(
		not _support.active and not _support._layer.visible,
		"teclado com dedo apertado desliga o toque"
	)
	_check(is_zero_approx(player._joy_axes.get(JOY_AXIS_LEFT_Y, 1.0)), "troca zera o joystick")
	_check(not player._joy_running(), "troca solta o Correr")
	stopped = player.global_position
	await _physics(10)
	_check(player.global_position.is_equal_approx(stopped), "troca: parada")
	_check(interacts[0] == 1, "troca não repete o Interagir")
	_check(_gamepad == null or not _gamepad.using_joypad, "toque não conta como controle")
	# Dedos que sobraram não fazem nada depois de desligar.
	_drag(0, LEFT + Vector2(0, -60), Vector2(0, -12))
	_touch(0, LEFT, false)
	_touch(1, _center(_support._run_button), false)
	await _physics(5)
	_check(player.global_position.is_equal_approx(stopped), "dedos antigos não andam")
	# Travada (desfecho): controles somem e nada anda.
	await _tap(0, Vector2(320, 20))
	player.locked = true
	await _frames(2)
	_check(not _support._stick_base.visible, "travada: sem joystick")
	_touch(0, LEFT, true)
	await _frames(1)
	_drag(0, LEFT + Vector2(0, -48), Vector2(0, -48))
	await _physics(5)
	_touch(0, LEFT, false)
	await _frames(2)
	_check(player.global_position.is_equal_approx(stopped), "travada: não anda")
	world.queue_free()
	await _frames(2)


func _finish() -> void:
	if _probe:
		_probe.queue_free()
	if _scene:
		_scene.queue_free()
	current_scene = null
	await _frames(3)
	print("TOUCH_RESULT checks=%d failures=%d" % [_checks, _failures])
	quit(int(_failures > 0))
