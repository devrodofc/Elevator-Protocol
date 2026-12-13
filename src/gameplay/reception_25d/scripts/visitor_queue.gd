extends Node
## Physical waiting positions for the front of ReceptionSession's queue.

const Movement = preload("res://src/gameplay/reception_25d/scripts/visitor_movement.gd")
const Orientation = preload("res://src/gameplay/reception_25d/scripts/visitor_orientation.gd")
const Door = preload("res://src/gameplay/reception_25d/scripts/automatic_door.gd")
const VisitSprite = preload("res://src/gameplay/reception_25d/scripts/test_sprite.gd")

var _presentation: Node2D
var _template: Node3D
var _session: ReceptionSession
var _door: Door
var _entrance: Marker3D
var _join: Marker3D
var _slots: Array[Marker3D] = []
var _actors: Array[Node3D] = []
var _moving: Node3D
var _entering: bool = false
var _generation: int = -1


func setup(presentation: Node2D) -> void:
	_presentation = presentation
	_template = presentation.actor
	_session = presentation.session
	_door = presentation._door
	_entrance = presentation._entrance
	var positions := presentation.get_node("RoomViewport/Room/VisitorPositions")
	_join = positions.get_node("QueueJoinPoint")
	for index in range(1, 5):
		_slots.append(positions.get_node("QueuePoint%02d" % index))
	set_process(false)


func start() -> void:
	if _generation != _session.generation:
		cancel()
		_generation = _session.generation
	set_process(true)


func front_is_ready() -> bool:
	return (
		not _actors.is_empty()
		and _actors[0].visible
		and _actors[0] != _moving
		and _actors[0].global_position.is_equal_approx(_slots[0].global_position)
	)


func take_front(visit_id: String) -> Node3D:
	if front_is_ready() and _actors[0].get_meta("visit_id") == visit_id:
		return _actors.pop_front()
	return null


func _process(_delta: float) -> void:
	if _generation != _session.generation:
		cancel()
		return
	if _moving:
		if _entering and not _moving.visible:
			if _door.begin_passage(_moving) and _door.state == Door.State.OPEN:
				_moving.show()
				_walker(_moving).start_from(
					_door.spawn_point, [_entrance, _join, _slots[_actors.size() - 1]]
				)
			return
		if _entering and _door.has_cleared_passage(_moving.global_position):
			_door.end_passage(_moving)
			_entering = false
		if _walker(_moving).is_processing():
			return
		_moving = null
	# Advance from the front, so a visitor only walks into a slot its predecessor has vacated.
	for index in _actors.size():
		if not _actors[index].global_position.is_equal_approx(_slots[index].global_position):
			_moving = _actors[index]
			_walker(_moving).follow_route([_slots[index]])
			return
	if _actors.size() < _slots.size():
		var waiting := _session.queue_data
		if _actors.size() < waiting.size():
			_add_visitor(waiting[_actors.size()])
		elif _actors.is_empty():
			set_process(false)


func _add_visitor(entry: Dictionary) -> void:
	var ground := Node3D.new()
	ground.name = "QueuedVisitor"
	ground.set_meta("visit_id", entry["visit_id"])
	ground.set_meta("visit_entry", entry)
	for part in ["TestVisitor", "ContactShadow"]:
		ground.add_child(_template.get_node(part).duplicate())
	ground.hide()
	_template.get_parent().add_child(ground, true)
	ground.global_position = _slots[0].global_position
	_actors.append(ground)
	var sprite := ground.get_node("TestVisitor") as VisitSprite
	if not _presentation._apply_appearance(entry, sprite):
		return
	var walker := Movement.new()
	walker.name = "Movement"
	walker.visitor = ground
	walker.floor_reference = _presentation.service_point
	walker.movement_speed = _presentation.movement.movement_speed
	ground.add_child(walker)
	var facing := Orientation.new()
	facing.name = "Orientation"
	facing.sprite = sprite
	facing.movement = walker
	facing.service_point = _presentation.service_point
	facing.camera = _presentation.orientation.camera
	facing.orientation_mode = _presentation.orientation.orientation_mode
	facing.allow_mode_key = false
	ground.add_child(facing)
	facing.face_when_idle(_presentation.service_point)
	_moving = ground
	_entering = true


func _walker(ground: Node3D) -> Movement:
	return ground.get_node("Movement") as Movement


func cancel() -> void:
	set_process(false)
	for ground in _actors:
		ground.hide()
		var walker := ground.get_node_or_null("Movement") as Movement
		if walker:
			walker.stop()
		if is_instance_valid(_door):
			_door.end_passage(ground)
		ground.queue_free()
	_actors.clear()
	_moving = null
	_entering = false


func _exit_tree() -> void:
	cancel()
