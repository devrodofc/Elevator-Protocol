extends SceneTree
## Run with --headless --fixed-fps 60.

const SCENE = "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
const GAME = "res://src/gameplay/reception_25d/scripts/reception_3d.gd"
const Ambient = preload("res://src/gameplay/reception_25d/scripts/ambient_circulation.gd")
const Door = preload("res://src/gameplay/reception_25d/scripts/automatic_door.gd")
const PhoneRule = preload("res://src/gameplay/scripts/phone_rule.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check(await _forced_admissions(), "Dev admissions scenario completed")
	_check(await _shared_traffic(), "Shared traffic scenario completed")
	_check(await _activities(), "Seat and conversation scenario completed")
	_check(await _default_pair(), "Conversation and cancellation with default settings completed")
	_check(await _population_by_phase(), "Progressive population and report scenario completed")
	_check(await _zero_population(), "Disabled phase and pending admission scenario completed")
	_check(await _pause_and_restart(), "Pause and restart scenario completed")
	_check(await _random_opening(), "Default randomized opening completed")
	for count in range(4, 8):
		_check(await _expanded_population(count), "Expanded population %d completed" % count)
	print("AMBIENT_35I_RESULT checks=%d failures=%d" % [checks, failures])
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
	if population <= 3:
		scene.ambient_group_max_size = 2
		scene.ambient_walk_chance = 0.0
		scene.ambient_middle_population = 2
		scene.ambient_dwell_min_seconds = 5.0
		scene.ambient_dwell_max_seconds = 8.0
	if fast_entries:
		scene.ambient_entry_min_seconds = 0.1
		scene.ambient_entry_max_seconds = 0.1
	root.add_child(scene)
	current_scene = scene
	scene.ambient._rng.seed = 3504
	scene.story.set_process(false)
	return scene


func _forced_admissions() -> bool:
	var console: CanvasLayer = root.get_node("DevConsole")
	var textures: Dictionary = console.EXTRA_TEXTURES
	for variant: String in textures:
		var scene := _scene(1, false)
		scene.ambient_opening_min_population = 1
		scene.ambient_seat_chance = 1.0
		scene.ambient_entry_min_seconds = 100.0
		scene.ambient_entry_max_seconds = 100.0
		var ambient: Ambient = scene.ambient
		var texture: Texture2D = textures[variant]
		for frame in 600:
			if ambient._started and not scene._ambient_is_paused(false) \
					and ambient._entry_is_clear() and not is_instance_valid(scene._rear_passenger):
				break
			await process_frame
		paused = true
		_check(ambient.force_entry(texture) == null, "Forced admission respects pause")
		paused = false
		var was_entering: bool = scene.waiting_line._entering
		scene.waiting_line._entering = true
		_check(ambient.force_entry(texture) == null, "Forced admission yields to the visitor queue")
		scene.waiting_line._entering = was_entering
		console.execute("/extra unknown")
		_check(console.log_lines[-1].begins_with("Uso:") and ambient._extras.is_empty(),
			"Unknown variants leave the scene untouched")
		console.execute("/extra " + variant)
		var extra: Ambient.Extra = ambient._moving
		_check(extra != null and console.log_lines[-1].ends_with(texture.resource_path),
			"The console reports the exact admitted texture")
		if extra == null:
			scene.queue_free()
			await process_frame
			continue
		var sprite := extra.facing.sprite as Ambient.Paper
		var ground := extra.ground
		_check(sprite.source_texture == texture and sprite.has_paper_animation(),
			"The admitted actor has the authored PAPER appearance")
		var frames_seen: Dictionary = {}
		_check(ambient._left.has_passage() and ambient.force_entry() == null,
			"A second command cannot interrupt a pending passage")
		var entered_hall := false
		var seated := false
		for frame in 1800:
			if not is_instance_valid(ground):
				break
			var point := ground.global_position
			entered_hall = entered_hall or (ground.is_visible_in_tree() \
				and ambient._hall_bounds.has_point(Vector2(point.x, point.z)))
			seated = seated or extra.seat_blend == 1.0
			_note_frame(sprite, frames_seen)
			if seated:
				break
			await process_frame
		_check(entered_hall and seated, "The forced actor walks into the hall and sits")
		ambient.finish_shift()
		var took_right_door := false
		for frame in 1800:
			if not is_instance_valid(ground):
				break
			took_right_door = took_right_door or ambient._right._passenger == ground
			_note_frame(sprite, frames_seen)
			await process_frame
		_check(took_right_door and not is_instance_valid(ground),
			"The forced actor exits through the right before being freed")
		for side in ["front", "back"]:
			_check(frames_seen.has(side + "_idle") and frames_seen.has(side + "_walk"),
				"%s stands and walks %s on real routes: %s" % [variant, side, frames_seen.keys()])
		scene.queue_free()
		await process_frame
	return true


func _common_texture_count() -> int:
	var textures: Dictionary = {}
	for data in Ambient.COMMON_NPCS:
		for texture in data.sprites:
			textures[texture] = true
	return textures.size()


## Records which directional frame an extra displays (front/back, idle/walk).
func _note_frame(sprite: Ambient.Paper, seen: Dictionary) -> void:
	var profile = sprite._animation
	if profile == null or not sprite.is_visible_in_tree():
		return
	for back in [false, true]:
		var side := "back" if back else "front"
		if sprite.texture == profile.frame(back, 0).texture:
			seen[side + "_idle"] = true
		elif sprite.texture in [profile.frame(back, 1).texture, profile.frame(back, 3).texture]:
			seen[side + "_walk"] = true


func _expanded_population(count: int) -> bool:
	var scene := _scene(count, false)
	scene.ambient_opening_min_population = count
	var group_size := 4 if count == 6 else 3
	scene.ambient_group_min_size = group_size
	scene.ambient_group_max_size = group_size
	scene.ambient_seat_chance = 1.0 if count == 4 else 0.0
	scene.ambient_walk_chance = 1.0 if count == 7 else 0.0
	var ambient: Ambient = scene.ambient
	var minimum_gap := INF
	var minimum_visitor_gap := INF
	var unique_reservations := true
	var distinct_textures: Dictionary = {}
	var fill_seconds := 0.0
	for frame in 4800:
		await process_frame
		var positions: Array[Vector3] = []
		var reserved: Array[int] = []
		distinct_textures.clear()
		var visitors: Array[Node3D] = scene.waiting_line._actors.duplicate()
		visitors.append(scene.actor)
		for extra in ambient._extras:
			unique_reservations = unique_reservations and not reserved.has(extra.spot)
			reserved.append(extra.spot)
			if not extra.ground.visible:
				continue
			var point := extra.ground.global_position
			for other in positions:
				minimum_gap = minf(minimum_gap, point.distance_to(other))
			for visitor in visitors:
				if visitor.visible:
					minimum_visitor_gap = minf(
						minimum_visitor_gap, point.distance_to(visitor.global_position)
					)
			positions.append(point)
			distinct_textures[extra.facing.sprite.source_texture] = true
		if ambient._opening_filled and not ambient._moving:
			fill_seconds = float(frame + 1) / 60.0
			break
	if not ambient._opening_filled:
		scene.queue_free()
		await process_frame
		return false
	_check(
		ambient._extras.size() == count and unique_reservations
			and distinct_textures.size() == mini(count, _common_texture_count()),
		"Opening reaches %d unique reservations and uses all common textures" % count
	)
	_check(
		minimum_gap >= 0.63 and minimum_visitor_gap >= 0.85,
		"Actor clearances %.2f m ambient, %.2f m visitors" % [minimum_gap, minimum_visitor_gap]
	)
	print("AMBIENT_OPENING count=%d simulated_seconds=%.1f" % [count, fill_seconds])

	var chairs := 0
	var walking := 0
	var groups: Dictionary[Marker3D, int] = {}
	for extra in ambient._extras:
		var spot := ambient._spots[extra.spot]
		chairs += int(extra.seat_blend == 1.0)
		walking += int(spot.seat == null and spot.group == null)
		if extra.talking:
			groups[spot.group] = groups.get(spot.group, 0) + 1
	var sizes := groups.values()
	sizes.sort()
	if count >= 5:
		_check(
			groups.size() == 2 and groups.keys()[0].global_position.x * groups.keys()[1].global_position.x < 0.0,
			"Simultaneous conversations occupy opposite sides"
		)
		_check(
			scene.waiting_line._actors.size() == scene.waiting_line._slots.size()
			and scene.stage == scene.Stage.AT_SERVICE,
			"The populated reception keeps a full queue and an active desk"
		)
		var camera: Camera3D = scene.orientation.camera
		_check(groups.keys().all(func(group: Marker3D) -> bool:
			return camera.is_position_in_frustum(group.global_position + Vector3.UP)
		), "Both conversation areas are visible from the desk")
	match count:
		4:
			_check(chairs == 4, "All four chairs can be occupied simultaneously")
		5:
			_check(sizes == [2, 3], "A pair and a trio coexist in separate areas")
		6:
			_check(sizes == [2, 4], "A pair and a four-person group coexist")
		7:
			_check(sizes == [3, 3] and walking == 1, "Two trios and one passing extra coexist")

	if count == 7:
		await _full_reception_traffic(scene)
		scene.queue_free()
		await process_frame
		return true
	ambient.finish_shift()
	for frame in 5400:
		await process_frame
		if not ambient.has_people():
			break
	_check(
		not ambient.has_people() and not scene._rear_passenger and not scene._exit_door.has_passage()
		and scene.session.served_count == 0,
		"All %d leave and release reservations without changing attendance" % count
	)
	scene.queue_free()
	await process_frame
	return true


func _full_reception_traffic(scene: Node) -> void:
	var ambient: Ambient = scene.ambient
	var camera: Camera3D = scene.orientation.camera
	var saved_rotation := camera.rotation
	var bounds := ambient._hall_bounds.grow(-ambient._paper_radius - scene.ambient_wall_margin)
	var radius := ambient._paper_radius
	var right_group: Node3D = ambient._room.get_node("VisitorPositions/AmbientRoutes/RightGroup")
	var routes: Node3D = ambient._room.get_node("ElevatorRoutes")
	var corridor_x: float = routes.get_node("CorridorEntry").position.x
	var clear := true
	for point: Node3D in right_group.get_children():
		var at := ambient._room.to_local(point.global_position)
		clear = clear and bounds.has_point(Vector2(at.x, at.z))
		clear = clear and at.x - corridor_x >= radius + 0.87 + scene.ambient_actor_margin
		for cabin in ["Elevator02TurnPoint", "Elevator03TurnPoint"]:
			clear = clear and absf(at.z - routes.get_node(cabin).position.z) >= radius + 0.87
	_check(clear, "Right parking keeps full PAPER width clear of the walls and E2/E3 routes")
	var visible := false
	var yaw_limit: int = roundi(camera.directional_angular_amplitude)
	for yaw in range(-yaw_limit, yaw_limit + 1):
		camera.rotation.y = deg_to_rad(yaw)
		for point: Node3D in right_group.get_children():
			visible = visible or camera.is_position_in_frustum(point.global_position + Vector3.UP)
	camera.rotation = saved_rotation
	_check(visible, "Right parking remains visible within the allowed desk yaw")

	var guest = scene.story.godofredo
	var returning = scene.returns.actor
	var texture: Texture2D = Ambient.COMMON_NPCS[0].sprites[0]
	var entry: Dictionary = scene.visit_entry
	var session: ReceptionSession = scene.session
	var destination := RuleValidator.andar_esperado(
		entry.visitor, entry.dialogue, session.day_number, session.active_rules, entry
	)
	if destination == RuleValidator.DENY_ACTION and entry.dialogue.andar_desejado == 6:
		session.add_extra_rule(PhoneRule.convidado(scene.story.guard, entry.nome, ""))
		destination = 6
	_check(destination in range(1, 7), "Full reception has an eligible E1 passenger")
	scene.returns.pending.append({"visit_id": "traffic_e2", "texture": texture, "effective_floor": 2})
	var story_position := Marker3D.new()
	scene.service_point.add_child(story_position)
	story_position.position = Vector3(-1.35, 0.0, -0.7)
	var e3_arrival: bool = await guest.arrive_from_cabin(null, null, story_position, false)
	_check(e3_arrival and guest.ground.visible and ambient._extras.size() == 7,
		"E3 disembarks while both groups and all seven extras are present")
	scene.desk.select_floor(destination)
	scene.desk.confirm_selection()
	ambient.finish_shift()
	var boarding := false
	var e2_exit := false
	var min_ambient_gap := INF
	var min_visitor_gap := INF
	for frame in 6600:
		await process_frame
		if frame % 8 == 0:
			_advance_dialogue()
		boarding = boarding or scene.watch.active_ride.get("visit_id") == entry.visit_id
		e2_exit = e2_exit or scene._exit_door._passenger == returning.ground
		var visitors: Array[Node3D] = scene.waiting_line._actors.duplicate()
		visitors.append_array([scene.actor, returning.ground, guest.ground])
		var extras: Array[Node3D] = []
		for extra in ambient._extras:
			if not extra.ground.visible:
				continue
			var position := extra.ground.global_position
			for person in visitors:
				if person.visible:
					min_visitor_gap = minf(min_visitor_gap, position.distance_to(person.global_position))
			for other in extras:
				min_ambient_gap = minf(min_ambient_gap, position.distance_to(other.global_position))
			extras.append(extra.ground)
		if not ambient.has_people() and scene.returns.is_idle() and not guest.busy:
			break
	_check(boarding and e2_exit, "E1 boards and E2 disembarks through the populated room")
	_check(
		is_finite(min_visitor_gap) and min_visitor_gap >= 0.85 and min_ambient_gap >= 0.63,
		"Minimum clearance: %.2f m from visitors, %.2f m between extras" % [min_visitor_gap, min_ambient_gap]
	)
	_check(not ambient.has_people() and not scene._rear_passenger and not scene._exit_door.has_passage(),
		"All seven leave without a stranded actor or reservation")


func _advance_dialogue() -> void:
	for pressed in [true, false]:
		var event := InputEventAction.new()
		event.action = &"ui_accept"
		event.pressed = pressed
		root.push_input(event, true)


func _random_opening() -> bool:
	var scene := _scene(7, false)
	var ambient: Ambient = scene.ambient
	var queue: Array = scene.session.queue_data
	var targets: Dictionary = {}
	for seed_value in 24:
		ambient._rng.seed = seed_value
		ambient._phase = Ambient.Phase.INACTIVE
		ambient._update_phase()
		targets[ambient._population_limit] = true
	_check(
		targets.size() == 4 and targets.has_all([4, 5, 6, 7])
		and scene.session.queue_data == queue and scene.session.served_count == 0,
		"The default range reaches all four targets independently of the agenda"
	)
	for frame in 4800:
		await process_frame
		if ambient._opening_filled:
			break
	_check(ambient._opening_filled, "Default activity chances reach the randomized target")
	scene.cancel_preview()
	await process_frame
	_check(not ambient.has_people() and not scene._rear_passenger, "Abandon clears the full opening")
	scene.queue_free()
	await process_frame
	return true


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
	var entry_reserved := false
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
	for frame in 4400:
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
				clean_routes = clean_routes and pos.distance_to(left.arrival_point().global_position) <= 0.07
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
			if left._passenger == ground and ambient._leg == Ambient.Leg.CLEARING_ENTRY:
				left.close()
				clean_routes = clean_routes and left.state == Door.State.OPEN
			if right._passenger == ground and ambient._leg == Ambient.Leg.EXIT \
					and not right.has_cleared_exit(pos):
				right.close()
				clean_routes = clean_routes and right.state == Door.State.OPEN
			if right._passenger == ground and right.state == Door.State.CLOSING:
				right.open()
				covered_by_door = covered_by_door or right.state == Door.State.CLOSING
		for id in previous:
			if not positions.has(id):
				clean_routes = (
					clean_routes
					and previous[id].distance_to(right.departure_point().global_position) <= 0.07
					and right.state == Door.State.CLOSED
				)
		previous = positions
		peak = maxi(peak, positions.size())
		if ambient._leg == Ambient.Leg.CLEARING_ENTRY and ambient._moving:
			entry_reserved = entry_reserved or scene._rear_passenger == ambient._moving.ground
			clean_routes = clean_routes and (
				not scene.waiting_line.is_admitting() or not scene.waiting_line._moving.visible
			)
		right_return = right_return or (right._passenger == returner and returner.visible)
		if not first and scene.stage == scene.Stage.AT_SERVICE:
			first = scene.actor
		if ambient._moving and ambient._leg in [Ambient.Leg.WAIT_REAR, Ambient.Leg.WAIT_EXIT] \
				and not return_started:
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
		left_queue and left_extra and entry_reserved,
		"Visitors and extras reserve the shared entry before crossing"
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
	for frame in 2400:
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
	_check(minimum_spacing >= 0.63, "Figurants keep %.2f m of clearance" % minimum_spacing)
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
	for frame in 2900:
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
	for frame in 2400:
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
	for frame in 3800:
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
	for frame in 1800:
		await process_frame
		if ambient._moving and ambient._leg == Ambient.Leg.CLEARING_ENTRY:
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
	for frame in 2400:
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
