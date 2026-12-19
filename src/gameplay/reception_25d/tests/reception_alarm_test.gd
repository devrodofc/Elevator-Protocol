extends SceneTree
## Focused alarm tests: real movement completion, original action, hold/return and scene teardown.

const SCENE = "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
const TEXTURE = preload("res://src/npcs/assets/npc_male_1/npc_male_1_frame_1.png")
var checks: int = 0
var failures: int = 0
var activations: int = 0


func _initialize() -> void:
	# Include the delayed cancellation check after the existing ride scenarios.
	create_timer(70.0).timeout.connect(
		func():
			push_error("Alarm test timed out")
			quit(1)
	)
	call_deferred("_run")


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func frames(count: int) -> void:
	for i in count:
		await process_frame


func settled(movement: Node) -> void:
	for i in 600:
		if not movement.is_processing():
			return
		await process_frame
	check(false, "Movement did not confirm arrival")


func isolated_game(hold: float = 5.0):
	var scene = load(SCENE).instantiate()
	scene.alarm_hold_seconds = hold
	root.add_child(scene)
	# Cancel pending intro by generation, retaining the real actors and movement components.
	scene.session.close()
	scene.set_process(false)
	scene.director.set_process(false)
	scene.story.set_process(false)
	scene.marta.cancel()
	scene.story.godofredo.cancel()
	scene.watch.cancel()
	scene.movement.set_process(false)
	scene.stage = scene.Stage.AT_SERVICE
	return scene


func follow(actor: Node, points: Array) -> void:
	var route: Array[Marker3D] = []
	for point in points:
		route.append(point)
	actor._follow(route)


func _activated() -> void:
	activations += 1


func boarding(scene: Node) -> void:
	var devices = scene.devices
	var alarm = devices.alarm
	devices.alarm_clicked.connect(_activated)
	await frames(2)
	check(is_equal_approx(devices.alarm_hold_seconds, 5.0), "Default hold is five seconds")
	var exported := false
	for property in scene.get_property_list():
		if property.name == "alarm_hold_seconds":
			exported = bool(property.usage & PROPERTY_USAGE_EDITOR)
	check(exported, "Hold duration is configurable in the scene Inspector")
	check(not scene._has_elevator_occupant() and not alarm.available, "No occupants blocks alarm")
	alarm.activate()
	alarm.activated.emit()
	check(activations == 0, "Unavailable alarm ignores clicks and direct activation signals")

	scene.actor.global_position = scene.cabin.get_node("ApproachPoint").global_position
	scene.stage = scene.Stage.TO_CABIN
	await frames(2)
	check(not alarm.available, "Walking toward the cabin does not count")
	scene.stage = scene.Stage.WAITING_FOR_CABIN
	await frames(2)
	check(not alarm.available, "Waiting for doors does not count")
	scene.stage = scene.Stage.ENTERING_CABIN
	follow(scene, [scene.cabin.entry_point, scene.cabin.cabin_stop_point])
	await frames(2)
	check(
		scene.movement.is_processing() and not alarm.available,
		"Crossing the entrance does not count"
	)
	await settled(scene.movement)
	await frames(2)
	check(
		scene._route_finished(scene.cabin.cabin_stop_point), "Real I4 movement confirms cabin stop"
	)
	check(alarm.available, "Confirmed cabin arrival enables alarm")


