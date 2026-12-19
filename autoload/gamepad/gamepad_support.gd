extends Node
## Controle (gamepad) no jogo todo, sem mudar teclado e mouse.
##
## - A confirma (ui_accept) e B volta (ui_cancel) fora do menu também (o menu já ligava os dois só
##   enquanto aberto).
## - O analógico esquerdo vira UM aperto de ui_left/right/up/down por inclinação (com histerese):
##   o evento cru do eixo, ligado direto às ações, contava como um aperto a cada leitura e pulava
##   várias falas ou itens de uma vez. O direcional continua nas ações, como antes.
## - Na recepção (Dias 1 a 4 e tutorial), que depende de clique, o analógico esquerdo move o
##   ponteiro do mouse e A, quando nenhuma tela usou o ui_accept, clica onde ele está. O analógico
##   direito (vertical) rola a página sob o ponteiro (livro de regras).
## - O ponteiro ganha um cursor desenhado em gamepad_cursor.gd (só enquanto `pointer_active()`).
## - Mexer o mouse, o teclado ou tocar na tela devolve o controle ao mouse/teclado
##   (`using_joypad` = false).
## Pausa (Start/B) fica em pause.gd; andar, correr e olhar no Dia 5 ficam em day5_player.gd.

const GamepadCursorScript := preload("res://autoload/gamepad/gamepad_cursor.gd")

## Cenas cuja jogabilidade é por clique: o analógico esquerdo vira ponteiro.
const POINTER_SCENES: Array[String] = [
	"res://src/gameplay/reception_25d/scenes/reception_3d.tscn",
	"res://src/gameplay/reception_25d/scenes/tutorial_3d.tscn",
	"res://src/gameplay/prologue/tutorial_after_prologue.tscn",
]
## Cenas em que o analógico esquerdo anda (day5_player.gd): ele não navega ui_*.
const WALK_SCENES: Array[String] = [
	"res://src/gameplay/day5/scenes/day5_reception.tscn",
	"res://src/gameplay/day5/scenes/day5.tscn",
]
const NAVIGATION := {
	JOY_AXIS_LEFT_X: [&"ui_left", &"ui_right"],
	JOY_AXIS_LEFT_Y: [&"ui_up", &"ui_down"],
}
const NAV_PRESS := 0.5
const NAV_RELEASE := 0.3
const DEADZONE := 0.2
## Velocidade do ponteiro com o analógico no máximo, em alturas de janela por segundo.
const CURSOR_SPEED := 1.1
const SCROLL_INTERVAL := 0.08
## Eventos criados aqui (cliques, movimento, rolagem) não contam como mouse do jogador.
const SYNTHETIC_DEVICE := 0x6a70
## Movimento real logo após um warp_mouse é o eco do próprio warp.
const WARP_ECHO_MSEC := 120
## Intervalo do log do analógico esquerdo, em segundos (só com ELEVATOR_PAD_DEBUG=1).
const DEBUG_STICK_INTERVAL := 2.0

## Último dispositivo usado foi o controle.
var using_joypad := false
## Posição do ponteiro, em pixels da janela.
var cursor := Vector2(-1.0, -1.0)

var _axes: Dictionary[int, float] = {}
var _nav_pressed: Dictionary[int, StringName] = {}
var _clicking := false
var _scroll_wait := 0.0
var _warped_at := -WARP_ECHO_MSEC
## Diagnóstico: ELEVATOR_PAD_DEBUG=1 imprime botões, cliques e cursor. Desligado, não custa nada.
var _debug := OS.get_environment("ELEVATOR_PAD_DEBUG") == "1"
var _debug_unseen := -1
var _debug_stick_wait := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bind_button(&"ui_accept", JOY_BUTTON_A)
	_bind_button(&"ui_cancel", JOY_BUTTON_B)
	for actions: Array in NAVIGATION.values():
		for action: StringName in actions:
			for event in InputMap.action_get_events(action):
				if event is InputEventJoypadMotion:
					InputMap.action_erase_event(action, event)
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	add_child(GamepadCursorScript.new())


