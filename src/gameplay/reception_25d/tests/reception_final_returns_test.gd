extends SceneTree

## Run with --headless --fixed-fps 60.
const SCENE = "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
const TEXTURE = preload("res://src/npcs/assets/npc_male_1/npc_male_1_frame_1.png")

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	check(await _closing_visit(1), "Day 1 closing visit ran to completion")
	check(await _closing_visit(2), "Day 2 closing visit ran to completion")
	check(await _closing_visit(3), "Day 3 closing visit ran to completion")
	check(await _closing_report(), "Report scenario ran to completion")
	check(await _narrative_ride(), "Narrative ride scenario ran to completion")
	check(await _locked_ride(), "Locked ride ran to completion")
	print("FINAL_RETURNS_RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func _scene(day: int) -> Node:
	var scene: Node = load(SCENE).instantiate()
	scene.test_day = day
	root.add_child(scene)
	current_scene = scene
	scene.session.start_dispatch_preview(scene.session.schedule_config)
	scene._session_generation = scene.session.generation
	scene.story.set_process(false)
	scene.story._beat_done = true
	scene.director.set_process(false)
	return scene


func _ride(scene: Node, id: String, floor_code: int, takeover := false, locked := false) -> void:
	(
		scene
		. watch
		. start_ride(
			floor_code,
			TEXTURE,
			id,
			takeover,
			false,
			locked,
			{
				"visit_id": id,
				"generation": scene.session.generation,
			}
		)
	)


func _closing_visit(day: int) -> bool:
	var scene := _scene(day)
	var session: Node = scene.session
	# Set up the final authored visit without replaying the entire shift for each timing case.
	session._served = session.queue_data.size() - 1
	session._queue.assign([session.queue_data.back()])
	scene.director.set_process(true)
	scene._begin_visit()
	var desk: Node = scene.desk
	var dialogue: CanvasLayer = desk.paper.dialogue
	dialogue.chars_per_second = 35.0
	_ride(scene, "waiting", 1)
	scene.watch.finish_now()
	for frame in 700:
		if scene.stage == scene.Stage.AT_SERVICE:
			break
		await process_frame
	check(
		dialogue.visible and dialogue._is_typing(), "Day %d begins the written closing line" % day
	)
	check(
		scene.returns.active_return.is_empty() and scene.returns.pending.size() == 1,
		"Day %d keeps returns pending while the opening line is being presented" % day
	)
	if day == 3:
		desk.select_floor(6)
		check(desk.selected_floor == 0, "Day 3 keeps Tião's selection limited to S and X")
	var code := -1
	desk.select_floor(code)
	desk.confirm_selection()
	check(
		desk.selected_floor == code and not desk._confirming and desk.result.is_empty(),
		"Day %d allows selection but cannot cut off the opening line by confirming" % day
	)

	for frame in 900:
		if dialogue.visible and not dialogue._is_typing():
			if dialogue._page == dialogue._pages.size() - 1:
				break
			_advance(desk.paper)
		await process_frame
	check(
		scene.returns.active_return.get("visit_id") == "waiting",
		"Day %d releases the eligible visitor after the full line" % day
	)
	if day == 3:
		desk.confirm_selection()
		check(desk._confirming, "Day 3 accepts confirmation once the opening line is complete")
	if day == 1:
		scene.cancel_preview()
		await create_timer(1.5).timeout
		check(
			(
				scene.returns.is_idle()
				and scene.returns.pending.is_empty()
				and scene.returns.active_return.is_empty()
				and not scene.returns.actor.ground.visible
				and scene.returns.actor.cabin.occupants.is_empty()
			),
			"Abandoning the closing line's return clears its actors and reservations"
		)
	scene.queue_free()
	await process_frame
	return true


func _advance(paper: Node) -> void:
	var event := InputEventAction.new()
	event.action = &"ui_accept"
	event.pressed = true
	paper.forward_input(event)


func _closing_report() -> bool:
	var scene := _scene(4)
	scene.set_process(false)
	scene.director.set_process(true)
	var session: Node = scene.session
	# Put the real Day 4 schedule at its closing milestone without replaying the shift.
	scene.story.restore_boris_post()
	session._queue.clear()
	session._served = 12
	session.request_next_visit(session.generation)
	_ride(scene, "first", 1)
	scene.watch.finish_now()
	_ride(scene, "second", 2)
	scene.watch.finish_now()
	var safe_result: Dictionary = scene.returns.pending.front()
	scene.watch.ride_resolved.emit(safe_result)
	_ride(scene, "taken", 2, true)
	scene.watch.finish_now()
	(
		scene
		. watch
		. start_ride(
			-1,
			TEXTURE,
			"uncertain",
			false,
			false,
			true,
			{
				"visit_id": "uncertain",
				"generation": session.generation,
				"event": "lucas_d2",
				"story_character": "lucas",
			}
		)
	)
	scene.watch.finish_now()
	_ride(scene, "cancelled", 3)
	scene.watch.cancel()
	check(
		scene.returns.pending.size() == 2, "Only distinct eligible results await the closing line"
	)
	var counters := [
		session.served_count, scene.story.taken, scene.story.basement, scene.story.saved
	]

	scene._run_conclusion()
	var paper: Node = scene.marta.paper
	for frame in 900:
		if paper.visible:
			break
		await process_frame
	check(
		(
			paper.visible
			and scene.returns.active_return.is_empty()
			and scene.returns.pending.size() == 2
			and not scene.hud._report.visible
		),
		"At the start of Marta's first line both visitors still await their return"
	)
	_ride(scene, "late", 6)
	_advance(paper)
	check(
		scene.watch.riding and scene.returns.active_return.get("visit_id") == "first",
		"The completed line starts a pending return even while another ride is active"
	)
	var returned: Array[String] = []
	for frame in 3000:
		await process_frame
		if paper.visible:
			_advance(paper)
		if scene.returns.actor.ground.visible:
			var id: String = scene.returns.active_return.visit_id
			if returned.is_empty() or returned.back() != id:
				returned.append(id)
		if scene.hud._report.visible:
			break
	check(
		(
			scene.hud._report.visible
			and returned == ["first", "second", "late"]
			and scene.returns.pending.is_empty()
			and scene.returns.is_idle()
		),
		"The report waits for every eligible return, including the late ride"
	)
	check(
		(
			counters
			== [session.served_count, scene.story.taken, scene.story.basement, scene.story.saved]
		),
		"Returns never count as new visits or change their outcomes"
	)
	scene.queue_free()
	await process_frame
	return true


func _narrative_ride() -> bool:
	var scene := _scene(1)
	scene.set_process(false)
	var cabin: Node = scene.marta.cabin
	scene.director._set_indicator(cabin.name, 0)
	var companion: Node = scene.story._lucas_actor("lucas-visit")
	var passengers: Array[String] = [scene.marta.passenger_id, companion.passenger_id]
	var operation: int = cabin.reserve(passengers)
	cabin.board(operation, passengers[0])
	var early: Dictionary = await scene.director.travel_story(4, operation)
	check(early.is_empty() and not cabin.moving, "E3 waits for its entire group to be aboard")
	cabin.board(operation, passengers[1])
	var completed: Array[Dictionary] = []
	_collect_story_leg(scene, 4, operation, completed)
	check(
		cabin.moving and not scene._has_elevator_occupant(),
		"An E3 group alone never enables the desk alarm"
	)
	_ride(scene, "alarme-e1", -1)
	for frame in 100:
		if scene.watch.alarm_open:
			break
		await process_frame
	check(
		cabin.moving and scene._has_elevator_occupant() and scene.watch.press_alarm(),
		"E1 remains independently rescuable during the narrative trip"
	)
	for frame in 300:
		if not completed.is_empty():
			break
		await process_frame
	var result: Dictionary = completed.front() if not completed.is_empty() else {}
	check(
		(
			result.keys() == passengers
			and result.is_read_only()
			and result.get("lucas-visit", {}).get("effective_floor") == 4
			and result.get(passengers[0], {}).get("outcome") == "arrived"
			and result.get(passengers[0], {}).get("cabin") == &"Elevator03"
			and cabin.occupants == passengers
		),
		"E3 reaches the destination with separate results and retains both reservations"
	)

	cabin.disembark(operation, passengers[1])
	_collect_story_leg(scene, 0, operation, completed)
	scene.cancel_preview()
	for frame in 120:
		if completed.size() == 2:
			break
		await process_frame
	var cancelled: Dictionary = completed.back() if completed.size() == 2 else {}
	check(
		(
			cancelled.keys() == [passengers[0]]
			and cancelled[passengers[0]].outcome == "cancelled"
			and cancelled[passengers[0]].effective_floor == null
			and cabin.occupants.is_empty()
			and not cabin.moving
		),
		"Interrupting the next leg cancels only its actual occupant"
	)
	check(
		result.get("lucas-visit", {}).get("outcome") == "arrived",
		"The disembarked companion's result is preserved"
	)
	scene.queue_free()
	await process_frame
	return true


func _collect_story_leg(
	scene: Node, floor_code: int, operation: int, into: Array[Dictionary]
) -> void:
	into.append(await scene.director.travel_story(floor_code, operation))


func _locked_ride() -> bool:
	var scene := _scene(1)
	var results: Array[Dictionary] = []
	scene.watch.ride_resolved.connect(results.append)
	_ride(scene, "locked", 3, true, true)
	check(not scene.watch.press_alarm(), "A locked trip is immune to the alarm")
	scene.watch.finish_now()
	check(
		results.size() == 1 and results[0].outcome == "arrived" and results[0].effective_floor == 3,
		"A blocked takeover cannot become a disappearance"
	)
	scene.queue_free()
	await process_frame
	return true
