extends SceneTree
## Controle (gamepad) simulado: InputEventJoypadButton/Motion, sem controle físico.
## Confere estado: ações acionadas, ponteiro virtual ligado/desligado ao trocar de dispositivo,
## pausa por Start/B e protagonista do Dia 5 parada sem entrada. Exige user:// isolado:
##   qa="$(mktemp -d)"
##   ELEVATOR_QA_DIR="$qa" ELEVATOR_REPLAY_QA_DIR="$qa" XDG_DATA_HOME="$qa/data" \
##     XDG_CONFIG_HOME="$qa/config" XDG_CACHE_HOME="$qa/cache" \
##     godot --headless --fixed-fps 60 --path . -s res://tests/input/gamepad_support_test.gd

const RECEPTION := "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
const DAY5 := "res://src/gameplay/day5/scenes/day5.tscn"
const PAUSE := "res://src/ui/menus/scenes/pause.tscn"
const PLAYER := "res://src/gameplay/day5/scripts/day5_player.gd"


## Registra o que chega ao fim da fila (depois das telas, antes do GamepadSupport).
class Probe:
	extends Node

	var actions: Array[String] = []
	var raw_ui_right := 0
	var clicks: Array[InputEventMouseButton] = []
	var motions := 0
	var wheels := 0
	var consume_accept := false
	var accepts := 0

	func _input(event: InputEvent) -> void:
		var action := event as InputEventAction
		if action:
			actions.append("%s:%s" % [action.action, "down" if action.pressed else "up"])
		elif event is InputEventJoypadMotion and event.is_action_pressed("ui_right"):
			raw_ui_right += 1
		var button := event as InputEventMouseButton
		if button:
			if button.button_index == MOUSE_BUTTON_LEFT:
				clicks.append(button)
			elif button.pressed:
				wheels += 1
		elif event is InputEventMouseMotion:
			motions += 1

	func _unhandled_input(event: InputEvent) -> void:
		if event is InputEventJoypadButton and event.is_action_pressed("ui_accept"):
			accepts += 1
			if consume_accept:
				get_viewport().set_input_as_handled()


var _checks := 0
var _failures := 0
var _support: Node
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