func _bind_button(action: StringName, button: JoyButton) -> void:
	for event in InputMap.action_get_events(action):
		if event is InputEventJoypadButton and event.button_index == button:
			return
	var event := InputEventJoypadButton.new()
	event.device = -1
	event.button_index = button
	InputMap.action_add_event(action, event)


## O ponteiro virtual está valendo: controle em uso, numa cena de clique, mouse livre e sem pausa.
func pointer_active() -> bool:
	return (
		using_joypad
		and not get_tree().paused
		and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE
		and _scene_in(POINTER_SCENES)
	)


func _scene_in(paths: Array[String]) -> bool:
	var scene := get_tree().current_scene
	return scene != null and scene.scene_file_path in paths


func _input(event: InputEvent) -> void:
	if event.device == SYNTHETIC_DEVICE:
		return
	if event is InputEventJoypadButton:
		using_joypad = true
		if _debug:
			_debug_unseen = event.button_index
			_debug_log("botao", "index=%d pressed=%s" % [event.button_index, event.pressed])
		if not event.pressed and event.button_index == JOY_BUTTON_A and _clicking:
			_clicking = false
			_send_click(false)
	elif event is InputEventJoypadMotion:
		_axes[event.axis] = event.axis_value
		if absf(event.axis_value) > DEADZONE:
			using_joypad = true
		_navigate(event.axis, event.axis_value)
	elif event is InputEventMouseMotion:
		if Time.get_ticks_msec() - _warped_at > WARP_ECHO_MSEC and event.relative != Vector2.ZERO:
			_use_mouse()
	elif (
		event is InputEventMouseButton
		or event is InputEventScreenTouch
		or event is InputEventScreenDrag
		or (event is InputEventKey and event.pressed)
	):
		_use_mouse()


func _unhandled_input(event: InputEvent) -> void:
	var button := event as InputEventJoypadButton
	if _debug and button != null:
		_debug_unseen = -1
		var detail := "index=%d pressed=%s" % [button.button_index, button.pressed]
		_debug_log("_unhandled_input RECEBEU", detail)
	if button == null or not button.pressed or button.button_index != JOY_BUTTON_A:
		return
	if not pointer_active() or _clicking:
		if _debug:
			_debug_log("clique NAO enviado", "_clicking=%s" % _clicking)
		return
	# Nenhuma tela usou o A como ui_accept (balão, narração, relatório): vira clique.
	if cursor.x < 0.0:
		cursor = _real_mouse(Vector2(get_tree().root.size))
	_clicking = true
	_send_click(true)
	if _debug:
		_debug_log("clique sintetico ENVIADO", "")
	get_viewport().set_input_as_handled()


func _use_mouse() -> void:
	if not using_joypad:
		return
	using_joypad = false
	cursor = Vector2(-1.0, -1.0)


## Inclinar o analógico esquerdo = um aperto da ação; ela solta ao voltar perto do centro.
func _navigate(axis: int, value: float) -> void:
	if not NAVIGATION.has(axis):
		return
	var held: StringName = _nav_pressed.get(axis, &"")
	var wanted := held
	if absf(value) < NAV_RELEASE:
		wanted = &""
	elif absf(value) >= NAV_PRESS:
		wanted = NAVIGATION[axis][0 if value < 0.0 else 1]
	if wanted != &"" and not _navigates():
		wanted = &""
	if wanted == held:
		return
	if held != &"":
		_send_action(held, false)
		_nav_pressed.erase(axis)
	if wanted != &"":
		_send_action(wanted, true)
		_nav_pressed[axis] = wanted


## O analógico esquerdo navega menus e falas, salvo onde ele é ponteiro ou anda (fora da pausa).
func _navigates() -> bool:
	return get_tree().paused or not (_scene_in(POINTER_SCENES) or _scene_in(WALK_SCENES))


