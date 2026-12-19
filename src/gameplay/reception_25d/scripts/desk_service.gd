extends Node
## I3 presentation: physical consultation + one logical result. The departure belongs to the presentation (I4).
signal decision_processed(result: Dictionary)
signal closing_line_finished(visit_id: String)
const Models = preload("res://src/gameplay/reception_25d/scripts/desk_models.gd")
const Picker = preload("res://src/gameplay/reception_25d/scripts/desk_picker.gd")
const Modal = preload("res://src/gameplay/reception_25d/scripts/desk_modal.gd")
const Paper = preload("res://src/gameplay/reception_25d/scripts/paper_dialogue.gd")
const Session = preload("res://src/gameplay/scripts/reception_session.gd")
var presentation: Node2D
var picker: Picker
var modal: Modal
var paper: Paper
var book: StaticBody3D
var clipboard: StaticBody3D
var buttons: Dictionary = {}
var confirm: StaticBody3D
var selected_floor: int = 0
var result: Dictionary = {}
var _confirming: bool = false
var _confirmation: Tween
var _visit_id: String
var _generation: int
var _camera_mode: int
var _debug_mode: int
var _mouse_mode: Input.MouseMode
var _modal_locked: bool = false
var _cancelled: bool = false
var _marta_present: bool = false
## Bumped on every modal open/close, so an automatic flash only closes its own opening.
var _modal_serial: int = 0
var _waiting_closing_line: bool = false
var panel_highlight := 0.0
var _panel_caps: Dictionary[StaticBody3D, StandardMaterial3D] = {}
var _key_travel: Dictionary[StaticBody3D, Tween] = {}
var status: Label3D
var _book_notice: Tween


func _ready() -> void:
	presentation = get_parent()
	var room: Node3D = presentation.get_node("RoomViewport/Room")
	var anchors: Node3D = room.get_node("ReceptionDesk/ServiceObjects")
	picker = Picker.new()
	picker.room_view = presentation.get_node("RoomView")
	picker.room_viewport = presentation.get_node("RoomViewport")
	picker.camera = room.get_node("ReceptionCamera")
	add_child(picker)
	modal = Modal.new()
	modal.picker = picker
	modal.hinge_seconds = presentation.book_open_seconds
	modal.travel_seconds = presentation.consultation_approach_seconds
	modal.return_seconds = presentation.consultation_return_seconds
	modal.book_offset = presentation.book_view_offset
	modal.clipboard_offset = presentation.clipboard_view_offset
	add_child(modal)
	book = Models.book_at(anchors.get_node("BookRest"), modal.left_page, modal.right_page)
	clipboard = Models.clipboard_at(anchors.get_node("ClipboardRest"), modal.floors)
	modal.book = book.visual_root
	modal.clipboard = clipboard.visual_root
	modal.hinge = modal.book.get_node("Hinge")
	modal.changed.connect(_modal_changed)
	book.hover_changed.connect(modal.set_book_hover)
	book.activated.connect(func(): _open("book"))
	clipboard.activated.connect(func(): _open("clipboard"))
	_refresh_book()
	paper = Paper.new()
	paper.fixed_to_actor = presentation.fixed_paper
	presentation.actor.add_child(paper)
	paper.dialogue.finished.connect(_on_line_finished)
	_build_panel(anchors.get_node("PanelRest"))
	presentation.visit_reached_service.connect(_arrived)
	presentation.get_node("ElevatorUI/Selection").hide()


func attach_actor(ground: Node3D) -> void:
	paper.reparent(ground, false)


func _build_panel(anchor: Node3D) -> void:
	Models.panel_case(anchor)
	var codes := [5, 6, 3, 4, 1, 2, -1, 999]
	for i in codes.size():
		var code: int = codes[i]
		var title := str(code) if code > 0 and code < 999 else ("S" if code == -1 else "X")
		var at := Vector2(-0.086 + (i % 2) * 0.172, -0.196 + floori(i * 0.5) * 0.104)
		var button := _panel_key(anchor, title, at, Vector2(0.145, 0.080))
		button.activated.connect(select_floor.bind(code))
		buttons[code] = button
	confirm = _panel_key(anchor, "CONFIRMAR", Vector2(0, 0.218), Vector2(0.32, 0.065))
	confirm.activated.connect(confirm_selection)
	# The game HUD already exposes this status. The preview fixture still shows it in 3D.
	status = Label3D.new()
	status.font = Models.FONT
	status.font_size = 20
	status.pixel_size = 0.0033
	status.position = Vector3(0, -0.31, 0.045)
	status.outline_size = 0
	status.text = "Aguarde o visitante"
	anchor.add_child(status)


