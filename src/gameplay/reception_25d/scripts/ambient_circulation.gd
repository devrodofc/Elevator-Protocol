extends Node
## Background circulation through the west aisle, independent of reception sessions.

enum Leg {
	WAIT_ENTRY, OPENING_ENTRY, TO_INTEREST, TO_REAR, WAIT_REAR, ACROSS_REAR,
	WAIT_EXIT, EXIT, CLOSING_EXIT,
}

const Movement = preload("res://src/gameplay/reception_25d/scripts/visitor_movement.gd")
const Orientation = preload("res://src/gameplay/reception_25d/scripts/visitor_orientation.gd")
const Door = preload("res://src/gameplay/reception_25d/scripts/automatic_door.gd")
const Paper = preload("res://src/gameplay/reception_25d/scripts/test_sprite.gd")
const COMMON_NPCS: Array[VisitorData] = [
	preload("res://src/npcs/resources/Day1/common_npc_female1.tres"),
	preload("res://src/npcs/resources/Day1/common_npc_male1.tres"),
]

class Extra:
	var ground: Node3D
	var movement: Movement
	var spot: int
	var dwell_left: float

var _room: Node3D
var _presentation: Node2D
var _template: Node3D
var _left: Door
var _right: Door
var _entrance: Marker3D
var _exit: Marker3D
var _entrance_clear: Marker3D
var _west_turn: Marker3D
var _rear_turn: Marker3D
var _exit_wait: Marker3D
var _approaches: Array[Marker3D] = []
var _interests: Array[Marker3D] = []
var _rng := RandomNumberGenerator.new()
var _extras: Array[Extra] = []
# A moving extra has the west aisle to itself. The other extras wait off the aisle.
var _moving: Extra
var _leg: Leg
var _entry_left: float
var _started := false
var _draining := false


func setup(presentation: Node2D) -> void:
	_presentation = presentation
	_template = presentation.actor
	_room = _template.get_parent()
	_left = presentation._door
	_right = presentation._exit_door
	_entrance = presentation._entrance
	_exit = presentation._exit_entrance
	var routes := _room.get_node("VisitorPositions/AmbientRoutes")
	_entrance_clear = routes.get_node("EntranceClear")
	_west_turn = routes.get_node("WestTurn")
	_rear_turn = routes.get_node("RearTurn")
	_exit_wait = routes.get_node("ExitWait")
	for i in range(1, 4):
		_approaches.append(routes.get_node("Approach%02d" % i))
		_interests.append(routes.get_node("Interest%02d" % i))
	_rng.randomize()
	set_process(false)


func start() -> void:
	if _started or _draining or _presentation.ambient_population <= 0:
		return
	_started = true
	_schedule_entry()
	set_process(true)


func finish_shift() -> void:
	_draining = true
	if _moving and _leg == Leg.WAIT_ENTRY:
		_remove_extra(_moving)
		_moving = null


func has_people() -> bool:
	return not _extras.is_empty()


func _process(delta: float) -> void:
	var paused: bool = _presentation._ambient_is_paused(_draining)
	if not paused:
		_entry_left -= delta
		for extra in _extras:
			if extra != _moving:
				extra.dwell_left -= delta
	if _moving:
		_advance_route(paused)
	elif not paused:
		_choose_next_movement()


func _choose_next_movement() -> void:
	if _draining and _extras.is_empty():
		set_process(false)
		return
	for extra in _extras:
		if _draining or extra.dwell_left <= 0.0:
			_moving = extra
			_leg = Leg.TO_REAR
			extra.movement.follow_route([_approaches[extra.spot], _west_turn])
			return
	if not _draining and _entry_left <= 0.0 and not _presentation.waiting_line.is_admitting():
		if _extras.size() < mini(_presentation.ambient_population, _interests.size()):
			_add_extra()


