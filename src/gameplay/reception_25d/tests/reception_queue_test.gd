extends SceneTree
## Run with --headless --fixed-fps 60.

const SCENE = "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
const GAME_SCRIPT = "res://src/gameplay/reception_25d/scripts/reception_3d.gd"
const Validator = preload("res://src/shared/scripts/rule_validator.gd")
const Door = preload("res://src/gameplay/reception_25d/scripts/automatic_door.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check(await _scenario(), "Queue scenario completed")
	_check(await _pause_and_drain(), "Queue pause and drain scenario completed")
	print("QUEUE_35B_RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func _scenario() -> bool:
	seed(3502)
	load(GAME_SCRIPT)._retry_day = 1
	var scene: Node = load(SCENE).instantiate()
	scene.initial_entrance = 1
	root.add_child(scene)
	current_scene = scene
	var session: Node = scene.session
	var original: Array = session.queue_data
	var snapshots: Dictionary = {}
	for entry: Dictionary in original:
		snapshots[entry.visit_id] = entry

	var by_id: Dictionary = {}
	var positions: Dictionary = {}
	var earliest_before_service := false
	var stable_appearance := true
	var continuous_steps := true
	var min_spacing := INF
	var settled := false
	# The exterior approach adds walking time to each of the five admissions.
	var door: Door = scene._door
	var approach := door.arrival_route([])
	var distance := 0.0
	var origin := door.arrival_point().global_position
	for point in approach:
		distance += origin.distance_to(point.global_position)
		origin = point.global_position
	var extra_frames := ceili(60.0 * distance / scene.movement.movement_speed) * 5
	for frame in 1000 + extra_frames:
		await process_frame
		var visible: Array[Node3D] = []
		var people: Array = scene.waiting_line._actors.duplicate()
		people.append(scene.actor)
		for ground: Node3D in people:
			if not ground.visible or not ground.has_meta("visit_id"):
				continue
			visible.append(ground)
			var id: String = ground.get_meta("visit_id")
			var at := ground.global_position
			if not by_id.has(id):
				by_id[id] = ground
				stable_appearance = (stable_appearance and door.name == &"EntranceLeft"
					and at.distance_to(door.arrival_point().global_position) <= 0.07)
			else:
				continuous_steps = (
					continuous_steps
					and by_id[id] == ground
					and at.distance_to(positions[id]) <= 0.07
				)
			positions[id] = at
			var shown: Dictionary = ground.get_meta("visit_entry")
			stable_appearance = (
				stable_appearance
				and snapshots.has(id)
				and shown.nome == snapshots[id].nome
				and ground.get_node("TestVisitor").source_texture == snapshots[id].sprite
			)
			if session.current_visit_id.is_empty():
				earliest_before_service = (
					session.served_count == 0 and not session.has_started_visit_named(shown.nome)
				)
		for i in visible.size():
			for j in range(i + 1, visible.size()):
				var gap := visible[i].global_position.distance_to(visible[j].global_position)
				min_spacing = minf(min_spacing, gap)
		settled = scene.stage == scene.Stage.AT_SERVICE and _full_line(scene)
		if settled:
			break

	_check(settled and min_spacing >= 1.5, "Four waiting positions fill with clearance")
	_check(
		earliest_before_service and session.served_count == 0,
		"Physical entrance precedes service and does not count or start a visit"
	)
	_check(
		stable_appearance and by_id.keys() == snapshots.keys().slice(0, 5),
		"Visitors enter on the left with the assigned names, sprites and queue order"
	)
	_check(
		(
			continuous_steps
			and scene.actor == by_id.get(original[0].visit_id)
			and scene.desk.paper.get_parent() == scene.actor
		),
		"The head walks to the desk as the same actor and starts the visit with its own speech"
	)
	if not settled:
		scene.queue_free()
		await process_frame
		return false

	var first: Node3D = scene.actor
	var next: Node3D = by_id[original[1].visit_id]
	var deny := MartaRule.new()
	deny.andar_pedido = scene.visit_entry.dialogue.andar_desejado
	deny.andar_destino = Validator.DENY_ACTION
	session.add_extra_rule(deny)
	await _drive_until(scene, func(): return scene.desk._can_choose())
	scene.desk.select_floor(Validator.DENY_ACTION)
	scene.desk.confirm_selection()
	var distance_to_queue := INF
	var previous := next.global_position
	for frame in 1300:
		await process_frame
		if is_instance_valid(first) and first.visible:
			for ground: Node3D in scene.waiting_line._actors:
				if ground.visible:
					var gap := first.global_position.distance_to(ground.global_position)
					distance_to_queue = minf(distance_to_queue, gap)
		continuous_steps = continuous_steps and next.global_position.distance_to(previous) <= 0.07
		previous = next.global_position
		if scene.stage == scene.Stage.AT_SERVICE and scene.actor == next:
			break
		if frame % 8 == 0:
			_advance(scene)

	_check(
		is_finite(distance_to_queue) and distance_to_queue >= 1.4,
		"The refused visitor leaves via the side aisle without walking through the queue"
	)
	_check(
		(
			continuous_steps
			and scene.actor == next
			and session.current_visit_id == original[1].visit_id
			and session.served_count == 1
			and scene.departed_count == 1
		),
		"The next waiting actor advances once and service follows the agenda"
	)

	var old_actors: Array = scene.waiting_line._actors.duplicate()
	old_actors.append(scene.actor)
	var old_id := scene.get_instance_id()
	scene._restart_shift()
	for frame in 240:
		if current_scene and current_scene.get_instance_id() != old_id:
			break
		await process_frame
	_check(
		old_actors.all(func(ground): return not is_instance_valid(ground)),
		"Restart frees the old waiting and active actors"
	)
	if not current_scene or current_scene.get_instance_id() == old_id:
		return false
	scene = current_scene
	var opening := await _drive_until(scene, func(): return scene._door.has_passage())
	var fresh: Array = scene.waiting_line._actors.duplicate()
	_check(
		(
			opening
			and not fresh.is_empty()
			and scene.session.served_count == 0
			and fresh.all(func(ground): return not snapshots.has(ground.get_meta("visit_id")))
		),
		"Restart begins a fresh line with new IDs and no previous service count"
	)
	scene.cancel_preview()
	await create_timer(1.0).timeout
	_check(
		(
			fresh.all(func(ground): return not is_instance_valid(ground))
			and scene.waiting_line._actors.is_empty()
			and not scene._door.has_passage()
			and scene._door.state == Door.State.CLOSED
		),
		"Cancellation in the vestibule releases the door and removes waiting actors"
	)
	scene.queue_free()
	await process_frame
	return true


func _full_line(scene: Node) -> bool:
	var line: Node = scene.waiting_line
	if line._actors.size() != line._slots.size() or line._moving:
		return false
	for index in line._slots.size():
		var ground: Node3D = line._actors[index]
		if (
			not ground.visible
			or not ground.global_position.is_equal_approx(line._slots[index].global_position)
		):
			return false
		if ground.get_meta("visit_id") != scene.session.queue_data[index].visit_id:
			return false
	return true


func _pause_and_drain() -> bool:
	seed(3502)
	load(GAME_SCRIPT)._retry_day = 1
	var scene: Node = load(SCENE).instantiate()
	root.add_child(scene)
	current_scene = scene
	var session: Node = scene.session
	var ids: Array = session.queue_data.map(func(entry: Dictionary): return entry.visit_id)
	var reserved := await _drive_until(scene, func(): return scene._door.has_passage())
	_check(reserved, "The first visitor approaches the left door")
	if not reserved:
		scene.queue_free()
		await process_frame
		return false

	var first: Node3D = scene.waiting_line._moving
	_check(
		first.global_position.is_equal_approx(scene._door.arrival_point().global_position),
		"The waiting actor is already anchored outside behind the facade before becoming visible"
	)
	scene.story.set_process(false)
	scene.story._ring({"kind": "essential", "caller": "Marta", "lines": ["Teste de espera"]})
	await create_timer(3.0).timeout
	_check(
		(
			scene.devices.ringing
			and not first.visible
			and not scene._door.has_passage()
			and session.current_visit_id.is_empty()
			and session.served_count == 0
		),
		"An essential call suspends admission and releases the hidden visitor's door reservation"
	)
	scene.story._stop_ringing()
	scene.stage = scene.Stage.MARTA
	await create_timer(1.0).timeout
	_check(
		not first.visible and not scene._door.has_passage() and session.current_visit_id.is_empty(),
		"A story interval also keeps a pending visitor outside the room"
	)
	scene.stage = scene.Stage.WAITING_FOR_QUEUE
	scene.story.set_process(true)
	var at_entrance := await _drive_until(
		scene,
		func():
			return (
				first.visible
				and first.global_position.z > scene._door.spawn_point.global_position.z + 0.5
			)
	)
	var heading: Vector3 = first.get_node("TestVisitor").global_basis.z.normalized()
	_check(
		at_entrance and heading.z > 0.95, "PAPER faces into the hall while crossing the left door"
	)
	var full := await _drive_until(
		scene, func(): return scene.stage == scene.Stage.AT_SERVICE and _full_line(scene), 1200
	)
	_check(full and scene.actor == first, "Resuming fills the line and promotes the original actor")
	if full:
		var head: Node3D = scene.waiting_line._actors.front()
		var front: Vector3 = head.get_node("TestVisitor").global_basis.z.normalized()
		_check(front.z > 0.95, "PAPER faces the counter while waiting at the head of the line")

	var departures: Array[String] = []
	scene.visit_departed.connect(func(id: String): departures.append(id))
	var min_gap := INF
	var partial := false
	var saw_rule := false
	var kept_desk_locked := true
	for frame in 16000:
		await process_frame
		if scene.hud._report.visible:
			break
		if session.state == session.State.RULE:
			saw_rule = true
			kept_desk_locked = kept_desk_locked and not scene.desk._can_choose()
		var waiting_count: int = scene.waiting_line._actors.size()
		if departures.size() >= 2 and waiting_count > 0 and waiting_count < 4:
			partial = true
		if scene.actor.visible and scene.stage == scene.Stage.TO_CABIN:
			for ground: Node3D in scene.waiting_line._actors:
				if ground.visible:
					min_gap = minf(
						min_gap, scene.actor.global_position.distance_to(ground.global_position)
					)
		if frame % 8 != 0:
			continue
		_advance(scene)
		if scene.stage == scene.Stage.AT_SERVICE and scene.desk._can_choose():
			var entry: Dictionary = scene.visit_entry
			var code := Validator.andar_esperado(
				entry.visitor, entry.dialogue, session.day_number, session.active_rules, entry
			)
			scene.desk.select_floor(code)
			scene.desk.confirm_selection()

	_check(
		is_finite(min_gap) and min_gap >= 0.9,
		"Visitors boarding E1 keep clear of the head of the physical line (%.2f)" % min_gap
	)
	_check(saw_rule and kept_desk_locked, "The line never unlocks service during a rule interval")
	_check(
		scene.hud._report.visible and departures == ids and session.served_count == ids.size(),
		"Refills follow agenda order through to the report"
	)
	_check(
		(
			partial
			and session.queue_data.is_empty()
			and scene.waiting_line._actors.is_empty()
			and not scene.waiting_line.is_processing()
			and not scene._door.has_passage()
		),
		"The partial line drains completely and stops admitting people"
	)
	scene.queue_free()
	await process_frame
	return true


func _drive_until(scene: Node, done: Callable, frame_limit: int = 650) -> bool:
	for frame in frame_limit:
		if done.call():
			return true
		if frame % 8 == 0:
			_advance(scene)
		await process_frame
	return false


func _advance(scene: Node) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_SPACE
	event.pressed = true
	root.push_input(event, true)
	event = InputEventKey.new()
	event.keycode = KEY_SPACE
	root.push_input(event, true)
	if scene.devices.ringing:
		scene.devices.phone_clicked.emit()