func _panel_key(
	anchor: Node3D, title: String, at: Vector2, size: Vector2
) -> StaticBody3D:
	var button := Models.button(anchor, title, at, size, Color("#CCCCCC"))
	var cap := button.visual_root.get_child(0) as MeshInstance3D
	_panel_caps[button] = cap.get_active_material(0) as StandardMaterial3D
	button.set_available(false)
	button.activated.connect(_press_key.bind(button))
	return button


func _press_key(button: StaticBody3D) -> void:
	if _key_travel.has(button):
		_key_travel[button].kill()
	var travel := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_key_travel[button] = travel
	# Move the entire body, so the cap, its legend and its pick volume travel together.
	travel.tween_property(button, "position:y", Models.PANEL_KEY_HEIGHT - 0.012, 0.045)
	travel.tween_interval(0.055)
	travel.tween_property(button, "position:y", Models.PANEL_KEY_HEIGHT, 0.12)
	travel.tween_callback(func() -> void: _key_travel.erase(button))
	# A02 confirmar, A03 recusar (X), A01 teclas de andar (1-6 e S).
	if button == confirm:
		Audio.play_id(&"A02")
	elif button == buttons.get(999):
		Audio.play_id(&"A03")
	else:
		Audio.play_id(&"A01")


func _paint_panel() -> void:
	for key in _panel_caps:
		var cap: StandardMaterial3D = _panel_caps[key]
		var color := Color("#CCCCCC")
		if key.selected:
			color = Color("#BA827D") if key == buttons[999] else Color("#C5B488")
		elif key == confirm and key.available:
			color = Color("#AABDA9")
		var brightness := 1.0 if key.available or key.selected else 0.68
		cap.albedo_color = color * Color(brightness, brightness, brightness)
		cap.emission_enabled = true
		cap.emission = Color("#BA827D") if panel_highlight > 0.0 else color
		cap.emission_energy_multiplier = (
			0.19 + 0.25 * float(key.hovered) + 0.35 * float(key.selected) + 0.40 * panel_highlight
		)


func _arrived(id: String) -> void:
	if _cancelled or not _visit_id.is_empty() or id != presentation.session.current_visit_id:
		return
	_visit_id = id
	_generation = presentation.session.generation
	# Only closing visits hold Confirm until their line ends (their return starts there). Day 4
	# questions and Geraldo are normal services: their multi-page balloons must not lock the keypad.
	_waiting_closing_line = presentation.is_closing_visit()
	paper.present(presentation.visit_entry, presentation.actor, presentation.visual, picker.camera)
	status.text = "Escolha · X: recusar · OK"
	_refresh_panel()


func _matches_current_visit() -> bool:
	return not _cancelled and not _visit_id.is_empty() and _visit_id == presentation.session.current_visit_id \
		and _generation == presentation.session.generation


func _valid() -> bool:
	return _matches_current_visit() and not SceneTransition.is_busy()


func _on_line_finished() -> void:
	if not _waiting_closing_line:
		return
	_waiting_closing_line = false
	if _matches_current_visit() and presentation.is_closing_visit():
		closing_line_finished.emit(_visit_id)
	_refresh_panel()


func _can_choose() -> bool:
	return _valid() and presentation.session.state == Session.State.SERVING \
		and modal.kind.is_empty() and not _confirming and result.is_empty() and not _marta_present


func _can_confirm() -> bool:
	return _can_choose() and selected_floor != 0 and not _waiting_closing_line


## Scripted visits can allow only some buttons (Lucas: only S; S or X). Clicking another does nothing.
func _code_allowed(code: int) -> bool:
	return code == 0 or presentation.session.is_choice_allowed(code)


func select_floor(code: int) -> void:
	if not _can_choose() or not buttons.has(code) or not _code_allowed(code):
		return
	selected_floor = 0 if selected_floor == code else code
	status.text = "Confirmar %s em OK" % ("recusa" if code == 999 else str(code)) if selected_floor else "Escolha · X: recusar · OK"
	_refresh_panel()


func _refresh_panel() -> void:
	for code in buttons:
		buttons[code].set_available(_can_choose() and _code_allowed(code))
		buttons[code].set_selected(selected_floor == code)
	confirm.set_available(_can_confirm())


func confirm_selection() -> void:
	if not _can_confirm():
		return
	_confirming = true
	_refresh_panel()
	# Same 0.15 s confirmation window as the original panel, with identity checks.
	_confirmation = create_tween()
	_confirmation.tween_interval(0.15)
	_confirmation.tween_callback(_resolve.bind(_visit_id, _generation, selected_floor))


