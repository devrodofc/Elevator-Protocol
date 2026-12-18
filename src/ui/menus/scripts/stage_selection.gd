extends Control
## Lista etapas e mantém o foco apenas nas ações disponíveis.

signal stage_requested(checkpoint: String)
signal back_requested

const SaveSelection = preload("res://src/ui/menus/scripts/save_selection.gd")

var _buttons: Dictionary[String, Button] = {}

@onready var _list: VBoxContainer = $Center/Panel/Content/Stages
@onready var _elevator: Label = $Center/Panel/Content/Elevator
@onready var _feedback: Label = $Center/Panel/Content/Feedback
@onready var _back: Button = $Center/Panel/Content/Back


func _ready() -> void:
	for entry in CampaignSaveStore.CHECKPOINTS:
		var button := Button.new()
		button.name = entry
		button.text = SaveSelection.CHECKPOINT_LABELS[entry]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.theme_type_variation = &"StageAction"
		button.custom_minimum_size.y = 23
		button.pressed.connect(_request_stage.bind(entry))
		_list.add_child(button)
		_buttons[entry] = button
		var status := Label.new()
		status.name = "Status"
		status.theme_type_variation = &"ModalMuted"
		status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		status.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(status)
		status.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		status.offset_right = -10
	_back.pressed.connect(back_requested.emit)


func show_stages(slot: int, problems: Dictionary, focus_stage: String) -> void:
	_elevator.text = tr("ELEVADOR %02d") % slot
	set_feedback("")
	var focus_order: Array[Button] = []
	for entry in _buttons:
		var button := _buttons[entry]
		var reason: String = problems[entry]
		button.disabled = not reason.is_empty()
		button.focus_mode = Control.FOCUS_NONE if button.disabled else Control.FOCUS_ALL
		button.mouse_default_cursor_shape = CURSOR_ARROW if button.disabled else CURSOR_POINTING_HAND
		button.accessibility_description = reason
		button.get_node("Status").text = reason
		if not button.disabled:
			focus_order.append(button)
	focus_order.append(_back)
	for index in focus_order.size():
		var button := focus_order[index]
		var previous := focus_order[posmod(index - 1, focus_order.size())]
		var next := focus_order[(index + 1) % focus_order.size()]
		button.focus_neighbor_top = button.get_path_to(previous)
		button.focus_neighbor_bottom = button.get_path_to(next)
		button.focus_previous = button.focus_neighbor_top
		button.focus_next = button.focus_neighbor_bottom
	var preferred: Button = _buttons.get(focus_stage)
	(preferred if preferred in focus_order else focus_order[0]).grab_focus()


func set_feedback(message: String) -> void:
	_feedback.text = message


func _request_stage(entry: String) -> void:
	if is_visible_in_tree() and not _buttons[entry].disabled:
		stage_requested.emit(entry)


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("ui_cancel") and not event.is_echo():
		get_viewport().set_input_as_handled()
		var audio := get_node_or_null(^"/root/Audio")
		if audio:
			audio.ui_cancel()
		back_requested.emit()
