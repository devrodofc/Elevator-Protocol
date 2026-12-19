extends Node
## Marta's 2.5D actor: a second floor-anchored sprite with its own movement, orientation and PAPER speech.
## Uses its configured cabin. Every awaited call returns false if cancel() ran meanwhile.

const Movement = preload("res://src/gameplay/reception_25d/scripts/visitor_movement.gd")
const OrientationScript = preload("res://src/gameplay/reception_25d/scripts/visitor_orientation.gd")
const Paper = preload("res://src/gameplay/reception_25d/scripts/paper_dialogue.gd")
const Cabin = preload("res://src/gameplay/reception_25d/scripts/elevator_door.gd")
const Door = preload("res://src/gameplay/reception_25d/scripts/automatic_door.gd")
const CABIN: String = "Elevator02"
const PaperSprite = preload("res://src/gameplay/reception_25d/scripts/test_sprite.gd")
const MARTA_PAPER = preload("res://src/npcs/assets/marta/paper_animation.tres")
const MARTA_WITH_BAG = preload("res://src/npcs/assets/marta/states/with_bag/paper_animation.tres")
const MARTA_ANGER = preload("res://src/npcs/assets/marta/states/anger_paper_animation.tres")
const MARTA_BLOODY = preload("res://src/npcs/assets/marta/states/bloody_paper_animation.tres")
const DEFAULT_SPRITE = preload("res://src/npcs/assets/marta/marta_1_frame.png")
const ANGER_SPRITE = preload("res://src/npcs/assets/marta/marta_anger.png")

var presentation: Node2D
## Cabin and sprite of this actor (the 3D game also uses this script for Godofredo, in cabin 3).
var cabin_name: String = CABIN
var default_sprite: Texture2D = DEFAULT_SPRITE
var ground: Node3D
var sprite: Sprite3D
var movement: Movement
var orientation: OrientationScript
var paper: Paper
var cabin: Cabin
var busy: bool = false
var visit_id: String = ""
var character_id: String = ""
var passenger_id: String:
	get: return str(get_instance_id()) if visit_id.is_empty() else visit_id
var _version: int = 0
var _cabin_operation: int = 0
var _passage_door: Door
var _room: Node3D
var _service_point: Marker3D


func setup(owner_scene: Node2D) -> void:
	presentation = owner_scene
	_room = presentation.get_node("RoomViewport/Room")
	_service_point = presentation.service_point
	cabin = _room.get_node("Elevators/" + cabin_name)
	# Same sprite and contact shadow as the visitor, without the visitor's runtime children (paper, metadata).
	ground = Node3D.new()
	ground.name = "MartaGround"
	for part in ["TestVisitor", "ContactShadow"]:
		ground.add_child(presentation.actor.get_node(part).duplicate())
	ground.position = _service_point.position
	_room.add_child(ground)
	ground.hide()
	sprite = ground.get_node("TestVisitor")
	var paper_sprite := sprite as PaperSprite
	if default_sprite == DEFAULT_SPRITE:
		paper_sprite.paper_animations = paper_sprite.paper_animations.duplicate()
		if MARTA_PAPER not in paper_sprite.paper_animations:
			paper_sprite.paper_animations.append(MARTA_PAPER)
		paper_sprite.paper_animations.append(MARTA_WITH_BAG)
		paper_sprite.paper_animations.append(MARTA_ANGER)
		paper_sprite.paper_animations.append(MARTA_BLOODY)
	paper_sprite.apply_visit_texture(default_sprite)
	movement = Movement.new()
	movement.visitor = ground
	movement.floor_reference = _service_point
	movement.movement_speed = presentation.movement.movement_speed
	add_child(movement)
	orientation = OrientationScript.new()
	orientation.sprite = sprite
	orientation.movement = movement
	orientation.service_point = _service_point
	orientation.camera = presentation.orientation.camera
	orientation.orientation_mode = presentation.orientation.orientation_mode
	add_child(orientation)
	# Only the visitor's orientation reads P; this one follows it, so the key is never consumed twice.
	orientation.set_process_input(false)
	paper = Paper.new()
	paper.fixed_to_actor = presentation.fixed_paper
	ground.add_child(paper)


func _process(_delta: float) -> void:
	if orientation and orientation.orientation_mode != presentation.orientation.orientation_mode:
		orientation.orientation_mode = presentation.orientation.orientation_mode


