extends SceneTree
## Run with --headless --windowed --resolution 640x360 --fixed-fps 60.

const SCENE := "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
const GAME := "res://src/gameplay/reception_25d/scripts/reception_3d.gd"
const Controls = preload("res://src/gameplay/reception_25d/scripts/desk_camera_controls.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check(await _scenario(), "Camera control scenario completed")
	print("DESK_CAMERA_RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func _frames(count: int) -> void:
	for frame in count:
		await process_frame


func _move(point: Vector2, mask: int = 0) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	event.button_mask = mask
	root.push_input(event, true)


func _button(point: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	root.push_input(event, true)


func _near(actual: float, expected: float, label: String) -> void:
	_check(absf(actual - expected) <= 0.05, "%s: %.3f° (expected %.3f°)" % [label, actual, expected])


func _scenario() -> bool:
	load(GAME)._retry_day = 1
	var scene: Node = load(SCENE).instantiate()
	root.add_child(scene)
	current_scene = scene
	scene.story.set_process(false)
	for frame in 1200:
		await process_frame
		if scene.stage == scene.Stage.AT_SERVICE:
			break
	if scene.stage != scene.Stage.AT_SERVICE:
		scene.queue_free()
		await process_frame
		return false
	var controls: Controls = scene.hud.get_node("DeskCameraControls")
	root.focus_entered.emit()
	var camera := controls.camera
	scene.director.set_process(false)
	camera.effect_rotation = Vector3(0.03, 0.02, -0.015)
	await _frames(2)
	var original_position := camera.position
	var fixed_pitch := camera.rotation.x
	var fixed_roll := camera.rotation.z
	var left := controls._left.get_global_rect().get_center()
	var right := controls._right.get_global_rect().get_center()
	var neutral := root.get_visible_rect().get_center()
	_check(
		controls.visible and controls._left.text == "<" and controls._right.text == ">"
		and left.x < neutral.x and right.x > neutral.x
		and is_equal_approx(left.y, neutral.y) and is_equal_approx(right.y, neutral.y)
		and root.get_visible_rect().encloses(controls._left.get_global_rect())
		and root.get_visible_rect().encloses(controls._right.get_global_rect()),
		"Only the two glyphs, anchored within the left and right sides"
	)
	_move(Vector2(1.0, neutral.y))
	var key := InputEventKey.new()
	key.keycode = KEY_A
	key.pressed = true
	Input.parse_input_event(key)
	await _frames(20)
	key.pressed = false
	Input.parse_input_event(key)
	_near(rad_to_deg(camera.look_yaw()), 0.0, "Screen edges and A do not turn the camera")

	await _arrow_priority(scene, controls, left, neutral)
	camera.directional_smoothing = 0.0
	_move(left)
	await _frames(2)
	var hover_start := camera.look_yaw()
	await _frames(15)
	_near(rad_to_deg(camera.look_yaw() - hover_start), 8.0, "32°/s on hover")
	_check(controls._left.get_theme_color("font_color") == Controls.HOVER, "Hover is dark blue")

	_button(left, true)
	_check(not scene.desk.picker._pending_click, "An arrow press is consumed before desk picking")
	var previous := camera.look_yaw()
	await _frames(6)
	_near(rad_to_deg(camera.look_yaw() - previous), 6.4, "64°/s while pressed")
	_check(controls._left.get_theme_color("font_color") == Controls.PRESSED, "Pressed is yellow")

	_button(left, false)
	previous = camera.look_yaw()
	await _frames(15)
	_near(rad_to_deg(camera.look_yaw() - previous), 8.0, "Release immediately returns to hover")
	_check(controls._left.get_theme_color("font_color") == Controls.HOVER, "Release restores blue")
	_button(left, true)
	await _frames(3)
	_check(controls._pressed == controls._left, "A fresh press is held before dragging")
	_move(neutral, MOUSE_BUTTON_MASK_LEFT)
	previous = camera.look_yaw()
	await _frames(8)
	_check(
		camera.look_yaw() == previous and controls._pressed == null,
		"Dragging outside clears the press and stops even before button release"
	)
	_button(neutral, false)
	_move(left)
	await _frames(120)
	_near(rad_to_deg(camera.look_yaw()), 25.0, "Left limit")
	_move(right)
	await _frames(240)
	_near(rad_to_deg(camera.look_yaw()), -25.0, "Right limit")
	_check(
		camera.position == original_position and is_equal_approx(camera.rotation.x, fixed_pitch)
		and is_equal_approx(camera.rotation.z, fixed_roll),
		"Only player yaw changes while the narrative effect remains applied"
	)

	camera.directional_smoothing = 8.0
	_move(left)
	await _frames(30)
	previous = camera.look_yaw()
	_move(neutral)
	await _frames(6)
	var first_step := camera.look_yaw() - previous
	previous = camera.look_yaw()
	await _frames(6)
	var second_step := camera.look_yaw() - previous
	_check(first_step > second_step and second_step > 0.0, "On exit the turn slows smoothly")
	_check(controls._left.get_theme_color("font_color") == Controls.NORMAL, "Exit restores alpha")
	await _frames(120)
	previous = camera.look_yaw()
	await _frames(60)
	_check(camera.look_yaw() == previous and absf(previous) > 0.05, "Settled yaw stays off-center")

	await _blockers(scene, controls, left)
	await _narrative_lock(scene, controls, neutral)
	scene.queue_free()
	await _frames(3)
	return true


func _arrow_priority(scene: Node, controls: Controls, arrow: Vector2, outside: Vector2) -> void:
	var picker = scene.desk.picker
	var camera := controls.camera
	var floor_button: Node3D = scene.desk.buttons[1]
	var old_position := floor_button.global_position
	var original_selection: int = scene.desk.selected_floor
	floor_button.global_position = camera.project_position(picker.viewport_position(arrow), 1.0)
	await physics_frame
	await physics_frame
	var reservation: Callable = picker.pointer_reserved
	picker.pointer_reserved = Callable()
	picker._set_hover(picker.pick(arrow))
	_check(picker.hovered == floor_button and floor_button.hovered, "Reproduced floor hover behind arrow")
	picker.pointer_reserved = reservation
	picker._set_hover(picker.pick(arrow))
	await _frames(1)
	_check(
		picker.hovered == null and not floor_button.hovered and not scene.hud._tooltip_box.visible,
		"The arrow suppresses picking, highlight and tooltip"
	)

	var paper: Node3D = scene.desk.paper
	var old_paper_position: Vector3 = paper.paper.position
	paper.set_process(false)
	paper.paper.show()
	paper.paper.global_position = camera.project_position(picker.viewport_position(arrow), 2.0)
	paper.dialogue.chars_per_second = 0.0
	paper.dialogue.display_dialogue("Visitante", "Uma fala longa. ".repeat(40))
	var page: int = paper.dialogue._page
	_check(paper.contains_screen_point(arrow), "A dialogue balloon also overlaps the arrow")
	_button(arrow, true)
	_check(
		controls._pressed == controls._left and paper.dialogue._page == page
		and scene.desk.selected_floor == original_selection,
		"An overlapping click only presses the arrow"
	)
	paper.paper.position = old_paper_position
	paper.set_process(true)
	_move(outside, MOUSE_BUTTON_MASK_LEFT)
	floor_button.global_position = camera.project_position(picker.viewport_position(outside), 1.0)
	await physics_frame
	await physics_frame
	_check(picker.pick(outside) == floor_button, "Outside the arrow, the floor button can be picked")
	_button(outside, false)
	await physics_frame
	_check(
		not controls._owns_press and scene.desk.selected_floor == original_selection,
		"Release over the floor button never selects it"
	)
	floor_button.global_position = old_position


func _blockers(scene: Node, controls: Controls, left: Vector2) -> void:
	var camera := controls.camera
	_move(left)
	_button(left, true)
	await _frames(4)
	_check(controls._pressed == controls._left, "The arrow is held before losing focus")
	var held_yaw := camera.look_yaw()
	root.focus_exited.emit()
	await _frames(10)
	_check(
		camera.look_yaw() == held_yaw and controls._pressed == null,
		"Focus loss clears a held press and all residual motion"
	)
	root.focus_entered.emit()
	_move(left)
	await _frames(4)
	_check(controls._pressed == null, "Focus regain can hover without inheriting the press")
	_button(left, false)

	_button(left, true)
	await _frames(4)
	held_yaw = camera.look_yaw()
	scene.desk._open("book")
	await _frames(6)
	_check(
		not controls.visible and controls._pressed == null and camera.look_yaw() == held_yaw,
		"The desk modal owns input and freezes the turn immediately"
	)
	scene.desk.modal.close()
	_button(left, false)
	_move(left)
	await _frames(4)
	_check(controls.visible and controls._pressed == null, "Closing the book restores hover")

	var pause: Node = scene.get_node("Pause")
	held_yaw = camera.look_yaw()
	pause.pause_game()
	await _frames(6)
	_check(not controls.visible and camera.look_yaw() == held_yaw, "Pause locks the desk camera")
	pause.resume_game()
	_move(left)
	await _frames(4)

	var transition := root.get_node("SceneTransition")
	held_yaw = camera.look_yaw()
	scene._incoming_transition = true
	transition._busy = true
	await _frames(6)
	_check(not controls.visible and camera.look_yaw() == held_yaw, "Transitions lock the controls")
	transition._busy = false
	scene.hud._report.show()
	await _frames(4)
	_button(left, true)
	_button(left, false)
	_check(
		not controls.visible and camera.look_yaw() == held_yaw and scene.hud._report_done,
		"A visible report owns the click and keeps the shot fixed"
	)
	scene.hud.dismiss_report()
	var point := Vector2(4.0, root.get_visible_rect().end.y - 4.0)
	_move(point)
	await _frames(4)
	_button(point, true)
	_check(scene.desk.picker._pending_click, "Clicks outside the arrows still reach the desk")
	_button(point, false)


func _narrative_lock(scene: Node, controls: Controls, neutral: Vector2) -> void:
	var camera := controls.camera
	var transition := root.get_node("SceneTransition")
	camera.directional_recenter_speed = 12.0
	for angle: float in [25.0, 0.0, -25.0]:
		var arrow := controls._left if angle >= 0.0 else controls._right
		var point := arrow.get_global_rect().get_center()
		_move(point if angle != 0.0 else neutral)
		await _frames(90)
		_near(rad_to_deg(camera.look_yaw()), angle, "Yaw before the narrative lock")
		scene.hud.narration.show()
		await _frames(2)
		var yaw := absf(rad_to_deg(camera.look_yaw()))
		_check(
			not controls.visible and not controls.reserves_pointer(point),
			"Narration hides the arrows"
		)
		if angle != 0.0:
			_check(
				yaw > 0.0 and yaw < absf(angle),
				"Centering starts on the first frame without jumping"
			)
			if angle > 0.0:
				scene._incoming_transition = true
				transition._busy = true
				await _frames(6)
				_near(absf(rad_to_deg(camera.look_yaw())), yaw, "A transition suspends the return")
				transition._busy = false
				var other_camera := Camera3D.new()
				camera.get_parent().add_child(other_camera)
				other_camera.make_current()
				await _frames(6)
				_near(
					absf(rad_to_deg(camera.look_yaw())), yaw,
					"Another active camera suspends the return"
				)
				camera.make_current()
				other_camera.queue_free()
		else:
			_near(yaw, 0.0, "The centered camera stays still when narration begins")
		_move(point)
		await _frames(60)
		_check(camera.look_yaw() == 0.0, "The return settles at the exact center")
		await _frames(12)
		_check(camera.look_yaw() == 0.0, "Hover cannot turn the camera while narration is visible")
		_move(neutral)
		scene.hud.narration.hide()
		await _frames(3)
		_check(controls.visible, "Finishing narration restores the arrows")