func cooldown(scene: Node) -> void:
	var devices = scene.devices
	var alarm = devices.alarm
	var warnings_before: int = scene.story.warnings
	alarm.activate()
	var motion: Tween = devices._alarm_motion
	check(activations == 1 and not alarm.available, "First click emits once and locks immediately")
	check(
		scene.story.warnings == warnings_before + 1,
		"Original false-alarm consequence still runs once"
	)
	# Subsequent cooldown checks isolate the device from narrative warning escalation.
	devices.alarm_clicked.disconnect(scene.story._on_alarm_clicked)
	for i in 100:
		alarm.activate()
		alarm.activated.emit()
	check(
		activations == 1 and devices._alarm_motion == motion,
		"Rapid clicks cannot duplicate action or tween"
	)
	await create_timer(0.2).timeout
	check(is_equal_approx(devices._dome.position.y, 0.075), "Dome moves down")
	devices.set_ringing(true)
	await create_timer(4.8).timeout
	check(is_equal_approx(devices._dome.position.y, 0.075), "Dome remains down for the full hold")
	check(
		not alarm.available and devices._handset.position != devices._handset_rest,
		"Phone keeps animating while alarm is locked"
	)
	await create_timer(0.4).timeout
	check(is_equal_approx(devices._dome.position.y, 0.095), "Dome returns to rest")
	check(
		devices._alarm_motion == null and alarm.available,
		"Still occupied enables another press after return"
	)

	alarm.activate()
	check(activations == 2, "Next press is accepted after cooldown")
	follow(scene, [scene.cabin.entry_point, scene.cabin.get_node("ApproachPoint")])
	await settled(scene.movement)
	check(not scene._has_elevator_occupant(), "Leaving cabin clears existing movement confirmation")
	await create_timer(0.2).timeout
	check(
		is_equal_approx(devices._dome.position.y, 0.075),
		"Departure does not interrupt the pressed animation"
	)
	await create_timer(5.0).timeout
	check(
		is_equal_approx(devices._dome.position.y, 0.095) and not alarm.available,
		"Empty cabin returns button without re-enabling it"
	)
	alarm.activated.emit()
	check(activations == 2, "Fresh occupancy check rejects a stale activation")


func other_cabins(scene: Node) -> void:
	var alarm = scene.devices.alarm
	for npc in [scene.marta, scene.story.godofredo]:
		npc.ground.global_position = npc.cabin.entry_point.global_position
		follow(npc, [npc.cabin.cabin_stop_point])
		await frames(2)
		check(
			not npc.is_in_cabin() and not alarm.available, "Other NPC still boarding does not count"
		)
		await settled(npc.movement)
		npc.ground.hide()
		await frames(2)
		check(
			npc.is_in_cabin() and not alarm.available,
			"Named cabin occupant never enables the alarm"
		)
		follow(npc, [npc.cabin.entry_point, npc.cabin.get_node("ApproachPoint")])
		var presses_before := activations
		alarm.activate()
		check(
			activations == presses_before, "Departure rejects a click before availability polling"
		)
		await settled(npc.movement)
		await frames(2)
		check(not alarm.available, "Other NPC leaving its cabin disables alarm")

	for npc in [scene.marta, scene.story.godofredo]:
		npc.ground.global_position = npc.cabin.cabin_stop_point.global_position
	await frames(2)
	check(not alarm.available, "Marta and Godofredo together do not count")
	scene.stage = scene.Stage.ENTERING_CABIN
	scene.actor.global_position = scene.cabin.cabin_stop_point.global_position
	await frames(2)
	check(alarm.available, "Common visitor with both named actors counts")
	for npc in [scene.marta, scene.story.godofredo]:
		npc.ground.global_position = scene.service_point.global_position
	for npc in [scene.marta, scene.story.godofredo]:
		npc.ground.global_position = npc.cabin.cabin_stop_point.global_position
		await frames(2)
		check(alarm.available, "Common visitor with one named actor counts")
		npc.ground.global_position = scene.service_point.global_position
	scene.actor.global_position = scene.cabin.get_node("ApproachPoint").global_position
	var texture: Texture2D = TEXTURE
	scene.watch.start_ride(6, texture, "Teste", false)
	await frames(2)
	check(
		scene.watch.has_passenger() and alarm.available,
		"Existing active ride counts as an occupant"
	)
	scene.watch._rider_holder.hide()
	await frames(2)
	check(
		scene.watch.riding and not alarm.available,
		"Ride UI delay after passenger exit does not count"
	)
	scene.watch.cancel()