## Intro: from the entrance vestibule to the counter, like a visitor.
func arrive_from_entrance(door: Door, entrance: Marker3D) -> bool:
	var version := _version
	busy = true
	if not await _until(func(): return _begin_door_passage(door), version):
		return false
	# The Day 3 story actor enters from the left and leaves through E3.
	var with_bag: bool = default_sprite == DEFAULT_SPRITE and cabin_name == "Elevator03" \
		and presentation.session.day_number == 3 and door.name == "EntranceLeft"
	sprite.apply_visit_texture(MARTA_WITH_BAG.base_texture if with_bag else default_sprite)
	orientation.face_when_idle(null)
	movement.reset_at(door.arrival_point())
	ground.show()
	if not await _until(func(): return door.state == Door.State.OPEN, version):
		return false
	var join := _room.get_node("VisitorPositions/QueueJoinPoint") as Marker3D
	_follow(door.arrival_route([entrance, join, _service_point]))
	var settled := func() -> bool:
		if not door.has_cleared_passage(ground.global_position):
			return false
		_end_door_passage()
		return _at(_service_point) and (door.state == Door.State.CLOSED or door.has_passage())
	return await _finish(settled, version)


## Rules, failure and end of day: out of the cabin to the counter. arrival_sprite replaces it on arrival.
## A shared operation supplies the manifest for an accompanied arrival.
func arrive_from_cabin(
	arrival_sprite: Texture2D = null, start_sprite: Texture2D = null, target: Marker3D = null,
	sound: bool = true, operation: int = 0, from_floor: int = 0
) -> bool:
	var goal: Marker3D = target if target else _service_point
	var routes: Node3D = _room.get_node("ElevatorRoutes")
	var route: Array[Marker3D] = [
		cabin.entry_point, cabin.get_node("ApproachPoint"),
		routes.get_node(cabin_name + "TurnPoint"), routes.get_node("CorridorEntry"),
		presentation.desk_retreat_point(), goal,
	]
	var version := _version
	var texture := start_sprite if start_sprite else default_sprite
	if not await _exit_cabin(texture, route, passenger_id, operation, sound, from_floor):
		return false
	if not await _finish(func(): return _at(goal), version):
		return false
	presentation.end_corridor_passage(ground)
	if arrival_sprite:
		sprite.apply_visit_texture(arrival_sprite)
	return true


## Walks from where the actor stands to `target` (inside the hall).
func walk_to(target: Marker3D) -> bool:
	var version := _version
	busy = true
	orientation.face_when_idle(null)
	_follow([target])
	return await _finish(func(): return _at(target), version)


## From where the actor stands, out through `door` (hidden in the vestibule, door closed behind).
func leave_through(door: Door, entrance: Marker3D, from_counter: bool = true) -> bool:
	var version := _version
	busy = true
	orientation.face_when_idle(null)
	var approach: Marker3D = presentation._exit_approach
	var route: Array[Marker3D] = [approach]
	if from_counter:
		route.push_front(presentation.desk_retreat_point())
	_follow(route)
	return await _cross_exit(door, entrance, approach, version)


## Roteiro v4.1 (G06): out of this cabin and across the hall to leave through `door` (a visitor coming back
## down in cabin 2).
func exit_cabin_through(
	door: Door, entrance: Marker3D, texture: Texture2D, visit_id: String, from_floor: int
) -> bool:
	var version := _version
	var routes: Node3D = _room.get_node("ElevatorRoutes")
	var approach: Marker3D = _room.get_node("VisitorPositions/ExitFromElevators")
	var route: Array[Marker3D] = [cabin.entry_point, cabin.get_node("ApproachPoint"),
		routes.get_node(cabin_name + "TurnPoint"), approach]
	if not await _exit_cabin(texture, route, visit_id, 0, true, from_floor):
		return false
	return await _cross_exit(door, entrance, approach, version)


func _cross_exit(door: Door, entrance: Marker3D, approach: Marker3D, version: int) -> bool:
	if not await _until(func(): return _at(approach), version):
		return false
	presentation.end_corridor_passage(ground)
	if not await _until(func(): return _begin_door_passage(door), version):
		return false
	if not await _until(func(): return door.state == Door.State.OPEN, version):
		return false
	orientation.face_when_idle(null)
	_follow(door.departure_route(entrance))
	var point := door.departure_point()
	var finished := func() -> bool:
		return door.update_departure(ground, _at(point)) if door.exit_hidden else _at(point)
	if not await _until(finished, version):
		return false
	ground.hide()
	_end_door_passage()
	busy = false
	return true


