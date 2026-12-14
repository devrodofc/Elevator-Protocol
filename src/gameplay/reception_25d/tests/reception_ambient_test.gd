extends SceneTree
## Run with --headless --fixed-fps 60.

const SCENE = "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
const GAME = "res://src/gameplay/reception_25d/scripts/reception_3d.gd"
const Ambient = preload("res://src/gameplay/reception_25d/scripts/ambient_circulation.gd")
const Door = preload("res://src/gameplay/reception_25d/scripts/automatic_door.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check(await _shared_traffic(), "Shared traffic scenario completed")
	_check(await _activities(), "Seat and conversation scenario completed")
	_check(await _default_pair(), "Conversation and cancellation with default settings completed")
	_check(await _population_by_phase(), "Progressive population and report scenario completed")
	_check(await _zero_population(), "Disabled phase and pending admission scenario completed")
	_check(await _pause_and_restart(), "Pause and restart scenario completed")
	print("AMBIENT_35F_RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func _scene(population: int, fast_entries: bool = true) -> Node:
	seed(3504)
	load(GAME)._retry_day = 1
	var scene: Node = load(SCENE).instantiate()
	scene.ambient_population = population
	if fast_entries:
		scene.ambient_entry_min_seconds = 0.1
		scene.ambient_entry_max_seconds = 0.1
	root.add_child(scene)
	current_scene = scene
	scene.ambient._rng.seed = 3504
	scene.story.set_process(false)
	return scene


func _shared_traffic() -> bool:
	var scene := _scene(2)
	var ambient: Ambient = scene.ambient
	var left: Door = scene._door
	var right: Door = scene._exit_door
	var original: Array = scene.session.queue_data
	var returner: Node3D = scene.returns.actor.ground
	var first: Node3D
	var saved_positions: Dictionary = {}
	var previous: Dictionary = {}
	var both_moving := false
	var clean_routes := true
	var min_spacing := INF
	var peak := 0
	var left_queue := false
	var left_extra := false
	var revealed_by_door := false
	var right_extra := false
	var covered_by_door := false
	var right_return := false
	var return_started := false
	var yielded := false
	var draining := false
	for frame in 2500:
		await process_frame
		var listed: Array[Node3D] = scene.waiting_line._actors.duplicate()
		listed.append(scene.actor)
		listed.append(returner)
		for person in listed:
			left_queue = left_queue or (
				person.has_meta("visit_id") and left._passenger == person and person.visible
			)
		var positions: Dictionary = {}
		var spots: Array[int] = []
		for extra in ambient._extras:
			var ground := extra.ground
			if not ground.visible:
				continue
			var pos := ground.global_position
			var id := ground.get_instance_id()
			positions[id] = pos
			clean_routes = clean_routes and not ground.has_meta("visit_id")
			if extra.spot >= 0:
				clean_routes = clean_routes and not spots.has(extra.spot)
				spots.append(extra.spot)
			if not saved_positions.has(id):
				clean_routes = clean_routes and pos.distance_to(left.spawn_point.global_position) <= 0.07
				revealed_by_door = revealed_by_door or left.state == Door.State.OPENING
				var sprite: Texture2D = ground.get_node("TestVisitor").source_texture
				var common := Ambient.COMMON_NPCS.any(func(data: VisitorData): return sprite in data.sprites)
				clean_routes = clean_routes and common
			else:
				clean_routes = clean_routes and pos.distance_to(previous[id]) <= 0.07
			saved_positions[id] = pos
			for person in listed:
				if person.visible:
					min_spacing = minf(min_spacing, pos.distance_to(person.global_position))
			left_extra = left_extra or left._passenger == ground
			right_extra = right_extra or right._passenger == ground
			if left._passenger == ground and ambient._leg == Ambient.Leg.TO_INTEREST:
				left.close()
				clean_routes = clean_routes and left.state == Door.State.OPEN
			if right._passenger == ground and ambient._leg == Ambient.Leg.EXIT:
				right.close()
				clean_routes = clean_routes and right.state == Door.State.OPEN
			if ambient._leg == Ambient.Leg.CLOSING_EXIT and right._passenger == ground:
				right.open()
				covered_by_door = covered_by_door or right.state == Door.State.CLOSING
		for id in previous:
			if not positions.has(id):
				clean_routes = (
					clean_routes
					and previous[id].distance_to(right.spawn_point.global_position) <= 0.07
					and right.state == Door.State.CLOSED
				)
		previous = positions
		peak = maxi(peak, positions.size())
		both_moving = both_moving or (
			ambient._moving and ambient._moving.movement.is_processing()
			and scene.waiting_line._moving and scene.waiting_line._moving.visible
		)
		right_return = right_return or (right._passenger == returner and returner.visible)
		if not first and scene.stage == scene.Stage.AT_SERVICE:
			first = scene.actor
		if ambient._moving and ambient._leg == Ambient.Leg.WAIT_REAR and not return_started:
			_start_return(scene)
			return_started = true
		if ambient._moving and ambient._leg == Ambient.Leg.WAIT_EXIT and not scene.returns.is_idle():
			yielded = yielded or right._passenger != ambient._moving.ground
		if peak == 2 and right_extra and scene.returns.is_idle() and not draining:
			ambient.finish_shift()
			draining = true
		if draining and not ambient.has_people() and right.state == Door.State.CLOSED:
			break

	_check(
		left_queue and left_extra and both_moving,
		"Visitors and extras share admission and walk concurrently"
	)
	_check(
		peak == 2 and clean_routes,
		"Common sprites, two distinct places, correct doors and continuous steps"
	)
	_check(
		min_spacing >= 0.9 and is_finite(min_spacing),
		"Clearance from visitors %.2f m" % min_spacing
	)
	_check(revealed_by_door and covered_by_door, "Actors are revealed and covered by the door panels")
	_check(
		yielded and right_extra and right_return,
		"An E2 passenger and extras share the right door safely"
	)
	var future: Array = scene.session.queue_data
	_check(
		first == scene.actor and scene.stage == scene.Stage.AT_SERVICE
		and scene.visit_id == original[0].visit_id and future == original.slice(1)
		and scene.session.served_count == 0,
		"NPCs leave the active service, order, authored appearances and counters unchanged"
	)
	_check(
		draining and not ambient.has_people() and not scene._rear_passenger and not right.has_passage(),
		"Closing drains extras through the right with no remaining reservation"
	)
	scene.queue_free()
	await process_frame
	return true


func _start_return(scene: Node) -> void:
	var texture: Texture2D = Ambient.COMMON_NPCS[0].sprites[0]
	scene.watch.start_ride(1, texture, "Returning visitor", false, false, false, {
		"visit_id": "returning", "generation": scene.session.generation,
	})
	scene.watch.finish_now()
	scene.watch.start_ride(6, texture, "Next visitor", false, false, false, {"visit_id": "next"})
	scene.returns.on_boarding("next")


func _activities() -> bool:
	var scene := _scene(3)
	scene.ambient_dwell_min_seconds = 12.0
	scene.ambient_dwell_max_seconds = 14.0
	var ambient: Ambient = scene.ambient
	var seated: Ambient.Extra
	var group: Array[Ambient.Extra]
	var minimum_spacing := INF
	for frame in 1400:
		await process_frame
		var visible: Array[Vector3] = []
		group.clear()
		for extra in ambient._extras:
			if extra.ground.visible:
				for position in visible:
					minimum_spacing = minf(
						minimum_spacing, position.distance_to(extra.ground.global_position)
					)
				visible.append(extra.ground.global_position)
			if extra.seat_blend == 1.0:
				seated = extra
			if extra.talking:
				group.append(extra)
		if seated and group.size() == 2:
			break
	if not seated or group.size() != 2:
		scene.queue_free()
		await process_frame
		return false

	var seat := ambient._spots[seated.spot].seat
	var seat_xz := Vector2(seat.global_position.x, seat.global_position.z)
	var actor_xz := Vector2(seated.ground.global_position.x, seated.ground.global_position.z)
	_check(
		seat_xz.distance_to(actor_xz) <= 0.11 and not seated.movement.is_processing()
		and is_equal_approx(seated.facing.sprite.global_basis.y.length(), Ambient.SEATED_HEIGHT_SCALE),
		"An occupied chair holds a grounded, lowered PAPER sprite"
	)
	_check(minimum_spacing >= 0.9, "Figurants keep %.2f m of clearance" % minimum_spacing)
	_check(
		group[0].spot != group[1].spot and is_equal_approx(group[0].dwell_left, group[1].dwell_left)
		and group[0].dwell_left >= 12.0 and group[0].dwell_left <= 14.0,
		"The pair holds two reserved positions for a shared dwell sampled from the configured range"
	)
	var seated_time := seated.dwell_left
	var group_time := group[0].dwell_left
	scene.story._ring({"kind": "essential", "caller": "Marta", "lines": ["Teste de pausa"]})
	await create_timer(1.0).timeout
	_check(
		seated.seat_blend == 1.0 and seated.dwell_left == seated_time
		and group[0].talking and group[0].dwell_left == group_time,
		"An essential call preserves the seat, conversation and dwell times"
	)
	for i in 2:
		var extra := group[i]
		var direction := (group[1 - i].ground.global_position - extra.ground.global_position)
		var forward := extra.facing.sprite.global_basis.z.normalized()
		_check(forward.dot(direction.normalized()) >= 0.97, "PAPER turns toward its partner")
	scene.story._stop_ringing()

	ambient.finish_shift()
	var stood := false
	var walked := false
	var walking_upright := true
	for frame in 1800:
		await process_frame
		stood = stood or (
			ambient._moving == seated and ambient._leg == Ambient.Leg.STANDING
			and not seated.movement.is_processing()
		)
		if ambient._moving == seated and ambient._leg == Ambient.Leg.TO_REAR:
			walked = true
			walking_upright = (
				walking_upright and seated.seat_blend == 0.0
				and seated.facing.paper_height_scale == 1.0
			)
		if not ambient.has_people():
			break
	_check(
		stood and walked and walking_upright,
		"The seated extra stands before taking the exit route"
	)
	_check(
		not ambient.has_people() and not scene._rear_passenger and not scene._exit_door.has_passage()
		and not is_instance_valid(seated.ground) and scene.session.served_count == 0,
		"Closing releases spots and crossings without changing service counters"
	)
	scene.queue_free()
	await process_frame
	return true


func _default_pair() -> bool:
	var scene := _scene(2, false)
	var ambient: Ambient = scene.ambient
	var pair: Array[int] = []
	for frame in 3100:
		await process_frame
		pair.clear()
		for extra in ambient._extras:
			if extra.talking:
				pair.append(extra.ground.get_instance_id())
		if pair.size() == 2:
			break
	_check(pair.size() == 2, "The default population and entry intervals permit a conversation")
	scene.cancel_preview()
	await process_frame
	_check(
		not ambient.has_people()
		and pair.all(func(id: int) -> bool: return not is_instance_id_valid(id)),
		"Cancelling an active conversation releases both positions and actors"
	)
	scene.queue_free()
	await process_frame
	return true


func _population_by_phase() -> bool:
	var scene := _scene(3)
	scene.ambient_dwell_min_seconds = 12.0
	scene.ambient_dwell_max_seconds = 14.0
	scene.ambient_middle_entry_min_seconds = 3.0
	scene.ambient_middle_entry_max_seconds = 3.0
	scene.ambient_wind_down_entry_min_seconds = 6.0
	scene.ambient_wind_down_entry_max_seconds = 6.0
	var ambient: Ambient = scene.ambient
	var seated: Ambient.Extra
	var pair_size := 0
	for frame in 1400:
		await process_frame
		seated = null
		pair_size = 0
		for extra in ambient._extras:
			if extra.seat_blend == 1.0:
				seated = extra
			pair_size += int(extra.talking)
		if seated and pair_size == 2:
			break
	if not seated or pair_size != 2:
		scene.queue_free()
		await process_frame
		return false
	var seated_id := seated.ground.get_instance_id()
	var future: Array = scene.session.queue_data
	var state: int = scene.session.state
	var day_total: int = scene._day_total
	_check(
		ambient._phase == Ambient.Phase.OPENING and ambient._extras.size() == 3,
		"Busy opening supports an occupied chair and a pair"
	)

	scene.story._ring({"kind": "essential", "caller": "Marta", "lines": ["Pausa"]})
	var dwell := seated.dwell_left
	scene.session._served = ceili(day_total * 0.33)
	await create_timer(0.5).timeout
	_check(
		ambient._phase == Ambient.Phase.MIDDLE and ambient._population_limit == 2
		and ambient._entry_left == 3.0 and seated.dwell_left == dwell
		and ambient._extras.size() == 3,
		"Middle refreshes the interval and leaves current activities paused above the new cap"
	)
	scene.story._stop_ringing()
	scene.session._served = ceili(day_total * 0.66)
	await process_frame
	await process_frame
	_check(
		ambient._phase == Ambient.Phase.WIND_DOWN and ambient._population_limit == 1
		and ambient._entry_left >= 5.95 and ambient._entry_left <= 6.0
		and ambient._extras.size() == 3,
		"Wind-down applies the slower interval without removing visible actors"
	)

	var stood := false
	var dissolved := false
	var replacement: Ambient.Extra
	for frame in 2600:
		await process_frame
		stood = stood or (ambient._moving == seated and ambient._leg == Ambient.Leg.STANDING)
		dissolved = dissolved or ambient._extras.all(func(extra: Ambient.Extra) -> bool:
			return not extra.talking
		)
		if ambient._extras.size() == 1:
			var extra := ambient._extras[0]
			if extra.ground.get_instance_id() != seated_id and extra.seat_blend == 1.0:
				replacement = extra
				break
	_check(
		stood and dissolved and not is_instance_id_valid(seated_id) and replacement != null,
		"Occupants leave naturally and the rare admission uses one chair"
	)
	_check(
		scene.session.queue_data == future and scene.session.state == state
		and scene.session.served_count == ceili(day_total * 0.66),
		"Ambient phases only read session progress"
	)
	var active_id := replacement.ground.get_instance_id() if replacement else 0
	scene.session._served = day_total - 1
	await process_frame
	await process_frame
	_check(
		ambient._phase == Ambient.Phase.CLOSING and ambient._population_limit == 0,
		"The last visit ends admissions before the final service is counted"
	)
	scene.stage = scene.Stage.CONCLUDING
	scene._close_day(scene.session.generation, scene.session.schedule_config)
	var gated := false
	for frame in 1500:
		await process_frame
		gated = gated or (ambient.has_people() and not scene.hud._report.visible)
		if scene.hud._report.visible:
			break
	_check(
		gated and scene.hud._report.visible and not ambient.has_people()
		and not is_instance_id_valid(active_id) and not scene._exit_door.has_passage()
		and not scene._rear_passenger,
		"The report waits for the last ambient departure and the closed right door"
	)
	scene.queue_free()
	await process_frame
	return true


func _zero_population() -> bool:
	var scene := _scene(0)
	scene.ambient_middle_entry_min_seconds = 0.1
	scene.ambient_middle_entry_max_seconds = 0.1
	scene.ambient_wind_down_population = 0
	var ambient: Ambient = scene.ambient
	await create_timer(5.0).timeout
	_check(
		ambient._phase == Ambient.Phase.OPENING and not ambient.has_people(),
		"Zero opening capacity keeps the room clear of extras"
	)
	scene.session._served = ceili(scene._day_total * 0.33)
	var pending_id := 0
	for frame in 500:
		await process_frame
		if ambient._moving and ambient._leg == Ambient.Leg.WAIT_ENTRY:
			pending_id = ambient._moving.ground.get_instance_id()
			break
	_check(pending_id != 0, "A phase with capacity can admit after a zero-capacity opening")
	scene.session._served = ceili(scene._day_total * 0.66)
	await create_timer(1.0).timeout
	_check(
		ambient._phase == Ambient.Phase.WIND_DOWN and not is_instance_id_valid(pending_id)
		and not ambient.has_people() and not scene._door.has_passage(),
		"The new zero cap releases the hidden reservation before it enters"
	)
	scene.cancel_preview()
	scene.queue_free()
	await process_frame
	return true


func _pause_and_restart() -> bool:
	var scene := _scene(1)
	var ambient: Ambient = scene.ambient
	var left: Door = scene._door
	for frame in 1000:
		await process_frame
		if ambient._moving and ambient._leg == Ambient.Leg.WAIT_ENTRY:
			break
	if not ambient._moving or ambient._leg != Ambient.Leg.WAIT_ENTRY:
		scene.queue_free()
		await process_frame
		return false
	var actor := ambient._moving.ground
	scene.story._ring({"kind": "essential", "caller": "Marta", "lines": ["Teste de pausa"]})
	await create_timer(1.0).timeout
	_check(
		not actor.visible and not left.has_passage(),
		"A pending admission remains outside while an essential call rings"
	)
	scene.story._stop_ringing()
	for frame in 1000:
		await process_frame
		if ambient._moving and ambient._leg == Ambient.Leg.ACROSS_REAR:
			break
	_check(
		scene._rear_passenger == actor and actor.visible,
		"Resumed admission reuses its actor and acquires the rear crossing"
	)
	var walker := ambient._moving.movement if ambient._moving else null
	scene.cancel_preview()
	await process_frame
	_check(
		not is_instance_valid(actor) and not is_instance_valid(walker)
		and not scene._rear_passenger and not left.has_passage() and not scene._exit_door.has_passage(),
		"Cancel cleans actors, movement, both doors and the rear crossing"
	)
	scene.queue_free()
	await process_frame

	scene = _scene(1)
	ambient = scene.ambient
	for frame in 1600:
		await process_frame
		if ambient._moving and ambient._leg == Ambient.Leg.ACROSS_REAR:
			break
	var active := ambient._moving.ground if ambient._moving else null
	_check(active != null and scene._rear_passenger == active, "An extra is crossing when reloading")
	scene.session._served = ceili(scene._day_total * 0.66)
	await process_frame
	await process_frame
	scene._restart_shift()
	await scene_changed
	var fresh := current_scene
	_check(
		not is_instance_valid(active) and fresh != scene and not fresh.ambient.has_people()
		and not fresh._rear_passenger and fresh.session.served_count == 0
		and fresh.ambient._phase in [Ambient.Phase.INACTIVE, Ambient.Phase.OPENING],
		"Reload releases the crossing and resets the population phase and session"
	)
	fresh.queue_free()
	await process_frame
	return true
