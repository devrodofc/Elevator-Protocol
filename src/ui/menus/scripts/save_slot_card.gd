extends MarginContainer
## Uma cabine. Recebe a apresentação do slot e emite intenções de interação.

signal focused(slot: int)
signal doors_closed(slot: int)
signal slot_pressed(slot: int)
signal trash_pressed(slot: int)
signal delete_confirmed(slot: int)
signal delete_canceled(slot: int)

const METAL := preload("res://src/gameplay/reception_25d/textures/elevator_01/metal.png")
const GOLD := Color("e8c547")
const CREAM := Color("e5e1d5")
const MUTED := Color("bdbbad")
const WARNING := Color("d9aa82")

var slot: int
var confirming: bool:
	get: return _confirmation.visible
var _available := false
var _selected := false
var _open := false
var _travel := 0.0
var _motion: Tween
var _frame_pressed := false
var _condition_color := CREAM

@onready var trash: Button = $Content/Header/Trash
@onready var primary: Button = $Content/Body/Display/Opening/Primary
@onready var confirm: Button = $Content/Body/Display/Opening/Confirmation/Actions/Delete
@onready var cancel: Button = $Content/Body/Display/Opening/Confirmation/Actions/Cancel
@onready var _number: Label = $Content/Header/Plate/Number
@onready var _opening: Control = $Content/Body/Display/Opening
@onready var _interior: Control = _opening.get_node("Interior")
@onready var _left: TextureRect = _opening.get_node("DoorLeft")
@onready var _right: TextureRect = _opening.get_node("DoorRight")
@onready var _action: Label = primary.get_node("Action")
@onready var _indicator: Label = $Content/Header/Indicator
@onready var _caption: Label = $Content/Body/Display/Status/Text/Caption
@onready var _detail: Label = $Content/Body/Display/Status/Text/Detail
@onready var _confirmation: Control = $Content/Body/Display/Opening/Confirmation


func _ready() -> void:
	primary.pressed.connect(_request_slot)
	trash.pressed.connect(func() -> void: trash_pressed.emit(slot))
	confirm.pressed.connect(func() -> void: delete_confirmed.emit(slot))
	cancel.pressed.connect(func() -> void: delete_canceled.emit(slot))
	for button in [primary, trash, confirm, cancel]:
		button.focus_entered.connect(func() -> void: focused.emit(slot))
	_opening.resized.connect(_update_doors)
	_update_doors()
	trash.draw.connect(_draw_trash)
	trash.mouse_entered.connect(trash.queue_redraw)
	trash.mouse_exited.connect(trash.queue_redraw)
	trash.focus_entered.connect(trash.queue_redraw)
	trash.focus_exited.connect(trash.queue_redraw)


func show_slot(
	id: int, occupied: bool, available: bool, caption: String, detail: String, warning: bool,
	indicator: String, action: String
) -> void:
	slot = id
	_available = available
	_number.text = tr("SLOT  %02d") % id
	_caption.text = caption
	_detail.text = detail
	_detail.visible = not detail.is_empty()
	_condition_color = WARNING if warning else CREAM
	_caption.modulate = _condition_color
	_detail.modulate = WARNING if warning else MUTED
	primary.mouse_default_cursor_shape = (
		Control.CURSOR_POINTING_HAND if available else Control.CURSOR_ARROW
	)
	primary.accessibility_name = "%s · %s" % [_number.text, tr(caption)]
	if not action.is_empty() and available:
		primary.accessibility_name += " · %s" % tr(action)
	primary.accessibility_description = tr(detail)
	trash.accessibility_name = tr("Excluir save do slot %d") % id
	trash.visible = occupied
	_indicator.text = indicator
	_indicator.modulate = _condition_color
	_action.text = action
	_action.visible = not action.is_empty()
	_action.modulate = Color(CREAM if available else WARNING, _action.modulate.a)
	reset_doors()
	set_confirmation(false)
	queue_redraw()