func _begin_door_passage(door: Door) -> bool:
	if not door.begin_passage(ground):
		return false
	_passage_door = door
	return true


func _end_door_passage() -> void:
	if is_instance_valid(_passage_door):
		_passage_door.end_passage(ground)
	_passage_door = null


func _begin_corridor_passage() -> bool:
	return not presentation.exit_right or presentation.begin_corridor_passage(ground)


func _exit_cabin(
	texture: Texture2D, route: Array[Marker3D], passenger: String, operation: int,
	sound: bool, from_floor: int = 0
) -> bool:
	if busy:
		return false
	var own_operation := operation == 0
	if own_operation:
		operation = cabin.reserve([passenger], false, true)
	if not cabin.has_passenger(operation, passenger) or passenger not in cabin.occupants:
		return false
	var version := _version
	_cabin_operation = operation
	busy = true
	if own_operation and (cabin.floor != 0 or from_floor != 0):
		if not await _bring_cabin_to_lobby(version, from_floor):
			return false
	if not await _until_cabin(func(): return cabin.begin_passage(operation, passenger), version):
		return false
	sprite.apply_visit_texture(texture)
	orientation.face_when_idle(null)
	movement.reset_at(cabin.cabin_stop_point)
	ground.hide()
	cabin.open()
	if sound:
		if from_floor != 0 or passenger != passenger_id:
			Audio.play_sfx(Audio.CHEGOU_ELEVADOR, -6.0, 1.0)
		else:
			Audio.play_sfx(Audio.CHEGOU_ELEVADOR, 0.0, 0.7)
	if not await _until_cabin(func(): return cabin.state == Cabin.State.OPEN, version):
		return false
	if not await _until_cabin(_begin_corridor_passage, version):
		return false
	ground.show()
	_follow(route)
	if not await _until_cabin(func(): return cabin.has_exited_passage(ground.global_position), version):
		return false
	cabin.disembark(operation, passenger)
	if cabin.occupants.is_empty():
		cabin.close()
		if not await _until_cabin(func(): return cabin.state == Cabin.State.CLOSED, version):
			return false
		cabin.release(operation)
	_cabin_operation = 0
	return true


func _bring_cabin_to_lobby(version: int, from_floor: int = 0) -> bool:
	var director: Node = presentation.get("director")
	if director == null:
		cancel()
		return false
	if from_floor != 0:
		director._set_indicator(cabin_name, from_floor)
	var arrived: bool = await director.travel(cabin_name, 0, false, _cabin_operation, true)
	if version != _version:
		return false
	if not arrived:
		cancel()
	return arrived


## Skippable speech on her own paper; max_seconds <= 0 waits for the player only.
func speak(
	speaker: String, text: String, max_seconds: float = 0.0, on_finished: Callable = Callable()
) -> bool:
	var version := _version
	busy = true
	paper.present({"nome": speaker}, ground, sprite, orientation.camera)
	var finished := func() -> void:
		if version == _version and is_inside_tree():
			on_finished.call()
	if on_finished.is_valid():
		paper.dialogue.finished.connect(finished, CONNECT_ONE_SHOT)
	if paper.fixed_to_actor and presentation.has_method("claim_speech_hint"):
		var hint_character := character_id if not character_id.is_empty() else speaker.to_lower()
		paper.dialogue.show_continue_hint = presentation.claim_speech_hint(hint_character)
	paper.dialogue.display_dialogue(speaker, text, true)
	await paper.dialogue.wait_for_advance(max_seconds)
	if is_instance_valid(paper) and paper.dialogue.finished.is_connected(finished):
		paper.dialogue.finished.disconnect(finished)
	if version != _version or not is_inside_tree():
		return false
	paper.clear()
	busy = false
	return true


