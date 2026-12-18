extends Node
## Toque (celular/tablet) no jogo todo, sem mudar teclado, mouse nem controle.
##
## Liga com a tela de toque (aparelho móvel, ou o primeiro toque) e desliga ao usar mouse, teclado
## ou controle; ao desligar, solta tudo o que estava apertado e devolve a emulação do mouse.
## Enquanto ligado, o dedo 0 vira mouse aqui (e não na emulação da Godot), para que um toque nos
## controles virtuais não clique também no que está por baixo:
## - Fora deles, tocar é clicar e arrastar move o mouse com o botão apertado. Nas cenas de clique
##   (recepção e tutorial), arrastar também rola como a roda do mouse (livro de regras).
## - Pausa (canto superior direito): o mesmo Start do controle, onde a cena tem menu de pausa.
## - Dia 5, enquanto dá para andar: joystick na metade esquerda (analógico esquerdo), arrastar na
##   direita gira a câmera (analógico direito), "Correr" segura o RB e "Interagir" aperta o A.
##   Tocar e soltar sem arrastar na metade direita clica (passa a fala). Os eventos são os do
##   controle, lidos por day5_player.gd: nada novo anda, gira ou interage.
## - Em retrato, um aviso pede para girar o aparelho.

const Gamepad := preload("res://autoload/gamepad/gamepad_support.gd")
const Player := preload("res://src/gameplay/day5/scripts/day5_player.gd")
const FONT := preload("res://assets/fonts/pixeloid_sans_bold.ttf")

const ROTATE_HINT := "Gire o aparelho para jogar na horizontal."
const RUN_LABEL := "Correr"
const INTERACT_LABEL := "Interagir"

## Eventos de controle criados aqui usam o mesmo aparelho sintético do GamepadSupport, que os
## ignora (não são o controle do jogador); o mouse feito do toque usa o da emulação da Godot.
const DEVICE := Gamepad.SYNTHETIC_DEVICE
const MOUSE_DEVICE := InputEvent.DEVICE_ID_EMULATION
## Alvo mínimo de toque, em pixels da viewport.
const MIN_TARGET := 64.0
const MARGIN := 12.0
const BUTTON_SIZE := 64.0
const STICK_RADIUS := 48.0
## Graus girados por pixel arrastado na metade direita.
const LOOK_DEGREES_PER_PIXEL := 0.3
## Até onde o dedo pode andar e ainda contar como toque (não arrasto) na metade direita.
const TAP_SLOP := 10.0
## Pixels arrastados por "clique" da roda e rolagem correspondente (desk_modal rola 85 por clique).
const WHEEL_STEP := 16.0
const WHEEL_FACTOR := 0.35
const JOY_DEADZONE := 0.2


## Botão ou disco desenhado; o toque é tratado no TouchSupport (não recebe mouse).
class Pad:
	extends Control

	var label := ""
	var round := true
	var held := false

	func _ready() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var fill := Color(0.08, 0.09, 0.12, 0.55 if held else 0.35)
		var line := Color(0.86, 0.88, 0.94, 0.9 if held else 0.6)
		if round:
			var radius := minf(size.x, size.y) * 0.5
			draw_circle(size * 0.5, radius, fill)
			draw_arc(size * 0.5, radius - 1.0, 0.0, TAU, 40, line, 2.0)
		else:
			draw_rect(Rect2(Vector2.ZERO, size), fill)
			draw_rect(Rect2(Vector2.ZERO, size), line, false, 2.0)
		if label.is_empty():
			return
		var text := tr(label)
		var font_size := 11
		var width := FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var baseline := size.y * 0.5 + font_size * 0.35
		draw_string(
			FONT,
			Vector2((size.x - width) * 0.5, baseline),
			text,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			font_size,
			line
		)


## Toque em uso: controles virtuais visíveis e o dedo 0 vira mouse aqui.
var active := false

var _layer: CanvasLayer
var _pause_button: Pad
var _run_button: Pad
var _interact_button: Pad
var _stick_base: Pad
var _stick_knob: Pad
var _hint: Control

