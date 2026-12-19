extends SceneTree
## Cursor visível do ponteiro virtual (gamepad_cursor.gd): estado, posição, tamanho, mouse_filter.
## Exige user:// isolado:
##   qa="$(mktemp -d)"
##   ELEVATOR_QA_DIR="$qa" ELEVATOR_REPLAY_QA_DIR="$qa" XDG_DATA_HOME="$qa/data" \
##     XDG_CONFIG_HOME="$qa/config" XDG_CACHE_HOME="$qa/cache" \
##     godot --headless --fixed-fps 60 --path . -s res://tests/input/gamepad_cursor_test.gd

const CursorScript := preload("res://autoload/gamepad/gamepad_cursor.gd")
const RECEPTION := "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
const DAY5 := "res://src/gameplay/day5/scenes/day5.tscn"

var _checks := 0
var _failures := 0
var _support: Node
var _layer: CanvasLayer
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


func _axis(axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)


func _button(index: JoyButton, pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = index
	event.pressed = pressed
	Input.parse_input_event(event)


func _fake_scene(path: String) -> void:
	if _scene:
		_scene.free()
	_scene = Node.new()
	_scene.scene_file_path = path
	root.add_child(_scene)
	current_scene = _scene


func _run() -> void:
	_support = root.get_node_or_null(^"GamepadSupport")
	_check(_support != null, "autoload GamepadSupport registrado")
	if _support == null:
		_finish()
		return
	for child in _support.get_children():
		if child is CanvasLayer:
			_layer = child
	_check(_layer != null and _layer.get_script() == CursorScript, "GamepadSupport cria o cursor")
	if _layer == null:
		_finish()
		return
	await _frames(2)
	_fake_scene(RECEPTION)
	var key := InputEventKey.new()
	key.keycode = KEY_SHIFT
	key.pressed = true
	Input.parse_input_event(key)
	await _frames(2)
	_check(_layer.layer >= 100, "camada alta: %d" % _layer.layer)
	_check(
		_layer.arrow.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"cursor ignora cliques (mouse_filter)"
	)
	_check(not _layer.arrow.visible, "teclado: cursor oculto")
	# Evento de gamepad liga o cursor.
	_axis(JOY_AXIS_LEFT_X, 1.0)
	await _frames(8)
	_check(_layer.arrow.visible, "gamepad: cursor visível")
	var window := Vector2(root.size)
	var pointer: Vector2 = _support.cursor
	_check(
		Rect2(Vector2.ZERO, window).has_point(pointer), "ponteiro dentro da janela: %s" % [pointer]
	)
	var expected := root.get_final_transform().affine_inverse() * pointer
	_check(
		_layer.arrow.position.is_equal_approx(expected),
		"cursor == ponteiro virtual: %s vs %s" % [_layer.arrow.position, expected]
	)
	# Tamanho segue a constante, proporcional à janela.
	var scale_y := root.get_final_transform().get_scale().y
	_check(
		is_equal_approx(_layer.height * scale_y, CursorScript.CURSOR_SIZE * window.y / 1080.0),
		"altura segue CURSOR_SIZE: %f px" % (_layer.height * scale_y)
	)
	_check(
		is_equal_approx(CursorScript.height_for_window(1080.0), CursorScript.CURSOR_SIZE),
		"1080p: altura == CURSOR_SIZE"
	)
	# O cursor segue o ponteiro e não sai da janela, mesmo com o analógico no limite.
	_axis(JOY_AXIS_LEFT_X, 1.0)
	_axis(JOY_AXIS_LEFT_Y, 1.0)
	await _frames(240)
	pointer = _support.cursor
	_check(
		Rect2(Vector2.ZERO, window).has_point(pointer),
		"no limite, dentro da janela: %s" % [pointer]
	)
	_check(
		_layer.arrow.position.is_equal_approx(
			root.get_final_transform().affine_inverse() * pointer
		),
		"cursor segue o ponteiro no limite"
	)
	_axis(JOY_AXIS_LEFT_X, 0.0)
	_axis(JOY_AXIS_LEFT_Y, 0.0)
	await _frames(2)
	# Pausa esconde (o ponteiro virtual não atua em pausa).
	paused = true
	await _frames(2)
	_check(not _layer.arrow.visible, "pausado: cursor oculto")
	paused = false
	await _frames(2)
	_check(_layer.arrow.visible, "fora da pausa: cursor volta")
	# Cena sem ponteiro virtual (Dia 5 em primeira pessoa).
	_fake_scene(DAY5)
	await _frames(3)
	_check(not _layer.arrow.visible, "Dia 5: cursor oculto")
	_fake_scene(RECEPTION)
	await _frames(3)
	_check(_layer.arrow.visible, "recepção: cursor volta")
	# Toque desliga.
	var touch := InputEventScreenTouch.new()
	touch.index = 0
	touch.position = Vector2(20, 20)
	touch.pressed = true
	Input.parse_input_event(touch)
	await _frames(3)
	_check(not _layer.arrow.visible, "toque: cursor oculto")
	_check(not _support.using_joypad, "toque devolve o controle ao toque")
	# Gamepad de novo liga (botão); reinicia visível e dentro da janela.
	touch.pressed = false
	Input.parse_input_event(touch)
	await _frames(2)
	_button(JOY_BUTTON_X, true)
	await _frames(3)
	_button(JOY_BUTTON_X, false)
	await _frames(3)
	_check(_layer.arrow.visible, "botão do controle religa o cursor")
	pointer = _support.cursor
	_check(
		Rect2(Vector2.ZERO, window).has_point(pointer), "reinício dentro da janela: %s" % [pointer]
	)
	# Mouse real desliga.
	OS.delay_msec(200)
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(10, 10)
	motion.relative = Vector2(3, 0)
	Input.parse_input_event(motion)
	await _frames(3)
	_check(not _layer.arrow.visible, "mouse: cursor oculto")
	_finish()


func _finish() -> void:
	print("GAMEPAD_CURSOR_RESULT checks=%d failures=%d" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
