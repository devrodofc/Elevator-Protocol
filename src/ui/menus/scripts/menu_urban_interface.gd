extends CanvasLayer
## Navegação do menu urbano sobre a cidade em movimento.

const OriginalMenu = preload("res://src/ui/menus/scripts/menu.gd")
const Panels = preload("res://src/ui/menus/scripts/menu_urban_panels.gd")

@export_file("*.tscn") var campaign_scene := OriginalMenu.GAME_SCENE
@export_range(0.05, 0.35, 0.01, "suffix:s") var highlight_time := 0.16
@export_range(0.04, 0.20, 0.01, "suffix:s") var press_time := 0.10
@export_range(0.0, 0.75, 0.01) var shade_strength := 0.55
@export_range(190.0, 380.0, 1.0, "suffix:px") var shade_width := 320.0

var _buttons: Array[Button] = []
var _indicators: Array[ColorRect] = []
var _selection := PackedFloat32Array()
var _depression := PackedFloat32Array()
var _press_remaining := PackedFloat32Array()
var _pointer_mode := false
var _last_focus := -1
var _keyboard_axis := 0
var _held_axis := -1
var _opening_button: Button
var _starting := false
var _loading := true
var _joypad_bindings: Dictionary[StringName, InputEventJoypadButton] = {}

@onready var _shade: TextureRect = $Overlay/Shade
@onready var _stack: VBoxContainer = $Overlay/SafeArea/Stack
@onready var _actions: VBoxContainer = $Overlay/SafeArea/Stack/Actions
@onready var _panels: Panels = $Overlay/Panels


func _ready() -> void:
	_shade.offset_right = shade_width
	_shade.modulate.a = shade_strength
	for child in _actions.get_children():
		var button := child as Button
		var indicator := button.get_node("Indicator") as ColorRect
		var material := button.material as ShaderMaterial
		indicator.color = material.get_shader_parameter("accent")
		indicator.hide()
		var index := _buttons.size()
		_buttons.append(button)
		_indicators.append(indicator)
		_selection.append(0.0)
		_depression.append(0.0)
		_press_remaining.append(0.0)
		button.button_down.connect(_show_press.bind(index))
		button.focus_entered.connect(_remember_focus.bind(index))
	$Overlay/SafeArea/Stack/Actions/Start.pressed.connect(_start_campaign)
	$Overlay/SafeArea/Stack/Actions/Settings.pressed.connect(_open_settings)
	$Overlay/SafeArea/Stack/Actions/Credits.pressed.connect(_open_credits)
	$Overlay/SafeArea/Stack/Actions/Quit.pressed.connect(_open_quit)
	_panels.back_requested.connect(_return_to_menu)
	_panels.quit_confirmed.connect(_quit_game)
	_add_joypad_binding(&"ui_accept", JOY_BUTTON_A)
	_add_joypad_binding(&"ui_cancel", JOY_BUTTON_B)
	Audio.stop_music()
	MusicMenu.play_if_stopped()
	await _panels.restore_preferences()
	_loading = false
	_focus_relative(1)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if _starting or _loading:
		get_viewport().set_input_as_handled()
		return
	if _panels.visible:
		if event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			if not _panels.cancel_dropdown():
				_panels.request_back()
		return
	if event is InputEventMouseMotion:
		if event.relative != Vector2.ZERO:
			_pointer_mode = true
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			_pointer_mode = true
		return

	var direction := 0
	if (
		event.is_action_pressed("ui_up", true, true)
		or event.is_action_pressed("ui_focus_prev", true, true)
	):
		direction = -1
	elif (
		event.is_action_pressed("ui_down", true, true)
		or event.is_action_pressed("ui_focus_next", true, true)
	):
		direction = 1

	# Um movimento mantido no analógico conta como uma ação até voltar ao centro.
	if event is InputEventJoypadMotion:
		if direction == 0:
			if event.axis == _held_axis:
				_keyboard_axis = 0
		elif _keyboard_axis == direction:
			get_viewport().set_input_as_handled()
			return
		else:
			_keyboard_axis = direction
			_held_axis = event.axis

	if direction != 0:
		_pointer_mode = false
		_focus_relative(direction)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_accept"):
		_pointer_mode = false
		var focus := get_viewport().gui_get_focus_owner() as Button
		if focus == null or focus.disabled or not _buttons.has(focus):
			_focus_relative(1)