func ride_alarm(scene: Node) -> void:
	var devices = scene.devices
	devices.alarm_clicked.connect(scene.story._on_alarm_clicked)
	var texture: Texture2D = TEXTURE
	scene.watch.start_ride(6, texture, "Teste", true)
	for i in 600:
		if scene.watch.alarm_open:
			break
		await process_frame
	check(
		scene.watch.alarm_open and devices.alarm.available,
		"Sabotaged ride exposes its original rescue window"
	)
	var warnings_before: int = scene.story.warnings
	var presses_before := activations
	devices.alarm.activate()
	check(
		scene.watch._alarm_hit and not scene.watch.alarm_open,
		"Accepted press still stops the sabotaged ride"
	)
	check(
		scene.story.warnings == warnings_before and activations == presses_before + 1,
		"Valid rescue runs once without false-alarm warning"
	)
	await create_timer(5.4).timeout
	scene.watch.cancel()
	scene.stage = scene.Stage.ENTERING_CABIN
	scene.actor.global_position = scene.cabin.cabin_stop_point.global_position
	scene.story.day = 3
	await frames(2)
	devices.alarm.activate()
	for i in 20:
		devices.alarm.activate()
		devices.alarm.activated.emit()
	check(
		scene.story.warnings == warnings_before + 1,
		"Repeated clicks during cooldown count just one false alarm on day 3"
	)
	await create_timer(5.4).timeout
	scene.watch.start_ride(6, texture, "Comum do Dia 3", true)
	for i in 600:
		if scene.watch.alarm_open:
			break
		await process_frame
	check(scene.watch.alarm_open and devices.alarm.available, "Day 3 common ride exposes a rescue window")
	devices.alarm.activate()
	check(scene.watch._alarm_hit and not scene.watch.alarm_open, "Day 3 alarm stops the sabotage")
	check(scene.story.warnings == warnings_before + 1, "Day 3 valid rescue adds no warning")
	devices.alarm_clicked.disconnect(scene.story._on_alarm_clicked)
	await create_timer(5.4).timeout