func _send_action(action: StringName, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	event.strength = 1.0 if pressed else 0.0
	event.device = SYNTHETIC_DEVICE
	Input.parse_input_event(event)


func _process(delta: float) -> void:
	if _debug:
		_debug_tick(delta)
	if not pointer_active():
		_scroll_wait = 0.0
		return
	var window := Vector2(get_tree().root.size)
	if window.x <= 0.0 or window.y <= 0.0:
		return
	var stick := _stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y)
	if cursor.x < 0.0:
		cursor = _real_mouse(window)
	if stick != Vector2.ZERO:
		var previous := cursor
		cursor += stick * CURSOR_SPEED * window.y * delta
		cursor = cursor.clamp(Vector2.ZERO, window - Vector2.ONE)
		if cursor != previous:
			_move_pointer(cursor - previous)
	var scroll := _stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y).y
	_scroll_wait -= delta
	if scroll != 0.0 and _scroll_wait <= 0.0:
		_scroll_wait = SCROLL_INTERVAL
		var wheel := MOUSE_BUTTON_WHEEL_DOWN if scroll > 0.0 else MOUSE_BUTTON_WHEEL_UP
		_send_mouse_button(wheel, true, absf(scroll))
		_send_mouse_button(wheel, false, absf(scroll))


## Diagnóstico: botão que não chegou a _unhandled_input foi consumido antes; e o cursor a cada 2 s.
func _debug_tick(delta: float) -> void:
	if _debug_unseen >= 0:
		_debug_log("_unhandled_input NAO recebeu (consumido antes)", "index=%d" % _debug_unseen)
		_debug_unseen = -1
	_debug_stick_wait -= delta
	if _debug_stick_wait <= 0.0 and _stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y) != Vector2.ZERO:
		_debug_stick_wait = DEBUG_STICK_INTERVAL
		_debug_log("analogico", "")


func _debug_log(what: String, extra: String) -> void:
	var scene := get_tree().current_scene
	var path := scene.scene_file_path if scene else "<nenhuma>"
	var state := (
		"using_joypad=%s paused=%s mouse_mode=%d"
		% [using_joypad, get_tree().paused, Input.mouse_mode]
	)
	print(
		(
			"[PAD] %s %s | %s cena=%s pointer_active=%s cursor=%s"
			% [what, extra, state, path, pointer_active(), cursor]
		)
	)


## Vetor do analógico com zona morta radial; zero sem entrada.
func _stick(x_axis: int, y_axis: int) -> Vector2:
	var raw := Vector2(_axes.get(x_axis, 0.0), _axes.get(y_axis, 0.0))
	var length := raw.length()
	if length <= DEADZONE:
		return Vector2.ZERO
	return raw / length * minf((length - DEADZONE) / (1.0 - DEADZONE), 1.0)


func _real_mouse(window: Vector2) -> Vector2:
	if DisplayServer.has_feature(DisplayServer.FEATURE_MOUSE):
		var screen := DisplayServer.mouse_get_position() - DisplayServer.window_get_position()
		var local := Vector2(screen)
		if Rect2(Vector2.ZERO, window).has_point(local):
			return local
	return window * 0.5


func _move_pointer(relative: Vector2) -> void:
	_warped_at = Time.get_ticks_msec()
	Input.warp_mouse(cursor)
	var motion := InputEventMouseMotion.new()
	motion.device = SYNTHETIC_DEVICE
	motion.position = cursor
	motion.global_position = cursor
	motion.relative = relative
	motion.screen_relative = relative
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT if _clicking else 0
	Input.parse_input_event(motion)


func _send_click(pressed: bool) -> void:
	_send_mouse_button(MOUSE_BUTTON_LEFT, pressed, 1.0)


func _send_mouse_button(index: MouseButton, pressed: bool, factor: float) -> void:
	var click := InputEventMouseButton.new()
	click.device = SYNTHETIC_DEVICE
	click.button_index = index
	click.pressed = pressed
	click.factor = factor
	click.position = cursor
	click.global_position = cursor
	if index == MOUSE_BUTTON_LEFT and pressed:
		click.button_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(click)


## Controle desligado com o analógico inclinado: zera os eixos e solta o que estava apertado.
func _on_joy_connection_changed(_device: int, connected: bool) -> void:
	if connected:
		return
	for axis: int in _axes.keys():
		_axes[axis] = 0.0
		_navigate(axis, 0.0)
	if _clicking:
		_clicking = false
		_send_click(false)
