extends Control
## Pointer controls for the gameplay camera, in the main viewport.

const DeskCamera = preload("res://src/gameplay/reception_25d/scripts/reception_camera.gd")
const FONT = preload("res://assets/fonts/pixeloid_sans_bold.ttf")
const NORMAL := Color(0.86, 0.88, 0.94, 0.5)
const HOVER := Color(0.15, 0.28, 0.55, 0.95)
const PRESSED := Color(1.0, 0.84, 0.24)

var camera: DeskCamera
var can_turn: Callable
var _left: Label
var _right: Label
var _pressed: Label
var _owns_press := false
var _focused := true
var _mouse_inside := true
## Último ponteiro veio do toque (mouse emulado): sem hover, a seta gira só com o dedo nela.
var _touch := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -1
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_left = _add_arrow("Left", "<", 0.0, 8.0)
	_right = _add_arrow("Right", ">", 1.0, -36.0)
	var window := get_window()
	_focused = window.has_focus()
	window.focus_entered.connect(_focus_entered)
	window.focus_exited.connect(_focus_exited)
	window.mouse_entered.connect(_mouse_entered)
	window.mouse_exited.connect(_mouse_exited)


func _add_arrow(arrow_name: String, glyph: String, edge: float, offset: float) -> Label:
	var arrow := Label.new()
	arrow.name = arrow_name
	arrow.text = glyph
	arrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	arrow.mouse_filter = MOUSE_FILTER_PASS
	arrow.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	arrow.add_theme_font_override("font", FONT)
	arrow.add_theme_font_size_override("font_size", 24)
	arrow.add_theme_color_override("font_color", NORMAL)
	add_child(arrow)
	arrow.anchor_left = edge
	arrow.anchor_right = edge
	arrow.anchor_top = 0.5
	arrow.anchor_bottom = 0.5
	arrow.offset_left = offset
	arrow.offset_right = offset + 28.0
	arrow.offset_top = -18.0
	arrow.offset_bottom = 18.0
	return arrow


func _process(_delta: float) -> void:
	visible = can_turn.call()
	if not visible or not _focused:
		_reset_turn()
		return
	var arrow := _hovered_arrow()
	if arrow != _pressed:
		_pressed = null
	var direction := 0.0
	if arrow:
		direction = 1.0 if arrow == _left else -1.0
	camera.request_turn(direction, _pressed != null)
	_update_color(_left, arrow)
	_update_color(_right, arrow)


func _hovered_arrow() -> Label:
	if _touch:
		return _pressed
	if not _mouse_inside:
		return null
	var arrow := get_viewport().gui_get_hovered_control() as Label
	if arrow != _left and arrow != _right:
		return null
	return arrow


func reserves_pointer(point: Vector2) -> bool:
	return _arrow_at(point) != null


func _arrow_at(point: Vector2) -> Label:
	if not _focused or not _mouse_inside or not can_turn.call():
		return null
	if _left.get_global_rect().has_point(point):
		return _left
	if _right.get_global_rect().has_point(point):
		return _right
	return null


func _input(event: InputEvent) -> void:
	var pointer := event as InputEventMouse
	if pointer:
		_touch = pointer.device == InputEvent.DEVICE_ID_EMULATION
		if _touch and _pressed and event is InputEventMouseMotion:
			if _arrow_at(pointer.position) != _pressed:
				_pressed = null
	var click := event as InputEventMouseButton
	if click == null or click.button_index != MOUSE_BUTTON_LEFT:
		return
	if click.pressed:
		_pressed = _arrow_at(click.position)
		_owns_press = _pressed != null
	elif _owns_press:
		_pressed = null
		_owns_press = false
		get_viewport().set_input_as_handled()
		return
	if _owns_press:
		get_viewport().set_input_as_handled()


func _update_color(arrow: Label, hovered: Label) -> void:
	var color := NORMAL
	if arrow == hovered:
		color = PRESSED if arrow == _pressed else HOVER
	if arrow.get_theme_color("font_color") != color:
		arrow.add_theme_color_override("font_color", color)


func _reset_turn() -> void:
	_pressed = null
	camera.stop_turn()
	_update_color(_left, null)
	_update_color(_right, null)


func _focus_entered() -> void:
	_focused = true


func _focus_exited() -> void:
	_focused = false
	_reset_turn()


func _mouse_entered() -> void:
	_mouse_inside = true


func _mouse_exited() -> void:
	_mouse_inside = false
	_pressed = null
	camera.request_turn(0.0, false)
