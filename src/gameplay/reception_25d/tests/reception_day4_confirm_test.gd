extends SceneTree
## Day 4 regression: Confirm must work on every visit as soon as a valid option is selected,
## including the five question visits and Geraldo, whose balloons span several pages.
## Seed 7000: the second visitor (Raquel) asks a three-page question; before the fix the keypad
## accepted X but Confirm stayed locked until the last page was read.

const SCENE = "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
const SCHEDULE = preload("res://src/gameplay/schedules/day4.tres")
const SEED := 7000

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	TranslationServer.set_locale("pt_BR")
	await _play()
	print("DAY4_CONFIRM_RESULT checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func _confirm_point(desk: Node) -> Vector2:
	var camera: Camera3D = desk.picker.camera
	if camera.is_position_behind(desk.confirm.global_position):
		return Vector2(-1, -1)
	return desk.picker.main_position(camera.unproject_position(desk.confirm.global_position))


func _click(point: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	root.push_input(event, true)
	var release := event.duplicate() as InputEventMouseButton
	release.pressed = false
	root.push_input(release, true)


func _play() -> void:
	seed(SEED)
	var state := root.get_node("CampaignState")
	state.reset()
	state.set_choice("tiao_d3", -1)
	var scene: Node = load(SCENE).instantiate()
	scene.dia_em_andamento = SCHEDULE
	root.add_child(scene)
	current_scene = scene
	var story: Node = scene.story
	var session: Node = scene.session
	var desk: Node = scene.desk
	var camera = desk.picker.camera
	var controls: Node = scene.get_node("ScreenHUD/DeskCameraControls")
	story._takeovers_left = 0
	var press := InputEventAction.new()
	press.action = &"ui_accept"
	press.pressed = true
	var checked_visit := ""
	var clicked_visit := ""
	var turn_frames := 0
	var paged_unread := 0
	var narrative_visits := 0
	var clicks := 0
	for frame in 30000:
		if scene.hud._report.visible:
			break
		if scene.marta.paper.visible:
			scene.marta.paper.forward_input(press)
		if scene.devices.ringing:
			story._on_phone_clicked()
		if story.call_active:
			scene.hud._call_skip = true
		if scene.stage == scene.Stage.AT_SERVICE and session.state == session.State.SERVING \
				and desk.paper.visible and desk._can_choose() and not desk._confirming \
				and desk.result.is_empty():
			var entry: Dictionary = session.current_entry
			var expected := RuleValidator.andar_esperado(
				entry.visitor, entry.dialogue, 4, session.active_rules, entry
			)
			if entry.get("evento") == "geraldo_d4":
				expected = RuleValidator.DENY_ACTION
			if checked_visit != entry.visit_id:
				checked_visit = entry.visit_id
				var narrative: bool = entry.get("questionamento", false) or entry.get("evento") == "geraldo_d4"
				var dialogue = desk.paper.dialogue
				var unread: bool = dialogue._page < dialogue._pages.size() - 1
				if narrative:
					narrative_visits += 1
					paged_unread += int(unread)
				desk.select_floor(expected)
				_check(desk.selected_floor == expected, "%s: the expected option can be selected" % entry.nome)
				_check(desk.confirm.available,
					"%s (visit %d, page %d/%d): Confirm is available as soon as %d is selected" % [
						entry.nome, session.served_count + 1, dialogue._page + 1, dialogue._pages.size(), expected])
			if clicked_visit != entry.visit_id:
				if desk.selected_floor != expected:
					desk.select_floor(expected)
				var point := _confirm_point(desk)
				if point.x < 0 or desk.picker.pick(point) != desk.confirm:
					# Like holding ›: turn the desk view until the keypad is under the pointer.
					controls.set_process(false)
					camera.request_turn(-1.0, true)
					turn_frames += 1
					if turn_frames > 600:
						_check(false, "%s: Confirm never became reachable by raycast" % entry.nome)
						desk.confirm_selection()
						clicked_visit = entry.visit_id
				else:
					camera.request_turn(0.0, false)
					controls.set_process(true)
					turn_frames = 0
					clicked_visit = entry.visit_id
					_click(point)
					for i in 4:
						await physics_frame
					clicks += 1
					var accepted: bool = desk._confirming or not desk.result.is_empty()
					_check(accepted, "%s: a real click on Confirm submits the decision" % entry.nome)
					if not accepted:
						desk.confirm_selection()
		await process_frame
	_check(scene.hud._report.visible, "Day 4 reaches the report")
	_check(narrative_visits == 6,
		"Five question visits and Geraldo were checked (got %d)" % narrative_visits)
	_check(paged_unread >= 1,
		"A decision was confirmed with unread balloon pages (got %d)" % paged_unread)
	_check(clicks == 12, "Every visit was confirmed by a real click (got %d)" % clicks)
	scene.queue_free()
	current_scene = null
	await process_frame