func ride_lifecycle() -> bool:
	var scene: Node = isolated_game()
	var watch: Node = scene.watch
	var results: Array[Dictionary] = []
	watch.ride_resolved.connect(results.append)
	var visit := {"visit_id": "first", "character_id": "model", "requested_floor": 4}
	watch.start_ride(6, TEXTURE, "Primeiro", true, false, false, visit)
	scene.stage = scene.Stage.TO_CABIN
	scene.actor.global_position = scene.cabin.get_node("ApproachPoint").global_position
	scene._advance_departure()
	check(
		scene.stage == scene.Stage.TO_CABIN and watch.riding and results.is_empty(),
		"The next visitor waits at the cabin without terminating the ride"
	)
	watch.start_ride(2, TEXTURE, "Outro", false)
	check(
		watch.active_ride.visit_id == "first" and watch.active_ride.passenger == "Primeiro",
		"An occupied cabin keeps the original visit"
	)
	watch.finish_now()
	watch.finish_now()
	watch.start_ride(6, TEXTURE, "Primeiro", true, false, false, visit)
	check(
		not watch.riding and results.size() == 1 and scene.story.taken == 1,
		"Completing or attempting to board the same visit again cannot duplicate a disappearance"
	)
	check(
		(
			results.back().outcome == "taken"
			and results.back().effective_floor == -1
			and results.back().dispatched_floor == 6
			and results.back().requested_floor == 4
		),
		"Skipping a planned sabotage before the alarm window retains its destination and disappearance"
	)

	var lucas := {
		"visit_id": "lucas",
		"story_character": "lucas",
		"event": "lucas_d2",
	}
	watch.start_ride(-1, TEXTURE, "Lucas", false, false, true, lucas)
	watch.finish_now()
	check(
		(
			results.back().outcome == "uncertain"
			and results.back().ride_outcome == "basement"
			and scene.story.basement == 1
			and scene.story.taken == 1
		),
		"A locked scripted descent retains its physical result and uncertain fate"
	)
	watch.start_ride(-1, TEXTURE, "Tião", false, true)
	watch.finish_now()
	check(
		results.back().outcome == "cleaner" and scene.story.basement == 1,
		"Finishing a cleaner's descent early retains its distinct outcome"
	)

	watch.start_ride(-1, TEXTURE, "Resgate", false)
	for i in 120:
		if watch.alarm_open:
			break
		await process_frame
	check(watch.press_alarm() and not watch.press_alarm(), "A ride accepts only one rescue")
	watch.finish_now()
	check(
		results.back().outcome == "saved_basement" and results.back().effective_floor == 0,
		"Finishing an interrupted descent returns the rescued visitor to the ground floor"
	)

	scene.story.day = 2
	watch.start_ride(6, TEXTURE, "Resgate durante a espera", true)
	scene.story.run_beat(scene.session.generation)
	for i in 180:
		if watch.alarm_open:
			break
		await process_frame
	check(watch.press_alarm(), "The confrontation leaves the current rescue window open")
	for i in 600:
		if not watch.riding:
			break
		await process_frame
	check(
		(
			results.back().outcome == "saved"
			and results.back().effective_floor == 6
			and scene.story._sabotage_alarmed
		),
		"The arriving rescue reaches its destination and selects the alarm dialogue"
	)

	for i in 180:
		if watch.is_cabin_ready():
			break
		await process_frame
	watch.start_ride(5, TEXTURE, "Pendente", true, false, false, {"visit_id": "pending"})
	scene.cancel_preview()
	watch.finish_now()
	await create_timer(6.0).timeout
	check(
		(
			results.size() == 6
			and results.back().visit_id == "pending"
			and results.back().outcome == "cancelled"
			and results.back().effective_floor == null
		),
		"Abandoning the shift resolves its pending ride once without a physical destination"
	)
	check(
		(
			watch.active_ride.is_empty()
			and watch.is_cabin_ready()
			and not watch.alarm_open
			and not watch.has_passenger()
			and not watch.screen.visible
			and scene.returns.is_idle()
		),
		"Abandoning the shift releases the cabin, alarm and pending returns"
	)
	check(
		(
			scene.story.saved == 2
			and scene.story.taken == 1
			and scene.story.basement == 1
			and scene.story.warnings == 0
			and scene.session.served_count == 0
		),
		"Only completed rides affect their counters, independently of attendance and warnings"
	)
	scene.queue_free()
	await frames(3)
	return true


func dialogue_lock(scene: Node) -> void:
	var devices = scene.devices
	scene.stage = scene.Stage.ENTERING_CABIN
	scene.actor.global_position = scene.cabin.cabin_stop_point.global_position
	for npc in [scene.marta, scene.story.godofredo]:
		npc.paper.dialogue.chars_per_second = 0
		npc.speak("Teste", "Primeira página. ".repeat(60))
		await frames(2)
		check(not devices.alarm.available, "Character speech blocks occupied alarm")
		var presses := activations
		devices.alarm.activated.emit()
		check(activations == presses, "Speech rejects direct activation")
		var event := InputEventAction.new()
		event.action = &"ui_accept"
		event.pressed = true
		npc.paper.forward_input(event)
		await frames(2)
		check(npc.paper.visible and not devices.alarm.available, "Intermediate page stays locked")
		for i in 100:
			if not npc.paper.visible:
				break
			npc.paper.forward_input(event)
			await frames(2)
		check(
			not npc.paper.visible and devices.alarm.available,
			"Last player advance releases speech lock"
		)
	devices.alarm.activate()
	await create_timer(0.2).timeout
	scene.marta.speak("Marta", "Aguarde.")
	await create_timer(5.3).timeout
	check(
		devices._alarm_motion == null and not devices.alarm.available,
		"Speech outlasts cooldown lock"
	)
	check(
		is_equal_approx(devices._dome.position.y, 0.095), "Speech does not interrupt button return"
	)
	scene.marta.paper.forward_input(_advance_event())
	await frames(2)
	check(devices.alarm.available, "Finished speech restores occupied button")
	scene.actor.global_position = scene.service_point.global_position
	scene.marta.speak("Marta", "Sem passageiro.")
	scene.marta.paper.forward_input(_advance_event())
	await frames(2)
	check(not devices.alarm.available, "Finished speech cannot enable an empty cabin")