func _resolve(id: String, generation: int, code: int) -> void:
	_confirming = false
	if not _valid() or id != _visit_id or generation != _generation or not modal.kind.is_empty():
		_refresh_panel()
		return
	var accepted: Dictionary = presentation.session.submit_decision(id, code)
	if accepted.is_empty():
		_refresh_panel()
		return
	result = accepted.duplicate()
	result.make_read_only()
	modal.close()
	paper.clear()
	status.text = "Registrado: %s" % ("correto" if result.correct else "incorreto")
	_refresh_panel()
	decision_processed.emit(result)


## I4: the next visit starts with a clean selection, speech and result.
func prepare_next_visit() -> void:
	if _cancelled:
		return
	if _confirmation:
		_confirmation.kill()
	_confirming = false
	paper.clear()
	_visit_id = ""
	_waiting_closing_line = false
	result = {}
	selected_floor = 0
	status.text = "Aguarde o visitante"
	_refresh_panel()


## I5/I6: while Marta is in the room the floor panel stays locked; book and clipboard remain consultable.
func set_marta_present(present: bool) -> void:
	_marta_present = present
	if present:
		status.text = "Marta está falando"
	elif result.is_empty() and _visit_id.is_empty():
		status.text = "Aguarde o visitante"
	_refresh_panel()


## I5: briefly shows the announced rule without replacing a consultation already open.
func flash_rules(seconds: float) -> void:
	if _cancelled or not modal.kind.is_empty():
		return
	_refresh_book()
	if not modal.open("book"):
		return
	var serial := _modal_serial
	await get_tree().create_timer(seconds).timeout
	if not _cancelled and is_inside_tree() and serial == _modal_serial:
		modal.close()


func _open(which: String) -> void:
	if _cancelled or SceneTransition.is_busy() or _confirming:
		return
	_refresh_book()
	modal.open(which)


func cue_book() -> void:
	_refresh_book()
	if _book_notice:
		_book_notice.kill()
	book.set_selected(true)
	_book_notice = create_tween()
	_book_notice.tween_interval(2.5)
	_book_notice.tween_callback(book.set_selected.bind(false))


func _refresh_book() -> void:
	var visitor: String = presentation.visit_entry.get("nome", "") if is_instance_valid(paper) and paper.visible else ""
	modal.update_book(presentation.session.active_rules, visitor, presentation.session.day_number)


func _modal_changed(opened: bool) -> void:
	_modal_serial += 1
	var camera: Node = picker.camera
	var debug: Node = presentation.get_node("DebugFreeCamera")
	if opened and not _modal_locked:
		_modal_locked = true
		_camera_mode = camera.process_mode
		_debug_mode = debug.process_mode
		debug._release_mouse()
		debug._keys.clear()
		debug._velocity = Vector3.ZERO
		_mouse_mode = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		camera.process_mode = Node.PROCESS_MODE_DISABLED
		debug.process_mode = Node.PROCESS_MODE_DISABLED
		presentation.orientation.set_process_input(false)
	elif not opened and _modal_locked:
		_modal_locked = false
		camera.process_mode = _camera_mode
		debug.process_mode = _debug_mode
		presentation.orientation.set_process_input(true)
		Input.mouse_mode = _mouse_mode
	picker.set_blocked(opened or _cancelled)
	paper.modal = opened
	_refresh_panel()


func _process(_delta: float) -> void:
	if _cancelled:
		return
	if presentation.stage in [presentation.Stage.CANCELLED, presentation.Stage.UNSUPPORTED] \
		or (not _visit_id.is_empty() and (_generation != presentation.session.generation or _visit_id != presentation.session.current_visit_id)):
		cancel()
		return
	_refresh_book()
	_paint_panel()


func cancel() -> void:
	if _cancelled:
		return
	_cancelled = true
	_waiting_closing_line = false
	if _confirmation:
		_confirmation.kill()
	_confirming = false
	if _book_notice:
		_book_notice.kill()
	modal.close(true)
	picker.set_blocked(true)
	paper.clear()
	book.set_available(false)
	clipboard.set_available(false)
	_refresh_panel()


func _exit_tree() -> void:
	cancel()


## A click on the visitor's balloon advances it like Space (before the desk picker takes the click).
func _input(event: InputEvent) -> void:
	if not _cancelled and modal.kind.is_empty() and paper.visible and paper.click_advances(event):
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not _cancelled and modal.kind.is_empty() and paper.visible and event.is_action_pressed("ui_accept"):
		paper.forward_input(event)
		get_viewport().set_input_as_handled()
