extends CanvasLayer
## Navegação do menu urbano sobre a cidade em movimento.

const SaveSelection = preload("res://src/ui/menus/scripts/save_selection.gd")
const StageSelection = preload("res://src/ui/menus/scripts/stage_selection.gd")
const Panels = preload("res://src/ui/menus/scripts/menu_urban_panels.gd")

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
var _save_busy := false
var _stage_slot := 0
var _store := CampaignSaveStore.new()
var _shown_slots: Array[Dictionary] = []
var _joypad_bindings: Dictionary[StringName, InputEventJoypadButton] = {}

@onready var _shade: TextureRect = $Overlay/Shade
@onready var _stack: VBoxContainer = $Overlay/SafeArea/Stack
@onready var _actions: VBoxContainer = $Overlay/SafeArea/Stack/Actions
@onready var _panels: Panels = $Overlay/Panels
@onready var _saves: SaveSelection = $SaveSelection
@onready var _stages: StageSelection = $StageSelection
@onready var _start: Button = $Overlay/SafeArea/Stack/Actions/Start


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
	_start.pressed.connect(_start_campaign)
	_saves.slot_requested.connect(_open_slot)
	_saves.delete_requested.connect(_delete_slot)
	_saves.back_requested.connect(_close_saves)
	_stages.stage_requested.connect(_start_replay)
	_stages.back_requested.connect(_close_stages)
	var backdrop: ColorRect = _saves.get_node("Backdrop")
	backdrop.color.a = 0.90
	$Overlay/SafeArea/Stack/Actions/Settings.pressed.connect(_open_settings)
	$Overlay/SafeArea/Stack/Actions/Credits.pressed.connect(_open_credits)
	$Overlay/SafeArea/Stack/Actions/Quit.pressed.connect(_open_quit)
	_panels.back_requested.connect(_return_to_menu)
	_panels.quit_confirmed.connect(_quit_game)
	_add_joypad_binding(&"ui_accept", JOY_BUTTON_A)
	_add_joypad_binding(&"ui_cancel", JOY_BUTTON_B)
	Audio.play_track(Audio.TRACK_MENU)
	await _panels.restore_preferences()
	_loading = false
	var origin := CampaignRun.take_replay_return_slot()
	if origin > 0:
		$Overlay.hide()
		_show_stages(origin)
	else:
		_focus_relative(1)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if _starting or _loading or _saves.visible or _stages.visible:
		if (
			_starting or _loading
			or (_stages.visible and _save_busy)
			or (event is InputEventMouseButton and event.double_click)
			or (event.is_echo() and event.is_action_pressed("ui_accept", true))
		):
			get_viewport().set_input_as_handled()
		return
	if _panels.visible:
		if event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			var audio := get_node_or_null(^"/root/Audio")
			if audio:
				audio.ui_cancel()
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
	if not visible or _starting or _saves.visible or _stages.visible or _panels.visible:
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
	if _starting or _loading or _panels.visible or _saves.visible or _stages.visible:
		return
	if SceneTransition.is_busy():
		return
	$Overlay.hide()
	_saves.show()
	_refresh_saves()


func _close_saves() -> void:
	if _save_busy or _starting:
		return
	_saves.hide()
	$Overlay.show()
	_pointer_mode = false
	_start.grab_focus()