func _advance_route(paused: bool) -> void:
	var ground := _moving.ground
	var walker := _moving.movement
	match _leg:
		Leg.WAIT_ENTRY:
			if not paused and not _presentation.waiting_line.is_admitting() \
					and _left.state == Door.State.CLOSED and _left.begin_passage(ground):
				ground.show()
				_leg = Leg.OPENING_ENTRY
		Leg.OPENING_ENTRY:
			if _left.state == Door.State.OPEN:
				_leg = Leg.TO_INTEREST
				walker.follow_route([
					_entrance, _entrance_clear, _west_turn,
					_approaches[_moving.spot], _interests[_moving.spot],
				])
		Leg.TO_INTEREST:
			if _left.has_cleared_passage(ground.global_position):
				_left.end_passage(ground)
			if not walker.is_processing():
				_moving.dwell_left = _rng.randf_range(5.0, 8.0)
				_moving = null
		Leg.TO_REAR:
			if not walker.is_processing():
				_leg = Leg.WAIT_REAR
		Leg.WAIT_REAR:
			if not paused and _presentation.begin_rear_passage(ground):
				_leg = Leg.ACROSS_REAR
				walker.follow_route([_rear_turn, _exit_wait])
		Leg.ACROSS_REAR:
			if not walker.is_processing():
				_presentation.end_rear_passage(ground)
				_leg = Leg.WAIT_EXIT
		Leg.WAIT_EXIT:
			if paused or _presentation._service_needs_exit():
				_right.end_passage(ground)
			elif _right.begin_passage(ground) and _right.state == Door.State.OPEN:
				_leg = Leg.EXIT
				walker.follow_route([_exit, _right.spawn_point])
		Leg.EXIT:
			if not walker.is_processing():
				_right.close_behind(ground)
				_leg = Leg.CLOSING_EXIT
		Leg.CLOSING_EXIT:
			if _right.state == Door.State.CLOSED:
				_remove_extra(_moving)
				_moving = null


func _schedule_entry() -> void:
	var earliest := maxf(0.1, _presentation.ambient_entry_min_seconds)
	var latest := maxf(earliest, _presentation.ambient_entry_max_seconds)
	_entry_left = _rng.randf_range(earliest, latest)


func _add_extra() -> void:
	_schedule_entry()
	var ground := Node3D.new()
	ground.name = "AmbientNPC"
	ground.hide()
	for part in ["TestVisitor", "ContactShadow"]:
		ground.add_child(_template.get_node(part).duplicate())
	_room.add_child(ground, true)
	ground.global_position = _left.spawn_point.global_position
	var sprite := ground.get_node("TestVisitor") as Paper
	var data := COMMON_NPCS[_rng.randi_range(0, COMMON_NPCS.size() - 1)]
	if not sprite.apply_visit_texture(data.sprites[_rng.randi_range(0, data.sprites.size() - 1)]):
		ground.queue_free()
		return

	var walker := Movement.new()
	walker.visitor = ground
	walker.floor_reference = _presentation.service_point
	walker.movement_speed = _presentation.movement.movement_speed
	ground.add_child(walker)
	var facing := Orientation.new()
	facing.sprite = sprite
	facing.movement = walker
	facing.service_point = _presentation.service_point
	facing.camera = _presentation.orientation.camera
	facing.orientation_mode = _presentation.orientation.orientation_mode
	facing.allow_mode_key = false
	ground.add_child(facing)
	facing.face_when_idle(null)

	var free_spots: Array[int] = []
	for i in _interests.size():
		free_spots.append(i)
	for extra in _extras:
		free_spots.erase(extra.spot)
	var extra := Extra.new()
	extra.ground = ground
	extra.movement = walker
	extra.spot = free_spots[_rng.randi_range(0, free_spots.size() - 1)]
	_extras.append(extra)
	_moving = extra
	_leg = Leg.WAIT_ENTRY


func _remove_extra(extra: Extra) -> void:
	var ground := extra.ground
	if is_instance_valid(ground):
		ground.hide()
		extra.movement.stop()
		if is_instance_valid(_left):
			_left.end_passage(ground)
		if is_instance_valid(_right):
			_right.end_passage(ground)
		if is_instance_valid(_presentation):
			_presentation.end_rear_passage(ground)
		ground.queue_free()
	_extras.erase(extra)


func cancel() -> void:
	set_process(false)
	while not _extras.is_empty():
		_remove_extra(_extras.back())
	_moving = null
	_started = false
	_draining = false


func _exit_tree() -> void:
	cancel()