func _advance_event() -> InputEventAction:
	var event := InputEventAction.new()
	event.action = &"ui_accept"
	event.pressed = true
	return event


func teardown(scene: Node) -> void:
	var devices = scene.devices
	var alarm = devices.alarm
	scene.stage = scene.Stage.ENTERING_CABIN
	scene.actor.global_position = scene.cabin.cabin_stop_point.global_position
	await frames(2)
	alarm.activate()
	await create_timer(0.2).timeout
	var motion: Tween = devices._alarm_motion
	var dome: Node3D = devices._dome
	devices.queue_free()
	await frames(2)
	check(not motion.is_valid(), "Removing device cancels its sole tween")
	check(
		is_equal_approx(dome.position.y, 0.095) and not alarm.available,
		"Removing device restores dome and disables interaction"
	)
	scene.queue_free()
	await frames(3)

	var next = isolated_game(0.25)
	check(
		is_equal_approx(next.devices.alarm_hold_seconds, 0.25), "Inspector value reaches the device"
	)
	next.stage = next.Stage.ENTERING_CABIN
	next.actor.global_position = next.cabin.cabin_stop_point.global_position
	await frames(2)
	next.devices.alarm.activate()
	await create_timer(0.55).timeout
	check(
		next.devices._alarm_motion == null and next.devices.alarm.available,
		"Configured hold duration controls the full cycle"
	)
	next.devices.alarm.activate()
	motion = next.devices._alarm_motion
	next.queue_free()
	await frames(3)
	check(not motion.is_valid(), "Scene replacement cancels pending alarm animation")
	var replacement = isolated_game()
	await frames(2)
	check(
		replacement.devices._alarm_motion == null and not replacement.devices.alarm.available,
		"New scene inherits no cooldown or occupancy"
	)
	replacement.queue_free()
	await frames(3)


func accompanied_cancel(event := "rodolfo_d3") -> bool:
	var scene = isolated_game()
	var watch = scene.watch
	var e3 = scene.get_node("RoomViewport/Room/Elevators/Elevator03")
	var results: Array[Dictionary] = []
	watch.ride_resolved.connect(results.append)
	var passengers: Array[String] = ["rodolfo", "boris"]
	var operation: int = e3.reserve(passengers, true, true)
	watch.start_ride(-1, TEXTURE, "Rodolfo", false, false, true,
		{"visit_id": "rodolfo", "event": event}, operation, e3, TEXTURE)
	check(watch.riding and e3.moving and e3.floor == 0, "Accompanied journey begins with the E3 manifest")
	watch.finish_now()
	check(watch.riding and results.is_empty(), "Skipping cannot confirm an accompanied disappearance")
	scene.cancel_preview()
	await frames(120)
	var result: Dictionary = results.front() if not results.is_empty() else {}
	check(results.size() == 1 and result.get("outcome") == "cancelled"
		and result.get("effective_floor") == null and scene.story.taken == 0,
		"Abandoning the descent emits only a cancellation")
	check(e3.is_available() and e3.occupants.is_empty() and watch.cabin == scene.cabin,
		"Cancellation frees E3 and restores the E1 monitor")
	scene.queue_free()
	await frames(3)
	return true


func _run() -> void:
	var scene = isolated_game()
	await boarding(scene)
	await cooldown(scene)
	await other_cabins(scene)
	await ride_alarm(scene)
	await dialogue_lock(scene)
	await teardown(scene)
	check(await ride_lifecycle(), "Ride lifecycle scenario ran to completion")
	check(await accompanied_cancel(), "Rodolfo cancellation scenario ran to completion")
	check(await accompanied_cancel("tiao_d3"), "Tião cancellation scenario ran to completion")
	print("ALARM_RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
