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
	for frame in 1000:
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
				stable_appearance = stable_appearance and at.x < -3.5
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
			and scene.desk.transfer.actor == scene.actor
		),
		"The head walks to the desk as the same actor and takes the badge and speech"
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
	await _drive_until(scene, func(): return scene.desk.badge.available)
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


func _drive_until(scene: Node, done: Callable) -> bool:
	for frame in 650:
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