var _emulate_saved := true
var _scene_id := 0
var _pause_node: Node
## Dedo 0 apertou o mouse (feito aqui ou, no toque que ligou, pela emulação da Godot).
var _mouse_down := false
var _wheel_accum := 0.0
## Última posição do dedo 0, na viewport.
var _last_point := Vector2.ZERO
var _stick_touch := -1
var _stick_origin := Vector2.ZERO
var _stick := Vector2.ZERO
var _look_touch := -1
var _look_start := Vector2.ZERO
var _look_moved := false
var _look_accum := Vector2.ZERO
var _look_sent := false
var _run_touch := -1
var _interact_touch := -1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_emulate_saved = Input.emulate_mouse_from_touch
	_build()
	if (
		DisplayServer.is_touchscreen_available()
		and (OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios"))
	):
		_set_active(true)
	_refresh()


func _build() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 90
	_layer.visible = false
	add_child(_layer)
	_hint = ColorRect.new()
	(_hint as ColorRect).color = Color(0.0, 0.0, 0.0, 0.8)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var message := Label.new()
	message.text = ROTATE_HINT
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.add_theme_font_override("font", FONT)
	message.add_theme_font_size_override("font_size", 16)
	message.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hint.add_child(message)
	_stick_base = _pad("", true, Vector2.ONE * STICK_RADIUS * 2.0)
	_stick_knob = _pad("", true, Vector2.ONE * STICK_RADIUS)
	_run_button = _pad(RUN_LABEL, true, Vector2.ONE * BUTTON_SIZE)
	_interact_button = _pad(INTERACT_LABEL, true, Vector2.ONE * BUTTON_SIZE)
	_pause_button = _pad("II", false, Vector2.ONE * 48.0)
	_layer.add_child(_hint)


func _pad(text: String, is_round: bool, pad_size: Vector2) -> Pad:
	var pad := Pad.new()
	pad.label = text
	pad.round = is_round
	pad.size = pad_size
	pad.visible = false
	_layer.add_child(pad)
	return pad


func _input(event: InputEvent) -> void:
	if event.device == DEVICE:
		return
	var touch := event as InputEventScreenTouch
	if touch:
		if not active:
			_set_active(true)
			# A emulação da Godot já apertou o mouse neste toque: ele segue como clique comum.
			_mouse_down = touch.pressed and touch.index == 0
			_refresh()
			return
		_touch(touch)
		return
	var drag := event as InputEventScreenDrag
	if drag:
		if active:
			_drag(drag)
		return
	if event.device == MOUSE_DEVICE and event is InputEventMouse:
		return
	if active and _other_device(event):
		_set_active(false)


## Mouse, teclado ou controle do jogador (não o que o toque ou o GamepadSupport geram).
func _other_device(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		return true
	var motion := event as InputEventMouseMotion
	if motion:
		return motion.relative != Vector2.ZERO
	var key := event as InputEventKey
	if key:
		return key.pressed
	var button := event as InputEventJoypadButton
	if button:
		return button.pressed
	var axis := event as InputEventJoypadMotion
	if axis:
		return absf(axis.axis_value) > JOY_DEADZONE
	return false


func _set_active(value: bool) -> void:
	if active == value:
		return
	_release_all()
	active = value
	Input.emulate_mouse_from_touch = _emulate_saved if not value else false
	_refresh()


func _touch(event: InputEventScreenTouch) -> void:
	var index := event.index
	if index == 0:
		_last_point = event.position
	if event.pressed:
		var pad := _pad_at(event.position)
		if pad == _pause_button:
			_send_button(JOY_BUTTON_START, true)
			_send_button(JOY_BUTTON_START, false)
		elif pad == _run_button and _run_touch < 0:
			_run_touch = index
			_send_button(JOY_BUTTON_RIGHT_SHOULDER, true)
		elif pad == _interact_button and _interact_touch < 0:
			_interact_touch = index
			_send_button(JOY_BUTTON_A, true)
		elif pad != null:
			pass
		elif _walk_mode():
			if event.position.x < _visible_rect().get_center().x:
				if _stick_touch < 0:
					_stick_touch = index
					_stick_origin = _stick_center(event.position)
					_stick = Vector2.ZERO
			elif _look_touch < 0:
				_look_touch = index
				_look_start = event.position
				_look_moved = false
		elif index == 0 and not _mouse_down:
			_mouse_down = true
			_wheel_accum = 0.0
			_send_mouse_button(MOUSE_BUTTON_LEFT, true, event.position, 1.0)
			return
		else:
			return
		get_viewport().set_input_as_handled()
		_refresh()
		return
	var handled := true
	if index == _run_touch:
		_run_touch = -1
		_send_button(JOY_BUTTON_RIGHT_SHOULDER, false)
	elif index == _interact_touch:
		_interact_touch = -1
		_send_button(JOY_BUTTON_A, false)
	elif index == _stick_touch:
		_stick_touch = -1
		_set_stick(Vector2.ZERO)
	elif index == _look_touch:
		_look_touch = -1
		if not _look_moved and _walk_mode():
			_send_mouse_button(MOUSE_BUTTON_LEFT, true, event.position, 1.0)
			_send_mouse_button(MOUSE_BUTTON_LEFT, false, event.position, 1.0)
	elif index == 0 and _mouse_down:
		_mouse_down = false
		_send_mouse_button(MOUSE_BUTTON_LEFT, false, event.position, 1.0)
		handled = false
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()
	_refresh()


func _drag(event: InputEventScreenDrag) -> void:
	var index := event.index
	if index == 0:
		_last_point = event.position
	if index == _stick_touch:
		_set_stick(((event.position - _stick_origin) / STICK_RADIUS).limit_length(1.0))
	elif index == _look_touch:
		_look_accum += event.relative
		if event.position.distance_to(_look_start) > TAP_SLOP:
			_look_moved = true
	elif index == 0 and _mouse_down:
		_send_mouse_motion(event.position, event.relative)
		if _scene_in(Gamepad.POINTER_SCENES):
			_scroll(event.position, event.relative.y)
		return
	else:
		return
	get_viewport().set_input_as_handled()


## Arrastar com um dedo rola como a roda: o conteúdo acompanha o dedo.
func _scroll(position: Vector2, amount: float) -> void:
	_wheel_accum += amount
	while absf(_wheel_accum) >= WHEEL_STEP:
		var wheel := MOUSE_BUTTON_WHEEL_UP if _wheel_accum > 0.0 else MOUSE_BUTTON_WHEEL_DOWN
		_wheel_accum -= signf(_wheel_accum) * WHEEL_STEP
		_send_mouse_button(wheel, true, position, WHEEL_FACTOR)
		_send_mouse_button(wheel, false, position, WHEEL_FACTOR)


func _process(delta: float) -> void:
	var scene := get_tree().current_scene
	var scene_id := scene.get_instance_id() if scene else 0
	if scene_id != _scene_id:
		_scene_id = scene_id
		_pause_node = _find_pause(scene)
		_release_all()
	if active and not _walk_mode():
		_release_walk()
	_send_look(delta)
	_refresh()


## Arrasto acumulado no quadro vira o analógico direito, que day5_player.gd gira em
## joy_look_speed graus por segundo (com zona morta, compensada aqui).
func _send_look(delta: float) -> void:
	if _look_accum != Vector2.ZERO and delta > 0.0:
		var player := _player()
		var speed: float = player.joy_look_speed if player else 140.0
		var tilt := _look_accum * LOOK_DEGREES_PER_PIXEL / (speed * delta)
		var length := tilt.length()
		var raw := tilt / length * minf(JOY_DEADZONE + length * (1.0 - JOY_DEADZONE), 1.0)
		_look_accum = Vector2.ZERO
		_look_sent = true
		_send_axis(JOY_AXIS_RIGHT_X, raw.x)
		_send_axis(JOY_AXIS_RIGHT_Y, raw.y)
	elif _look_sent:
		_look_sent = false
		_send_axis(JOY_AXIS_RIGHT_X, 0.0)
		_send_axis(JOY_AXIS_RIGHT_Y, 0.0)


func _set_stick(value: Vector2) -> void:
	if value == _stick:
		return
	_stick = value
	_send_axis(JOY_AXIS_LEFT_X, value.x)
	_send_axis(JOY_AXIS_LEFT_Y, value.y)


## Solta joystick, olhar e botões do Dia 5.
func _release_walk() -> void:
	_stick_touch = -1
	_set_stick(Vector2.ZERO)
	_look_touch = -1
	_look_accum = Vector2.ZERO
	if _look_sent:
		_look_sent = false
		_send_axis(JOY_AXIS_RIGHT_X, 0.0)
		_send_axis(JOY_AXIS_RIGHT_Y, 0.0)
	if _run_touch >= 0:
		_run_touch = -1
		_send_button(JOY_BUTTON_RIGHT_SHOULDER, false)
	if _interact_touch >= 0:
		_interact_touch = -1
		_send_button(JOY_BUTTON_A, false)


func _release_all() -> void:
	_release_walk()
	if _mouse_down:
		_mouse_down = false
		_send_mouse_button(MOUSE_BUTTON_LEFT, false, _last_point, 1.0)


## Dá para andar no Dia 5: protagonista solta e com o mouse preso (fora de falas ao telefone,
## introdução e desfechos).
func _walk_mode() -> bool:
	if not active or get_tree().paused or not _scene_in(Gamepad.WALK_SCENES):
		return false
	var player := _player()
	return (
		player != null and not player.locked and Player.mouse_request == Input.MOUSE_MODE_CAPTURED
	)


func _player() -> Node:
	for node in get_tree().get_nodes_in_group(Player.GROUP):
		if node.is_inside_tree() and not node.is_queued_for_deletion():
			return node
	return null


func _scene_in(paths: Array[String]) -> bool:
	var scene := get_tree().current_scene
	return scene != null and scene.scene_file_path in paths


func _find_pause(scene: Node) -> Node:
	if scene == null:
		return null
	for node in scene.find_children("*", "CanvasLayer", true, false):
		if node.has_method("pause_game") and node.has_method("is_blocked"):
			return node
	return null


func _pause_available() -> bool:
	return (
		active
		and not get_tree().paused
		and is_instance_valid(_pause_node)
		and _pause_node.is_inside_tree()
		and not _pause_node.is_blocked()
	)


func _pad_at(point: Vector2) -> Pad:
	for pad: Pad in [_pause_button, _run_button, _interact_button]:
		if pad.visible and _target(pad).has_point(point):
			return pad
	return null


## Área de toque do botão: o desenho, crescido até o alvo mínimo.
func _target(pad: Pad) -> Rect2:
	var rect := pad.get_global_rect()
	return rect.grow_individual(
		maxf((MIN_TARGET - rect.size.x) * 0.5, 0.0),
		maxf((MIN_TARGET - rect.size.y) * 0.5, 0.0),
		maxf((MIN_TARGET - rect.size.x) * 0.5, 0.0),
		maxf((MIN_TARGET - rect.size.y) * 0.5, 0.0)
	)


func _visible_rect() -> Rect2:
	return get_viewport().get_visible_rect()


## Parte visível da viewport dentro da área segura do aparelho (entalhe, barras do sistema).
func _safe_rect() -> Rect2:
	var visible_rect := _visible_rect()
	var safe := Rect2(DisplayServer.get_display_safe_area())
	if safe.size.x <= 0.0 or safe.size.y <= 0.0:
		return visible_rect
	safe.position -= Vector2(DisplayServer.window_get_position())
	var local := get_tree().root.get_final_transform().affine_inverse() * safe
	var rect := local.intersection(visible_rect)
	if rect.size.x < visible_rect.size.x * 0.5 or rect.size.y < visible_rect.size.y * 0.5:
		return visible_rect
	return rect


func _stick_center(point: Vector2) -> Vector2:
	var area := _safe_rect().grow(-MARGIN - STICK_RADIUS)
	return point.clamp(area.position, area.end) if area.has_area() else point


func _refresh() -> void:
	if _layer == null:
		return
	_layer.visible = active
	if not active:
		for pad: Pad in [_pause_button, _stick_base, _stick_knob, _run_button, _interact_button]:
			pad.visible = false
		return
	var area := _safe_rect().grow(-MARGIN)
	var window := Vector2(get_tree().root.size)
	_hint.visible = window.y > window.x
	_pause_button.visible = _pause_available()
	_pause_button.position = Vector2(area.end.x - _pause_button.size.x, area.position.y)
	var walk := _walk_mode()
	for pad: Pad in [_stick_base, _stick_knob, _run_button, _interact_button]:
		pad.visible = walk
	if not walk:
		return
	_interact_button.position = area.end - _interact_button.size
	_run_button.position = _interact_button.position - Vector2(0.0, BUTTON_SIZE + MARGIN)
	var center := _stick_origin
	if _stick_touch < 0:
		center = Vector2(area.position.x + STICK_RADIUS, area.end.y - STICK_RADIUS)
	_stick_base.position = center - _stick_base.size * 0.5
	_stick_knob.position = center + _stick * STICK_RADIUS - _stick_knob.size * 0.5
	_set_held(_stick_knob, _stick_touch >= 0)
	_set_held(_run_button, _run_touch >= 0)
	_set_held(_interact_button, _interact_touch >= 0)


func _set_held(pad: Pad, held: bool) -> void:
	if pad.held != held:
		pad.held = held
		pad.queue_redraw()


func _send_button(index: JoyButton, pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = DEVICE
	event.button_index = index
	event.pressed = pressed
	event.pressure = 1.0 if pressed else 0.0
	Input.parse_input_event(event)


func _send_axis(axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = DEVICE
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)


## Os eventos entram pela janela: posições da viewport voltam a pixels da janela.
func _window_point(point: Vector2) -> Vector2:
	return get_tree().root.get_final_transform() * point


func _send_mouse_button(index: MouseButton, pressed: bool, point: Vector2, factor: float) -> void:
	var click := InputEventMouseButton.new()
	click.device = MOUSE_DEVICE
	click.button_index = index
	click.pressed = pressed
	click.factor = factor
	click.position = _window_point(point)
	click.global_position = click.position
	if pressed and index == MOUSE_BUTTON_LEFT:
		click.button_mask = MOUSE_BUTTON_MASK_LEFT
	elif _mouse_down:
		click.button_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(click)


func _send_mouse_motion(point: Vector2, relative: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.device = MOUSE_DEVICE
	motion.position = _window_point(point)
	motion.global_position = motion.position
	motion.relative = get_tree().root.get_final_transform().basis_xform(relative)
	motion.screen_relative = motion.relative
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(motion)