func _open_slot(slot: int) -> void:
	if not _begin_save_action():
		return
	var metadata := _store.validate_slot(slot)
	var creating: bool = metadata.status == CampaignSaveStore.Status.EMPTY
	var shown := _shown_slots[slot - 1]
	if creating != (shown.status == CampaignSaveStore.Status.EMPTY) \
		or metadata.get("completed", false) != shown.get("completed", false):
		_refresh_saves(slot)
		_saves.set_feedback("O slot mudou. Selecione novamente.")
		set_deferred("_save_busy", false)
		return
	if metadata.get("completed", false):
		_show_stages(slot)
		set_deferred("_save_busy", false)
		return
	var result: Dictionary
	if creating:
		result = CampaignRun.start_new_campaign(slot, _store)
	else:
		result = CampaignRun.continue_slot(slot, _store)
	if result.error == OK:
		_starting = true
		MusicMenu.stop_music()
		return
	var message := (
		"Não foi possível criar a campanha." if creating else "Não foi possível carregar o save."
	)
	match result.get("status"):
		CampaignSaveStore.Status.CORRUPT:
			message = "Este save está corrompido."
		CampaignSaveStore.Status.INCOMPATIBLE:
			message = "Esta versão do save não é compatível."
	if result.error == ERR_UNAVAILABLE and metadata.has("checkpoint") and not creating:
		message = "Esta etapa ainda não está disponível."
	_save_failed(slot, result, message)


func _delete_slot(slot: int) -> void:
	if not _begin_save_action():
		return
	var result := _store.delete_slot(slot)
	if result.error != OK:
		_save_failed(slot, result, "Não foi possível excluir o save.")
		return
	_refresh_saves(slot)
	var message := "Campanha excluída."
	if result.get("cleanup_pending", false):
		message = "Campanha excluída. Limpeza de arquivos pendente."
	_saves.set_feedback(message)
	set_deferred("_save_busy", false)


func _begin_save_action() -> bool:
	if _save_busy or _starting or not _saves.visible or SceneTransition.is_busy():
		return false
	_save_busy = true
	return true


func _save_failed(slot: int, result: Dictionary, message: String) -> void:
	push_warning("Slot %d · %s" % [slot, result.get("message", error_string(result.error))])
	_refresh_saves(slot)
	_saves.set_feedback(message)
	set_deferred("_save_busy", false)


func _refresh_saves(focus_slot := 1) -> void:
	_shown_slots = _store.list_slots()
	_saves.show_slots(_shown_slots, focus_slot)


func _show_stages(slot: int, focus_stage := "") -> bool:
	var result := CampaignRun.replay_stages(slot, _store)
	if result.error != OK:
		_report_replay_error(slot, result)
		_show_elevators(slot)
		_saves.set_feedback(result.message)
		return false
	_stage_slot = slot
	_saves.hide()
	_stages.show()
	_stages.show_stages(slot, result.stages, focus_stage)
	return true


func _close_stages() -> void:
	if not _save_busy and not _starting and _stages.visible:
		_show_elevators(_stage_slot)


func _show_elevators(slot: int) -> void:
	_stage_slot = 0
	_stages.hide()
	_saves.show()
	_refresh_saves(slot)


func _start_replay(entry: String) -> void:
	if _save_busy or _starting or not _stages.visible or SceneTransition.is_busy():
		return
	_save_busy = true
	var slot := _stage_slot
	var result := CampaignRun.start_replay(slot, entry, _store)
	if result.error == OK:
		_starting = true
		MusicMenu.stop_music()
		return
	if _show_stages(slot, entry):
		_report_replay_error(slot, result)
		_stages.set_feedback(result.message)
	set_deferred("_save_busy", false)


func _report_replay_error(slot: int, result: Dictionary) -> void:
	push_warning("Replay do slot %d · %s" % [slot, result.get("detail", result.message)])


func _open_settings() -> void:
	if _open_panel($Overlay/SafeArea/Stack/Actions/Settings):
		_panels.open_settings()


func _open_credits() -> void:
	if _open_panel($Overlay/SafeArea/Stack/Actions/Credits):
		_panels.open_credits()
		Audio.play_track(Audio.TRACK_CREDITOS)


func _open_quit() -> void:
	if _open_panel($Overlay/SafeArea/Stack/Actions/Quit):
		_panels.open_quit()


func _open_panel(button: Button) -> bool:
	if _starting or _loading or _panels.visible or _saves.visible or _stages.visible:
		return false
	_opening_button = button
	_stack.hide()
	return true


func _return_to_menu() -> void:
	_panels.close_panel()
	Audio.play_track(Audio.TRACK_MENU) # saindo dos créditos: volta a do menu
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
