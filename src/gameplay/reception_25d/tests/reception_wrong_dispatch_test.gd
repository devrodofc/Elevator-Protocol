extends SceneTree

const GAME = "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
var checks := 0
var failures := 0


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func _initialize() -> void:
	create_timer(400).timeout.connect(func(): quit(1))
	call_deferred("run")


func advance(scene: Node) -> void:
	for npc in [scene.marta, scene.story.godofredo]:
		if npc.paper.visible:
			var event := InputEventAction.new()
			event.action = &"ui_accept"
			event.pressed = true
			npc.paper.forward_input(event)


func run() -> void:
	var session = load("res://src/gameplay/scripts/reception_session.gd").new()
	var validator = load("res://src/shared/scripts/rule_validator.gd")
	var day = load("res://src/gameplay/schedules/day1.tres")
	root.add_child(session)
	for mode in [false, true]:
		session.allow_wrong_dispatches = mode
		session.start_day(day)
		session.finish_intro(session.generation)
		var entry: Dictionary = session.request_next_visit(session.generation)
		var id: String = session.current_visit_id
		check(session.submit_decision(id, -1).is_empty(), "Unconfirmed arrival cannot count")
		session.service_reached(id)
		var right: int = validator.andar_esperado(entry.visitor, entry.dialogue, 1, [])
		var result: Dictionary = session.submit_decision(id, right)
		check(
			result.correct and session.wrong_dispatches == 0, "Correct destination does not count"
		)
		check(session.submit_decision(id, -1).is_empty(), "Duplicate rejected")
		session.start_dispatch_preview(day)
		entry = session.request_next_visit(session.generation)
		id = session.current_visit_id
		session.service_reached(id)
		session.submit_decision(id, 999)
		check(session.wrong_dispatches == 0, "Refusal never counts")
		session.start_dispatch_preview(day)
		entry = session.request_next_visit(session.generation)
		id = session.current_visit_id
		session.service_reached(id)
		var wrong := -1
		if validator.validar_decisao(entry.visitor, entry.dialogue, wrong, 1, []):
			wrong = 6
		session.submit_decision(id, wrong)
		check(session.wrong_dispatches == (1 if mode else 0), "Only opted-in 3D counts errors")
		check(
			session.state == (session.State.RESOLVED if mode else session.State.FAILED),
			"Legacy session still fails immediately"
		)
		session.start_day(day)
		check(session.wrong_dispatches == 0, "New day resets counter")
	session.queue_free()

	var args := OS.get_cmdline_user_args()
	var selected_day := int(args[0]) if not args.is_empty() else 1
	var scene: Node
	if selected_day == 1:
		var run: Node = root.get_node("CampaignRun")
		var store := CampaignSaveStore.new("user://qa_wrong_dispatch_%d" % Time.get_ticks_usec())
		var checkpoint: String = CampaignSaveStore.CHECKPOINTS[CampaignSaveStore.Format.FIRST_DAY_INDEX]
		if store.create_campaign(1, true).error != OK \
				or store.register_checkpoint(1, checkpoint).error != OK \
				or run.continue_slot(1, store).error != OK:
			check(false, "Open an isolated Day 1 campaign checkpoint")
			quit(1)
			return
		await scene_changed
		scene = current_scene
	else:
		scene = load(GAME).instantiate()
		scene.test_day = selected_day
		root.add_child(scene)
		current_scene = scene
	scene.story.set_process(false)
	var rules := [0]
	scene.rule_announced.connect(func(_rule): rules[0] += 1)
	for count in [1, 2, 3]:
		for frame in 12000:
			if scene.desk._can_choose() and scene.stage == scene.Stage.AT_SERVICE:
				break
			if frame % 3 == 0:
				advance(scene)
			await process_frame
		check(scene.stage == scene.Stage.AT_SERVICE, "Visitor reaches service")
		var entry: Dictionary = scene.session.current_entry
		# Day 1 disables S for common visits, so the wrong destination is a regular floor.
		var wrong := 6
		for candidate in [6, 5, 4, 3, 2, 1]:
			wrong = candidate
			if not validator.validar_decisao(
				entry.visitor, entry.dialogue, wrong, scene.session.day_number,
				scene.session.active_rules, entry
			):
				break
		scene.desk.select_floor(wrong)
		check(scene.session.wrong_dispatches == count - 1, "Selection alone does not count")
		scene.desk.confirm_selection()
		for i in 12:
			await process_frame
		check(scene.session.wrong_dispatches == count, "Confirmed error increments once")
		check(
			scene.session.submit_decision(scene.visit_id, wrong).is_empty(),
			"Duplicate decision rejected"
		)
		check(
			scene.hud.wrong_dispatches_label.text.ends_with("%d/3" % count),
			"HUD updates immediately"
		)
		check(scene.story.warnings == 0, "Warnings remain independent")
	check(rules[0] >= 1, "Normal Marta rule appearance remains functional")
	var original_id: int = scene.get_instance_id()
	for i in 6000:
		if scene.marta.paper.visible:
			break
		await process_frame
	check(
		scene.stage == scene.Stage.FAILING and scene.desk._cancelled,
		"Third error locks all decisions"
	)
	var speech_version: int = scene.marta.paper.dialogue._dialogue_version
	scene._run_dispatch_failure()
	check(
		scene.marta.paper.dialogue._dialogue_version == speech_version,
		"Failure cannot trigger twice"
	)
	for i in 120:
		await process_frame
	check(current_scene.get_instance_id() == original_id, "Complaint waits for player")
	for i in 12000:
		if current_scene.get_instance_id() != original_id:
			break
		if i % 3 == 0:
			advance(scene)
		await process_frame
	check(current_scene.get_instance_id() != original_id, "Last complaint page reloads scene")
	check(current_scene.session.day_number == selected_day, "Same day restarted")
	check(current_scene.session.wrong_dispatches == 0, "Retry resets counter")
	if selected_day == 1:
		await process_frame
		check(current_scene.retrying and current_scene.story.guard != null,
			"Day 1 retry keeps the announced sixth-floor rule and skips the opening")
		var calls: Array = current_scene.story._calls
		var call_milestones := calls.map(func(call: Dictionary): return call.at)
		check(call_milestones == [1, 4], "Both authorization calls are scheduled again after retry")
	check(
		(
			current_scene.watch.active_ride.is_empty()
			and current_scene.watch.is_cabin_ready()
			and current_scene.returns.is_idle()
			and current_scene.returns.pending.is_empty()
		),
		"Retry starts with a free cabin and no pending ride or return"
	)
	await check_incorrect_refusal(validator, selected_day)
	current_scene.queue_free()
	current_scene = null
	await process_frame
	print("WRONG_DISPATCH_RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func check_incorrect_refusal(validator: GDScript, selected_day: int) -> void:
	var scene := current_scene
	scene.story.set_process(false)
	var deny: int = validator.DENY_ACTION
	var visit_id := ""
	var found_eligible := false
	for frame in 12000:
		if frame % 3 == 0:
			advance(scene)
		if scene.session.state == scene.session.State.SERVING and scene.visit_id != visit_id:
			visit_id = scene.visit_id
			var entry: Dictionary = scene.session.current_entry
			var expected: int = validator.andar_esperado(
				entry.visitor, entry.dialogue, selected_day, scene.session.active_rules, entry
			)
			if not entry.get("fixo", false) and expected != deny:
				found_eligible = true
				break
			scene.desk.select_floor(expected)
			scene.desk.confirm_selection()
		await process_frame
	check(found_eligible, "A visitor with a valid destination reaches the desk")
	if not found_eligible:
		return

	var served: int = scene.session.served_count
	var refusals: int = scene.story.day_result().report.refusals
	var errors: int = scene.session.wrong_dispatches
	var warnings: int = scene.story.warnings
	scene.desk.select_floor(deny)
	scene.desk.confirm_selection()
	for frame in 12:
		await process_frame
	check(
		scene.desk.result.get("floor_code") == deny and not scene.desk.result.get("correct", true),
		"Desk confirms an incorrect refusal"
	)
	if selected_day == 1:
		check(scene.session.wrong_dispatches == errors + 1 and scene.story.warnings == warnings,
			"A wrong refusal on Day 1 counts as a single routing error")
		check(scene.session.served_count == served + 1
			and scene.story.day_result().report.refusals == refusals,
			"The incorrectly refused visitor is counted once, without a successful refusal")
		check(scene.session.submit_decision(visit_id, deny).is_empty(), "Duplicate refusal rejected")
		return
	check(scene.session.state == scene.session.State.FAILED, "Incorrect refusal fails the session")
	check(
		scene.stage == scene.Stage.FAILING,
		"Incorrect refusal enters failure presentation (actual stage: %s)" % scene.stage
	)
	check(
		scene.session.wrong_dispatches == errors and scene.story.warnings == warnings,
		"Incorrect refusal uses the immediate penalty without incrementing either counter"
	)
	check(
		(
			scene.session.served_count == served
			and scene.story.day_result().report.refusals == refusals
		),
		"Incorrect refusal is neither completed nor recorded as a valid refusal"
	)

	for frame in 6000:
		if current_scene != scene:
			break
		if frame % 3 == 0:
			advance(scene)
		await process_frame
	check(current_scene != scene, "Incorrect refusal restarts after Marta's complaint")
	if current_scene == scene:
		return
	check(
		(
			current_scene.session.day_number == selected_day
			and current_scene.session.served_count == 0
		),
		"Incorrect refusal resets the same shift without carrying over visits"
	)
	check(
		current_scene.story.day_result().report.refusals == 0,
		"Refusal tally is clean after restart"
	)

	for frame in 6000:
		if current_scene.session.state == current_scene.session.State.SERVING:
			break
		if frame % 3 == 0:
			advance(current_scene)
		await process_frame
	check(
		current_scene.session.state == current_scene.session.State.SERVING,
		"Desk accepts a new visit after restarting from the incorrect refusal"
	)