func _button(index: JoyButton, pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = index
	event.pressed = pressed
	Input.parse_input_event(event)


func _axis(axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)


## Troca a "cena atual" por um nó vazio com o caminho dado (o GamepadSupport só olha o caminho).
func _fake_scene(path: String) -> void:
	if _scene:
		_scene.free()
	_scene = Node.new()
	_scene.scene_file_path = path
	root.add_child(_scene)
	current_scene = _scene


## Os eventos chegam aos nós já na escala do conteúdo (stretch), não em pixels da janela.
func _window_to_viewport(point: Vector2) -> Vector2:
	return root.get_final_transform().affine_inverse() * point


func _run() -> void:
	_support = root.get_node_or_null(^"GamepadSupport")
	_check(_support != null, "autoload GamepadSupport registrado")
	if _support == null:
		_finish()
		return
	_probe = Probe.new()
	root.add_child(_probe)
	await _frames(2)
	_input_map()
	await _stick_navigation()
	await _pointer()
	await _pause()
	await _day5_player()
	_finish()


func _input_map() -> void:
	var accept := InputMap.action_get_events(&"ui_accept")
	var cancel := InputMap.action_get_events(&"ui_cancel")
	_check(
		accept.any(func(e): return e is InputEventJoypadButton and e.button_index == JOY_BUTTON_A),
		"ui_accept tem A"
	)
	_check(
		cancel.any(func(e): return e is InputEventJoypadButton and e.button_index == JOY_BUTTON_B),
		"ui_cancel tem B"
	)
	_check(
		accept.any(func(e): return e is InputEventKey and e.keycode == KEY_SPACE),
		"ui_accept mantém Espaço"
	)
	_check(
		cancel.any(func(e): return e is InputEventKey and e.keycode == KEY_ESCAPE),
		"ui_cancel mantém Esc"
	)
	var right := InputMap.action_get_events(&"ui_right")
	_check(not right.any(func(e): return e is InputEventJoypadMotion), "ui_right sem eixo cru")
	_check(right.any(func(e): return e is InputEventJoypadButton), "ui_right mantém o direcional")
	_check(right.any(func(e): return e is InputEventKey), "ui_right mantém a seta")


## Fora das cenas de ponteiro/andar: uma inclinação = um aperto, mesmo com várias leituras.
func _stick_navigation() -> void:
	_fake_scene("res://src/gameplay/prologue/prologue.tscn")
	_probe.actions.clear()
	for value in [0.1, 0.4, 0.6, 0.8, 1.0, 0.9, 0.7]:
		_axis(JOY_AXIS_LEFT_X, value)
		await _frames(1)
	await _frames(2)
	_check(_probe.actions == ["ui_right:down"], "um ui_right por inclinação: %s" % [_probe.actions])
	_check(_probe.raw_ui_right == 0, "eixo cru não aciona ui_right")
	_axis(JOY_AXIS_LEFT_X, 0.0)
	await _frames(3)
	_check(_probe.actions == ["ui_right:down", "ui_right:up"], "solta ao voltar ao centro")
	_axis(JOY_AXIS_LEFT_Y, -1.0)
	await _frames(2)
	_axis(JOY_AXIS_LEFT_Y, 0.0)
	await _frames(2)
	_check(
		_probe.actions.slice(2) == ["ui_up:down", "ui_up:up"],
		"vertical vira ui_up: %s" % [_probe.actions]
	)
	# Na cena de andar (Dia 5) o analógico não navega.
	_fake_scene(DAY5)
	_probe.actions.clear()
	_axis(JOY_AXIS_LEFT_X, 1.0)
	await _frames(2)
	_axis(JOY_AXIS_LEFT_X, 0.0)
	await _frames(2)
	_check(_probe.actions.is_empty(), "Dia 5: analógico não vira ui_*: %s" % [_probe.actions])
	_check(_support.cursor.x < 0.0, "Dia 5: sem ponteiro virtual")


func _pointer() -> void:
	_fake_scene(RECEPTION)
	# Começa no mouse: tecla qualquer.
	var key := InputEventKey.new()
	key.keycode = KEY_SHIFT
	key.pressed = true
	Input.parse_input_event(key)
	await _frames(2)
	_check(not _support.using_joypad, "teclado: controle fora de uso")
	_check(not _support.pointer_active(), "teclado: ponteiro desligado")
	# Analógico dentro da zona morta não liga nem move nada.
	_probe.motions = 0
	_axis(JOY_AXIS_LEFT_X, 0.15)
	await _frames(10)
	_check(not _support.using_joypad, "zona morta não liga o controle")
	_check(_probe.motions == 0, "zona morta não move o ponteiro")
	_axis(JOY_AXIS_LEFT_X, 0.0)
	await _frames(2)
	# Inclinado: liga e move para a direita; sem ações ui_* na recepção.
	_probe.actions.clear()
	_axis(JOY_AXIS_LEFT_X, 1.0)
	await _frames(2)
	_check(_support.using_joypad and _support.pointer_active(), "analógico liga o ponteiro")
	var start: Vector2 = _support.cursor
	var mouse_start := root.get_mouse_position()
	await _frames(10)
	var moved: Vector2 = _support.cursor
	_check(
		moved.x > start.x and is_equal_approx(moved.y, start.y),
		"ponteiro anda: %s -> %s" % [start, moved]
	)
	_check(_probe.motions > 0, "ponteiro emite movimento de mouse")
	_check(_probe.actions.is_empty(), "recepção: analógico não vira ui_*: %s" % [_probe.actions])
	var mouse_now := root.get_mouse_position()
	_check(
		mouse_now.x > mouse_start.x, "mouse do jogo acompanha: %s -> %s" % [mouse_start, mouse_now]
	)
	_axis(JOY_AXIS_LEFT_X, 0.0)
	await _frames(2)
	var rest: Vector2 = _support.cursor
	_probe.motions = 0
	await _frames(15)
	_check(_support.cursor == rest and _probe.motions == 0, "sem entrada, ponteiro parado")
	# A sem tela que use ui_accept: clique esquerdo no ponteiro (aperta e solta).
	_probe.clicks.clear()
	_button(JOY_BUTTON_A, true)
	await _frames(2)
	_button(JOY_BUTTON_A, false)
	await _frames(2)
	_check(_probe.clicks.size() == 2, "A vira um clique: %d eventos" % _probe.clicks.size())
	if _probe.clicks.size() == 2:
		_check(_probe.clicks[0].pressed and not _probe.clicks[1].pressed, "aperta e solta")
		var at := _probe.clicks[0].position
		_check(
			at.is_equal_approx(_window_to_viewport(rest)),
			"clique no ponteiro: %s vs %s" % [at, rest]
		)
	# A usado como ui_accept (balão, narração): sem clique duplicado.
	_probe.clicks.clear()
	_probe.consume_accept = true
	var accepts := _probe.accepts
	_button(JOY_BUTTON_A, true)
	await _frames(2)
	_button(JOY_BUTTON_A, false)
	await _frames(2)
	_probe.consume_accept = false
	_check(_probe.accepts == accepts + 1, "A acionou ui_accept")
	_check(_probe.clicks.is_empty(), "ui_accept consumido: sem clique")
	# Analógico direito: rolagem sob o ponteiro.
	_probe.wheels = 0
	_axis(JOY_AXIS_RIGHT_Y, 1.0)
	await _frames(12)
	_axis(JOY_AXIS_RIGHT_Y, 0.0)
	await _frames(2)
	_check(_probe.wheels > 0, "analógico direito rola")
	# Mouse real: desliga o ponteiro virtual; A não clica mais.
	OS.delay_msec(200)
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(10, 10)
	motion.relative = Vector2(3, 0)
	Input.parse_input_event(motion)
	await _frames(2)
	_check(not _support.using_joypad and not _support.pointer_active(), "mouse desliga o ponteiro")
	_probe.clicks.clear()
	_button(JOY_BUTTON_A, true)
	await _frames(2)
	_button(JOY_BUTTON_A, false)
	await _frames(2)
	_check(_support.using_joypad, "botão do controle religa o controle")
	# Em pausa, o ponteiro não clica.
	paused = true
	_probe.clicks.clear()
	_button(JOY_BUTTON_A, true)
	await _frames(2)
	_button(JOY_BUTTON_A, false)
	await _frames(2)
	paused = false
	_check(_probe.clicks.is_empty(), "pausado: A não clica")


func _pause() -> void:
	_fake_scene(DAY5)
	var pause: CanvasLayer = (load(PAUSE) as PackedScene).instantiate()
	_scene.add_child(pause)
	await _frames(2)
	_button(JOY_BUTTON_B, true)
	await _frames(2)
	_button(JOY_BUTTON_B, false)
	_check(not paused, "B fora da pausa não pausa")
	_button(JOY_BUTTON_START, true)
	await _frames(2)
	_button(JOY_BUTTON_START, false)
	await _frames(1)
	_check(paused and pause.overlay.visible, "Start pausa")
	_check(root.gui_get_focus_owner() == pause.continue_button, "foco no Continuar")
	# Direcional navega o menu de pausa (foco).
	_button(JOY_BUTTON_DPAD_DOWN, true)
	await _frames(2)
	_button(JOY_BUTTON_DPAD_DOWN, false)
	await _frames(1)
	_check(root.gui_get_focus_owner() != pause.continue_button, "direcional move o foco")
	# Analógico em pausa vira ui_down (uma vez).
	var focus := root.gui_get_focus_owner()
	_axis(JOY_AXIS_LEFT_Y, 1.0)
	await _frames(3)
	_axis(JOY_AXIS_LEFT_Y, 0.0)
	await _frames(2)
	_check(root.gui_get_focus_owner() != focus, "analógico move o foco na pausa")
	_button(JOY_BUTTON_B, true)
	await _frames(2)
	_button(JOY_BUTTON_B, false)
	await _frames(1)
	_check(not paused and not pause.overlay.visible, "B retoma")
	_button(JOY_BUTTON_START, true)
	await _frames(2)
	_button(JOY_BUTTON_START, false)
	_check(paused, "Start pausa de novo")
	_button(JOY_BUTTON_START, true)
	await _frames(2)
	_button(JOY_BUTTON_START, false)
	await _frames(1)
	_check(not paused, "Start retoma")
	pause.queue_free()
	await _frames(2)


func _day5_player() -> void:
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
	await _frames(3)
	var origin := player.global_position
	var yaw := player.rotation.y
	await physics_frame
	await physics_frame
	await physics_frame
	_check(player.global_position.is_equal_approx(origin), "Dia 5: parada sem entrada")
	_axis(JOY_AXIS_LEFT_Y, -0.15)
	_axis(JOY_AXIS_RIGHT_X, 0.1)
	for i in 10:
		await physics_frame
	_check(player.global_position.is_equal_approx(origin), "Dia 5: zona morta não anda")
	_check(is_equal_approx(player.rotation.y, yaw), "Dia 5: zona morta não gira")
	_axis(JOY_AXIS_LEFT_Y, -1.0)
	for i in 10:
		await physics_frame
	var walked := player.global_position
	_check(walked.z < origin.z - 0.1, "Dia 5: analógico anda para a frente: %s" % walked)
	_check(not player.running, "Dia 5: anda sem correr")
	_button(JOY_BUTTON_RIGHT_SHOULDER, true)
	for i in 3:
		await physics_frame
	_check(player.running, "Dia 5: RB corre")
	_button(JOY_BUTTON_RIGHT_SHOULDER, false)
	_axis(JOY_AXIS_LEFT_Y, 0.0)
	for i in 3:
		await physics_frame
	var stopped := player.global_position
	for i in 10:
		await physics_frame
	_check(player.global_position.is_equal_approx(stopped), "Dia 5: solta e para")
	_check(not player.running, "Dia 5: solta e não corre")
	_axis(JOY_AXIS_RIGHT_X, 1.0)
	for i in 5:
		await physics_frame
	_axis(JOY_AXIS_RIGHT_X, 0.0)
	await physics_frame
	var turned := player.rotation.y
	_check(not is_equal_approx(turned, yaw), "Dia 5: analógico direito gira")
	for i in 5:
		await physics_frame
	_check(is_equal_approx(player.rotation.y, turned), "Dia 5: solta e não gira")
	_button(JOY_BUTTON_A, true)
	await _frames(2)
	_button(JOY_BUTTON_A, false)
	await _frames(1)
	_check(interacts[0] == 1, "Dia 5: A interage (%d)" % interacts[0])
	player.locked = true
	_button(JOY_BUTTON_A, true)
	await _frames(2)
	_button(JOY_BUTTON_A, false)
	_axis(JOY_AXIS_LEFT_Y, -1.0)
	for i in 5:
		await physics_frame
	_check(interacts[0] == 1, "Dia 5: travada não interage")
	_check(player.global_position.is_equal_approx(stopped), "Dia 5: travada não anda")
	_axis(JOY_AXIS_LEFT_Y, 0.0)
	await _frames(2)
	world.queue_free()
	await _frames(2)


func _finish() -> void:
	if _probe:
		_probe.queue_free()
	if _scene:
		_scene.queue_free()
	current_scene = null
	await _frames(3)
	print("GAMEPAD_RESULT checks=%d failures=%d" % [_checks, _failures])
	quit(int(_failures > 0))
