extends SceneTree

## Run with --headless --fixed-fps 60.
const SCENE = "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
const Door = preload("res://src/gameplay/reception_25d/scripts/automatic_door.gd")
const TEXTURE = preload("res://src/npcs/assets/npc_male_1/npc_male_1_frame_1.png")

var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	check(await _occluded_exit(), "Exit geometry scenario ran to completion")
	check(await _refusal_and_return(), "Shared exit scenario ran to completion")
	check(await _story_exit_and_return(), "Narrative exit scenario ran to completion")
	check(await _story_arrival_and_return(), "Narrative arrival scenario ran to completion")
	check(await _interrupt(false), "Cancellation scenario ran to completion")
	check(await _interrupt(true), "Restart scenario ran to completion")
	print("SHARED_DOORS_RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func _isolated_scene() -> Node:
	var scene: Node = load(SCENE).instantiate()
	root.add_child(scene)
	current_scene = scene
	scene.session.close()
	scene.set_process(false)
	scene.story.set_process(false)
	scene.director.set_process(false)
	return scene


func _start_return(scene: Node) -> void:
	var watch: Node = scene.watch
	(
		watch
		. start_ride(
			1,
			TEXTURE,
			"Returning visitor",
			false,
			false,
			false,
			{
				"visit_id": "returning",
				"generation": scene.session.generation,
			}
		)
	)
	watch.finish_now()
	watch.start_ride(6, TEXTURE, "Next visitor", false, false, false, {"visit_id": "next"})
	scene.returns.on_boarding("next")


func _occluded_exit() -> bool:
	var scene := _isolated_scene()
	var door: Door = scene._exit_door
	var room: Node3D = door.get_parent().get_parent()
	var camera = room.get_node("ReceptionCamera")
	var pier := room.get_node("Structure/BackPierRight") as MeshInstance3D
	var obstruction := pier.global_transform * pier.get_aabb()
	var destination := door.departure_point().global_position
	check(
		door.has_cleared_exit(destination) and destination.distance_to(door.spawn_point.global_position) > 2.0,
		"The hidden endpoint extends beyond the original vestibule and door clearance"
	)
	var rays_tested := 0
	for angle: float in [-25.0, 25.0]:
		camera._directional_yaw = deg_to_rad(angle)
		await process_frame
		await process_frame
		var hidden := true
		for x in [-0.55, 0.55]:
			for y in [0.0, 2.2]:
				for z in [-0.55, 0.55]:
					var corner := destination + Vector3(x, y, z)
					if camera.is_position_in_frustum(corner):
						rays_tested += 1
						hidden = hidden and obstruction.intersects_segment(
							camera.global_position, corner
						) != null
		check(hidden, "The entire standing envelope is occluded or offscreen at %s degrees" % angle)
	check(rays_tested > 0, "The endpoint's geometry occlusion was tested inside the camera frustum")
	scene.queue_free()
	await process_frame
	return true


func _refusal_and_return() -> bool:
	var scene := _isolated_scene()
	var door: Door = scene._exit_door
	var returner: Node = scene.returns.actor
	returner.movement.movement_speed = 2.3
	_start_return(scene)
	for frame in 600:
		if returner.ground.visible and returner.ground.global_position.z <= -7.8:
			break
		await process_frame
	check(returner.ground.visible, "An eligible visit comes out of E2")

	scene.actor.global_position = (
		scene.get_node("RoomViewport/Room/VisitorPositions/QueueJoinPoint").global_position
	)
	scene.actor.show()
	scene._pending_result = {"floor_code": 999}
	scene._start_departure()

	var min_distance := INF
	var leaf_moved_during_crossing := false
	var refused_crossed := false
	var returner_crossed := false
	var walked_after_closing := false
	for frame in 480:
		await process_frame
		scene._advance_departure()
		var refused_at: Vector3 = scene.actor.global_position
		var returner_at: Vector3 = returner.ground.global_position
		var refused_crossing: bool = scene.stage == scene.Stage.EXITING \
			and not door.has_cleared_exit(refused_at)
		var returner_crossing: bool = returner.ground.visible and returner_at.z < -9.9 \
			and not door.has_cleared_exit(returner_at)
		refused_crossed = refused_crossed or refused_crossing
		returner_crossed = returner_crossed or returner_crossing
		if door.state == Door.State.CLOSED and door._passenger == returner.ground:
			walked_after_closing = walked_after_closing or (
				returner.ground.visible and returner.movement.is_processing()
			)
		if scene.actor.visible and returner.ground.visible:
			min_distance = minf(min_distance, refused_at.distance_to(returner_at))
		if refused_crossing or returner_crossing:
			# The ambient door event can request closure independently of the actors.
			door.close()
			leaf_moved_during_crossing = leaf_moved_during_crossing or door.state != Door.State.OPEN
		if not scene.actor.visible and scene.returns.is_idle() and door.state == Door.State.CLOSED:
			break
	check(
		is_finite(min_distance) and min_distance >= 0.65,
		"Refusal and E2 kept their distance (minimum %.2f)" % min_distance
	)
	check(not leaf_moved_during_crossing, "The right door stayed open during each crossing")
	check(walked_after_closing, "A returner stays reserved and walking after the panels close")
	var vestibule: Vector3 = door.departure_point().global_position
	check(
		(
			refused_crossed
			and returner_crossed
			and not scene.actor.visible
			and scene.actor.global_position.is_equal_approx(vestibule)
			and returner.ground.global_position.is_equal_approx(vestibule)
			and scene.returns.is_idle()
			and door.state == Door.State.CLOSED
		),
		"Both visitors finish the right exit and the door closes"
	)
	scene.queue_free()
	await process_frame
	return true


func _story_exit_and_return() -> bool:
	var scene := _isolated_scene()
	var door: Door = scene._exit_door
	var returner: Node = scene.returns.actor
	var lucas: Node = scene.story._lucas_actor()
	lucas.ground.show()
	lucas.ground.global_position = (
		scene.get_node("RoomViewport/Room/ElevatorRoutes/RetreatPoint").global_position
	)
	lucas.movement.movement_speed = 3.6
	returner.movement.movement_speed = 2.3
	_start_return(scene)
	for frame in 600:
		if returner.ground.visible and returner.ground.global_position.z <= -5.4:
			break
		await process_frame
	lucas.leave_through(door, scene._exit_entrance)
	var closest := INF
	var closed_during_crossing := false
	for frame in 600:
		await process_frame
		if lucas.ground.visible and returner.ground.visible:
			var other: Vector3 = returner.ground.global_position
			closest = minf(closest, lucas.ground.global_position.distance_to(other))
		if (
			(lucas.ground.visible and lucas.ground.global_position.z < -9.9
				and not door.has_cleared_exit(lucas.ground.global_position))
			or (returner.ground.visible and returner.ground.global_position.z < -9.9
				and not door.has_cleared_exit(returner.ground.global_position))
		):
			closed_during_crossing = closed_during_crossing or door.state != Door.State.OPEN
		if not lucas.busy and scene.returns.is_idle() and door.state == Door.State.CLOSED:
			break
	check(
		is_finite(closest) and closest >= 0.65,
		"Narrative exit and E2 kept their distance (minimum %.2f)" % closest
	)
	check(not closed_during_crossing, "A narrative exit cannot close the door on an E2 visitor")
	var vestibule: Vector3 = door.departure_point().global_position
	check(
		(
			not lucas.ground.visible
			and not returner.ground.visible
			and lucas.ground.global_position.is_equal_approx(vestibule)
			and returner.ground.global_position.is_equal_approx(vestibule)
			and scene.returns.is_idle()
			and door.state == Door.State.CLOSED
		),
		"Both the narrative exit and E2 visitor complete their exit"
	)
	scene.queue_free()
	await process_frame
	return true


func _story_arrival_and_return() -> bool:
	var scene := _isolated_scene()
	var returner: Node = scene.returns.actor
	var marta: Node = scene.marta
	returner.movement.movement_speed = 2.3
	_start_return(scene)
	for frame in 600:
		if returner.ground.visible:
			break
		await process_frame
	await create_timer(0.7).timeout
	marta.arrive_from_cabin()

	var closest := INF
	var e3_open_while_e2_walks := false
	for frame in 600:
		await process_frame
		if marta.cabin.state == marta.cabin.State.OPEN and returner.movement.is_processing():
			e3_open_while_e2_walks = true
		if marta.ground.visible and returner.ground.visible:
			var other: Vector3 = returner.ground.global_position
			closest = minf(closest, marta.ground.global_position.distance_to(other))
		if not marta.busy and scene.returns.is_idle():
			break
	check(
		is_finite(closest) and closest >= 0.65,
		"E3 arrival and E2 exit kept their distance (minimum %.2f)" % closest
	)
	check(e3_open_while_e2_walks, "E3 can open independently while E2 uses the corridor")
	check(
		marta.ground.visible and not marta.busy and scene.returns.is_idle(),
		"The E3 arrival and E2 exit both finish"
	)
	scene.queue_free()
	await process_frame
	return true


func _interrupt(restart: bool) -> bool:
	var scene := _isolated_scene()
	var returner: Node = scene.returns.actor
	var entry: Door = scene._door
	var exit: Door = scene._exit_door
	_start_return(scene)
	for frame in 720:
		var on_exit: bool = exit.has_passage()
		if (
			on_exit
			and (
				exit.state == Door.State.CLOSED and returner.movement.is_processing()
				if restart
				else exit.state == Door.State.CLOSING
			)
		):
			break
		await process_frame
	var godofredo: Node = scene.story.godofredo
	godofredo.arrive_from_entrance(entry, scene._entrance)
	var marta: Node = scene.marta
	scene.director._set_indicator(marta.cabin_name, 0)
	marta.movement.reset_at(scene.service_point)
	marta.ground.show()
	marta.leave_into_cabin()
	check(entry.state == Door.State.OPENING and entry.has_passage(), "The left door is opening")
	check(exit.has_passage(), "The E2 visitor still holds the right door")
	check(
		scene._corridor_passenger == marta.ground,
		(
			"Marta holds the corridor while walking to E3 (owner %s, busy %s, E3 at %d)"
			% [scene._corridor_passenger, marta.busy, marta.cabin.floor]
		)
	)

	if restart:
		var old_id := scene.get_instance_id()
		scene._restart_shift()
		for frame in 120:
			if current_scene and current_scene.get_instance_id() != old_id:
				break
			await process_frame
		check(
			is_instance_valid(current_scene) and current_scene.get_instance_id() != old_id,
			"Restart replaces the interrupted scene"
		)
		if is_instance_valid(current_scene):
			check(
				(
					not current_scene._exit_door.has_passage()
					and current_scene._exit_door.state == Door.State.CLOSED
					and not is_instance_valid(current_scene._corridor_passenger)
					and current_scene.returns.is_idle()
					and current_scene.returns.pending.is_empty()
				),
				"Restart starts with a clean exit, corridor and E2 state"
			)
			current_scene.queue_free()
	else:
		scene.cancel_preview()
		var stopped_at: Vector3 = returner.ground.global_position
		await create_timer(1.5).timeout
		check(
			(
				not entry.has_passage()
				and not exit.has_passage()
				and entry.state == Door.State.CLOSED
				and exit.state == Door.State.CLOSED
				and entry._tween == null
				and exit._tween == null
				and not is_instance_valid(scene._corridor_passenger)
			),
			"Cancel clears reservations, closes both exterior doors and kills their tweens"
		)
		check(
			(
				not returner.ground.visible
				and not godofredo.ground.visible
				and not marta.ground.visible
				and returner.ground.global_position == stopped_at
				and returner.movement._path.is_empty()
				and godofredo.movement._path.is_empty()
				and marta.movement._path.is_empty()
				and scene.returns.is_idle()
			),
			"Cancelled routes stay empty and actors cannot resume walking"
		)
		scene.queue_free()
	await process_frame
	return true