func set_confirmation(active: bool) -> void:
	_confirmation.visible = active
	primary.visible = not active
	trash.disabled = active
	trash.queue_redraw()


func set_selected(selected: bool) -> void:
	if _selected == selected:
		return
	_selected = selected
	queue_redraw()


func focus_target() -> Control:
	return cancel if confirming else primary


func set_open(open: bool, transfer := false) -> void:
	if _open == open:
		return
	_open = open
	if _motion:
		_motion.kill()
	var target := 1.0 if open else 0.0
	var duration := 0.40 if open else (0.18 if transfer else 0.35)
	_motion = create_tween()
	_motion.tween_method(_set_travel, _travel, target, duration * absf(target - _travel)) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if not open:
		_motion.finished.connect(func() -> void: doors_closed.emit(slot))


func reset_doors() -> void:
	if _motion:
		_motion.kill()
	_open = false
	_frame_pressed = false
	_set_travel(0.0)


func _set_travel(value: float) -> void:
	_travel = value
	_update_doors()


func _update_doors() -> void:
	var half := _opening.size.x * 0.5
	var door_size := Vector2(half, _opening.size.y)
	_left.size = door_size
	_right.size = door_size
	_left.position.x = -half * _travel
	_right.position.x = half * (1.0 + _travel)
	_interior.visible = _travel > 0.0
	var light := lerpf(0.64, 1.0, smoothstep(0.0, 0.33, _travel))
	_interior.modulate = Color(light, light, light)
	var opacity := smoothstep(0.4, 0.86, _travel)
	_action.modulate.a = opacity
	_confirmation.modulate.a = opacity


func _request_slot() -> void:
	if _available and not confirming:
		slot_pressed.emit(slot)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_frame_pressed = _available and not confirming
			if _frame_pressed:
				primary.grab_focus()
		elif _frame_pressed and Rect2(Vector2.ZERO, size).has_point(event.position):
			_frame_pressed = false
			_request_slot()
		if not event.pressed:
			_frame_pressed = false
		accept_event()


func _draw() -> void:
	draw_rect(Rect2(Vector2(0, 3), size), Color("080b0b"))
	draw_texture_rect(METAL, Rect2(1, 0, size.x - 2, size.y - 3), true, Color("89918a"))
	draw_rect(Rect2(2, 2, size.x - 4, 29), Color("222b2c"))
	draw_rect(Rect2(3, 31, size.x - 6, size.y - 36), Color("121a1b"))
	for x in [4.0, size.x - 10.0]:
		draw_rect(Rect2(x, 33, 6, size.y - 40), Color("394443"))
		draw_rect(Rect2(x, 33, 1, size.y - 40), Color("59605a"))
		for y in [12.0, size.y - 12.0]:
			draw_rect(Rect2(x, y, 2, 2), Color("a09779"))
	draw_rect(Rect2(3, size.y - 7, size.x - 6, 3), Color("6f7569"))
	var border := GOLD if _selected else Color("626a61")
	draw_rect(Rect2(0.5, 0.5, size.x - 1, size.y - 2), border, false, 1.0)
	draw_rect(Rect2(size.x * 0.5 - 8.0, 1, 16, 2), border)


func _draw_trash() -> void:
	var color := CREAM
	if trash.disabled:
		color = Color("716e61")
	elif trash.has_focus() or trash.is_hovered():
		color = GOLD
	var origin := (trash.size * 0.5).floor() - Vector2(7, 7)
	trash.draw_rect(Rect2(origin + Vector2(5, 0), Vector2(4, 2)), color)
	trash.draw_rect(Rect2(origin + Vector2(1, 2), Vector2(12, 2)), color)
	trash.draw_rect(Rect2(origin + Vector2(3, 5), Vector2(8, 8)), color, false, 1.0)
	trash.draw_rect(Rect2(origin + Vector2(5, 7), Vector2(1, 4)), color)
	trash.draw_rect(Rect2(origin + Vector2(8, 7), Vector2(1, 4)), color)