func _process(delta: float) -> void:
	if not visible or _starting or _panels.visible:
		return
	for index in _buttons.size():
		var button := _buttons[index]
		var focus_mode := Control.FOCUS_NONE if button.disabled else Control.FOCUS_ALL
		if button.focus_mode != focus_mode:
			button.focus_mode = focus_mode
		var selected := button.is_hovered() if _pointer_mode else button.has_focus()
		var active := not button.disabled and selected
		var amount := move_toward(_selection[index], float(active), delta / highlight_time)
		if button.disabled:
			amount = 0.0
		if not is_equal_approx(amount, _selection[index]):
			_selection[index] = amount
			var eased := smoothstep(0.0, 1.0, amount)
			button.set_instance_shader_parameter("selection", eased)
			_indicators[index].modulate.a = eased
			_indicators[index].visible = eased > 0.0

		var pressed := not button.disabled and (
			_press_remaining[index] > 0.0 or button.get_draw_mode() == BaseButton.DRAW_PRESSED
		)
		_press_remaining[index] = maxf(_press_remaining[index] - delta, 0.0)
		var response := move_toward(_depression[index], float(pressed), delta * 14.0)
		if button.disabled:
			response = 0.0
		if not is_equal_approx(response, _depression[index]):
			_depression[index] = response
			var eased := smoothstep(0.0, 1.0, response)
			button.set_instance_shader_parameter("depression", eased)


func _focus_relative(direction: int) -> void:
	var focus := get_viewport().gui_get_focus_owner() as Button
	var current := _buttons.find(focus)
	if current < 0 or focus.disabled:
		current = _last_focus
	if current < 0:
		current = -1 if direction > 0 else 0
	for offset in range(1, _buttons.size() + 1):
		var candidate := _buttons[posmod(current + direction * offset, _buttons.size())]
		if not candidate.disabled and candidate.is_visible_in_tree():
			candidate.grab_focus()
			return


func _remember_focus(index: int) -> void:
	if not _buttons[index].disabled:
		_last_focus = index


func _show_press(index: int) -> void:
	_press_remaining[index] = press_time


func _start_campaign() -> void:
	if _starting or _loading or _panels.visible or SceneTransition.is_busy():
		return
	if not ResourceLoader.exists(campaign_scene, "PackedScene"):
		push_warning("Cena de entrada indisponível: " + campaign_scene)
		return
	_starting = true
	MusicMenu.stop_music()
	SceneTransition.transition_to(campaign_scene)


func _open_settings() -> void:
	if _open_panel($Overlay/SafeArea/Stack/Actions/Settings):
		_panels.open_settings()


func _open_credits() -> void:
	if _open_panel($Overlay/SafeArea/Stack/Actions/Credits):
		_panels.open_credits()


func _open_quit() -> void:
	if _open_panel($Overlay/SafeArea/Stack/Actions/Quit):
		_panels.open_quit()


func _open_panel(button: Button) -> bool:
	if _starting or _loading or _panels.visible:
		return false
	_opening_button = button
	_stack.hide()
	return true


func _return_to_menu() -> void:
	_panels.close_panel()
	_pointer_mode = false
	_stack.show()
	_opening_button.grab_focus()


func _quit_game() -> void:
	if _starting or not _panels.visible:
		return
	_starting = true
	get_tree().quit()


func _add_joypad_binding(action: StringName, code: JoyButton) -> void:
	for event in InputMap.action_get_events(action):
		if event is InputEventJoypadButton:
			return
	var event := InputEventJoypadButton.new()
	event.button_index = code
	event.device = -1
	InputMap.action_add_event(action, event)
	_joypad_bindings[action] = event


func _exit_tree() -> void:
	for action in _joypad_bindings:
		InputMap.action_erase_event(action, _joypad_bindings[action])