## From the counter into the actor's cabin; an owned trip can continue to a specified floor.
func leave_into_cabin(operation: int = 0, destination: int = 0) -> bool:
	if busy:
		return false
	var own_operation := operation == 0
	if own_operation:
		operation = cabin.reserve([passenger_id], false)
	if not cabin.has_passenger(operation, passenger_id) or passenger_id in cabin.occupants:
		return false
	var version := _version
	_cabin_operation = operation
	busy = true
	if cabin.floor != 0 and not cabin.moving:
		if not await _bring_cabin_to_lobby(version):
			return false
	orientation.face_when_idle(null)
	var routes: Node3D = _room.get_node("ElevatorRoutes")
	var approach := cabin.get_node("ApproachPoint") as Marker3D
	if not await _until_cabin(_begin_corridor_passage, version):
		return false
	_follow([presentation.desk_retreat_point(), routes.get_node("CorridorEntry") as Marker3D,
		routes.get_node(cabin_name + "TurnPoint") as Marker3D, approach])
	if not await _until_cabin(func(): return _at(approach), version):
		return false
	if not await _until_cabin(func(): return cabin.begin_passage(operation, passenger_id), version):
		return false
	orientation.face_when_idle(cabin)
	cabin.open()
	if not await _until_cabin(func(): return cabin.state == Cabin.State.OPEN, version):
		return false
	orientation.face_when_idle(null)
	_follow([cabin.entry_point, cabin.cabin_stop_point])
	if not await _until_cabin(func(): return _at(cabin.cabin_stop_point), version):
		return false
	ground.hide()
	_clear_bag()
	cabin.board(operation, passenger_id)
	presentation.end_corridor_passage(ground)
	if cabin.all_aboard(operation):
		cabin.close()
		if not await _until_cabin(func(): return cabin.state == Cabin.State.CLOSED, version):
			return false
	if own_operation:
		if destination != 0:
			var director: Node = presentation.get("director")
			var arrived: bool = await director.travel(cabin_name, destination, false, operation)
			if version != _version or not arrived:
				return false
		cabin.release(operation)
	_cabin_operation = 0
	busy = false
	return true


func cancel() -> void:
	_version += 1
	busy = false
	if is_instance_valid(movement):
		movement.stop()
	_end_door_passage()
	if is_instance_valid(presentation):
		presentation.end_corridor_passage(ground)
	if is_instance_valid(cabin):
		cabin.release(_cabin_operation)
	_cabin_operation = 0
	if is_instance_valid(paper):
		paper.clear()
	if is_instance_valid(ground):
		ground.hide()

	_clear_bag()


func _clear_bag() -> void:
	if is_instance_valid(sprite) and sprite.source_texture == MARTA_WITH_BAG.base_texture:
		sprite.apply_visit_texture(default_sprite)


## A click on this actor's balloon advances it like Space.
func _input(event: InputEvent) -> void:
	if paper == null or not paper.visible:
		return
	var desk = presentation.desk
	if desk and not desk.modal.kind.is_empty():
		return
	if paper.click_advances(event):
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if paper == null or not paper.visible or not event.is_action_pressed("ui_accept"):
		return
	var desk = presentation.desk
	if desk and not desk.modal.kind.is_empty():
		return
	# RoomView does not forward input; same path as the visitor's paper in DeskService.
	paper.forward_input(event)
	get_viewport().set_input_as_handled()


func _follow(route: Array[Marker3D]) -> void:
	movement.follow_route(route)


## Same exact movement completion used by leave_into_cabin, including hidden cabin occupants.
func is_in_cabin() -> bool:
	return is_instance_valid(ground) and is_instance_valid(cabin) and _at(cabin.cabin_stop_point)


func _at(target: Marker3D) -> bool:
	var at := ground.global_position
	var goal := target.global_position
	return not movement.is_processing() and Vector2(at.x, at.z).is_equal_approx(Vector2(goal.x, goal.z))


func _until(condition: Callable, version: int) -> bool:
	while version == _version and is_inside_tree() and not condition.call():
		await get_tree().process_frame
	return version == _version and is_inside_tree()


func _until_cabin(condition: Callable, version: int) -> bool:
	var operation := _cabin_operation
	var finished: bool = await _until(
		func(): return not cabin.owns(operation) or condition.call(), version
	)
	if finished and not cabin.owns(operation):
		cancel()
		return false
	return finished


## Last wait of a movement: also clears busy when it succeeds.
func _finish(condition: Callable, version: int) -> bool:
	var ok: bool = await _until(condition, version)
	if ok:
		busy = false
	return ok


func _exit_tree() -> void:
	cancel()
