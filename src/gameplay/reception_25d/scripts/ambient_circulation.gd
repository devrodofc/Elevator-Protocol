extends Node
## Background circulation off the west aisle and beyond the right exit crossing.

enum Leg {
	WAIT_ENTRY, OPENING_ENTRY, CLEARING_ENTRY, WAIT_EAST, CROSSING_EAST, TO_INTEREST,
	SITTING, STANDING, TO_REAR, WAIT_REAR, ACROSS_REAR,
	WAIT_EXIT, OPENING_EXIT, EXIT, CLOSING_EXIT,
}
enum Phase { INACTIVE, OPENING, MIDDLE, WIND_DOWN, CLOSING }

const Movement = preload("res://src/gameplay/reception_25d/scripts/visitor_movement.gd")
const VisitorOrientation = preload(
	"res://src/gameplay/reception_25d/scripts/visitor_orientation.gd"
)
const Door = preload("res://src/gameplay/reception_25d/scripts/automatic_door.gd")
const Paper = preload("res://src/gameplay/reception_25d/scripts/test_sprite.gd")
const SEATED_HEIGHT_SCALE := 0.65
const COMMON_NPCS: Array[VisitorData] = [
	preload("res://src/npcs/resources/Day1/common_npc_female1.tres"),
	preload("res://src/npcs/resources/Day1/common_npc_male1.tres"),
]

class Spot:
	var approach: Marker3D
	var point: Marker3D
	var seat: Marker3D
	var group: Marker3D
	var turn: Marker3D

class Extra:
	var ground: Node3D
	var movement: Movement
	var facing: VisitorOrientation
	var standing_sprite_y: float
	# Reserved on admission and held until the actor clears the approach.
	var spot: int
	var dwell_left: float
	var seat_blend := 0.0
	var talking := false

var _room: Node3D
var _presentation: Node2D
var _template: Node3D
var _left: Door
var _right: Door
var _entrance: Marker3D
var _exit_entrance: Marker3D
var _entrance_clear: Marker3D
var _west_turn: Marker3D
var _east_turn: Marker3D
var _rear_turn: Marker3D
var _exit_wait: Marker3D
var _leaving_from_east := false
var _spots: Array[Spot] = []
var _rng := RandomNumberGenerator.new()
var _extras: Array[Extra] = []
# Serialize extras on shared routes. Reserved seats and groups are outside those routes.
var _moving: Extra
var _leg: Leg
var _entry_left: float
var _phase := Phase.INACTIVE
var _population_limit := 0
var _entry_min: float
var _entry_max: float
var _started := false
var _draining := false
var _opening_filled := false
var _paper_radius: float
var _hall_bounds: Rect2
var _group_sizes: Dictionary[Marker3D, int] = {}


func setup(presentation: Node2D) -> void:
	_presentation = presentation
	_template = presentation.actor
	_room = _template.get_parent()
	_left = presentation._door
	_right = presentation._exit_door
	_entrance = presentation._entrance
	_exit_entrance = presentation._exit_entrance
	var routes := _room.get_node("VisitorPositions/AmbientRoutes")
	_entrance_clear = routes.get_node("EntranceClear")
	_west_turn = routes.get_node("WestTurn")
	_east_turn = routes.get_node("EastTurn")
	_rear_turn = routes.get_node("RearTurn")
	_exit_wait = routes.get_node("ExitWait")
	var seats := _room.get_node("WaitingArea/SittingPositions")
	for i in range(1, 5):
		var spot := Spot.new()
		spot.approach = routes.get_node("Approach%02d" % i)
		spot.point = routes.get_node("Interest%02d" % i)
		spot.seat = seats.get_node("SittingPoint%02d" % i)
		_spots.append(spot)
	for name in ["FrontGroup", "RightGroup"]:
		var group := routes.get_node(name) as Marker3D
		for point: Marker3D in group.get_children():
			var spot := Spot.new()
			spot.group = group
			spot.point = point
			spot.approach = point.get_node("Approach")
			spot.turn = point.get_node_or_null("Turn")
			_spots.append(spot)
	var walk := Spot.new()
	walk.point = routes.get_node("WalkPoint")
	walk.approach = routes.get_node("WalkApproach")
	_spots.append(walk)
	var width := 0.0
	var template_sprite := _template.get_node("TestVisitor") as Paper
	for data in COMMON_NPCS:
		for texture: Texture2D in data.sprites:
			width = maxf(width, _paper_half_width(texture))
			for animation in template_sprite.paper_animations:
				if animation and animation.base_texture == texture:
					for frame in [animation.front_idle, animation.front_walk_01, animation.front_walk_02,
							animation.back_idle, animation.back_walk_01, animation.back_walk_02]:
						width = maxf(width, _paper_half_width(frame))
	_paper_radius = width * template_sprite.pixel_size * template_sprite.global_basis.x.length()
	var left := _wall_bounds("LeftWall")
	var right := _wall_bounds("RightWall")
	var back := _wall_bounds("BackWall")
	var front := _wall_bounds("FrontWall")
	var corner := Vector2(left.end.x, back.end.z)
	_hall_bounds = Rect2(corner, Vector2(right.position.x, front.position.z) - corner)
	_rng.randomize()
	set_process(false)


func _paper_half_width(texture: Texture2D) -> float:
	if not texture:
		return 0.0
	var image := texture.get_image()
	if not image:
		return 0.0
	var ink := image.get_used_rect()
	var center := image.get_width() * 0.5
	return maxf(center - ink.position.x, ink.end.x - center)


func _wall_bounds(wall_name: String) -> AABB:
	var wall := _room.get_node("Structure/" + wall_name) as MeshInstance3D
	return _room.global_transform.affine_inverse() * wall.global_transform * wall.get_aabb()


func _spot_has_clearance(spot: Spot) -> bool:
	var destination := spot.point.global_position
	if spot.seat:
		destination = spot.seat.global_position + spot.seat.global_basis.z * 0.1
	var local := _room.to_local(destination)
	var inset: float = _paper_radius + _presentation.ambient_wall_margin
	if not _hall_bounds.grow(-inset).has_point(Vector2(local.x, local.z)):
		return false
	var separation: float = 2.0 * _paper_radius + _presentation.ambient_actor_margin
	for extra in _extras:
		var delta := extra.ground.global_position - destination
		if Vector2(delta.x, delta.z).length() < separation:
			return false
	return true


func start() -> void:
	if _started or _draining:
		return
	_started = true
	set_process(true)


func finish_shift() -> void:
	_draining = true
	_phase = Phase.CLOSING
	_population_limit = 0
	_cancel_pending_entry()


func has_people() -> bool:
	return not _extras.is_empty()


func _process(delta: float) -> void:
	if not _draining:
		_update_phase()
	var paused: bool = _presentation._ambient_is_paused(_draining)
	if not paused:
		_entry_left -= delta
		for extra in _extras:
			if extra != _moving:
				if _phase != Phase.OPENING or _opening_filled:
					extra.dwell_left -= delta
				if extra.talking:
					extra.facing.idle_yaw_offset = (
						deg_to_rad(8.0) * sin(extra.dwell_left * 2.0 + extra.spot * PI)
					)
	if _moving:
		_advance_route(delta, paused)
	elif not paused:
		_choose_next_movement()


func _update_phase() -> void:
	var total: int = _presentation._day_total
	var served: int = _presentation.session.served_count
	if served >= total - 1:
		finish_shift()
		return
	var completed_percent := 100.0 * served / total
	var middle: int = _presentation.ambient_middle_start_percent
	var wind_down := maxi(middle, _presentation.ambient_wind_down_start_percent)
	var phase := Phase.OPENING
	if completed_percent >= wind_down:
		phase = Phase.WIND_DOWN
	elif completed_percent >= middle:
		phase = Phase.MIDDLE
	if _phase == phase:
		return
	_phase = phase
	match _phase:
		Phase.OPENING:
			var maximum: int = _presentation.ambient_population
			var minimum := mini(maximum, _presentation.ambient_opening_min_population)
			_population_limit = _rng.randi_range(minimum, maximum)
			_entry_min = _presentation.ambient_entry_min_seconds
			_entry_max = _presentation.ambient_entry_max_seconds
		Phase.MIDDLE:
			_population_limit = _presentation.ambient_middle_population
			_entry_min = _presentation.ambient_middle_entry_min_seconds
			_entry_max = _presentation.ambient_middle_entry_max_seconds
		Phase.WIND_DOWN:
			_population_limit = _presentation.ambient_wind_down_population
			_entry_min = _presentation.ambient_wind_down_entry_min_seconds
			_entry_max = _presentation.ambient_wind_down_entry_max_seconds
	# An actor already entering keeps its route; a hidden reservation uses the new pace.
	_cancel_pending_entry()
	_schedule_entry()


func _cancel_pending_entry() -> void:
	if _moving and _leg == Leg.WAIT_ENTRY:
		_remove_extra(_moving)
		_moving = null


func _choose_next_movement() -> void:
	if _draining and _extras.is_empty():
		set_process(false)
		return
	for extra in _extras:
		if _draining or extra.dwell_left <= 0.0:
			_moving = extra
			if extra.seat_blend > 0.0:
				_leg = Leg.STANDING
			else:
				_leave_spot()
			return
	if not _draining and _entry_left <= 0.0 and not _presentation.waiting_line.is_admitting():
		if _extras.size() < _population_limit:
			var spot := _available_spot()
			if spot >= 0:
				_add_extra(spot)


## Dev admission bypasses the spawn timer, while using the normal route and reservations.
## Returns the admitted texture, or null if an immediate entry is unavailable.
func force_entry(texture: Texture2D = null) -> Texture2D:
	if not _started or _draining or _moving or get_tree().paused \
			or _presentation._ambient_is_paused(false) or not _entry_is_clear() \
			or is_instance_valid(_presentation._rear_passenger):
		return null
	_update_phase()
	if _draining:
		return null
	var spot := _available_spot()
	if spot < 0:
		return null
	var admitted := _add_extra(spot, texture)
	if admitted:
		_advance_route(0.0, false)
	return admitted


func _entry_is_clear() -> bool:
	return not _presentation.waiting_line.is_admitting() \
		and _left.state == Door.State.CLOSED and not _left.has_passage()


func _advance_route(delta: float, paused: bool) -> void:
	var ground := _moving.ground
	var walker := _moving.movement
	match _leg:
		Leg.WAIT_ENTRY:
			if not paused and _entry_is_clear() and _presentation.begin_rear_passage(ground):
				if _left.begin_passage(ground):
					ground.show()
					_leg = Leg.OPENING_ENTRY
				else:
					_presentation.end_rear_passage(ground)
		Leg.OPENING_ENTRY:
			if _left.state == Door.State.OPEN:
				_leg = Leg.CLEARING_ENTRY
				walker.follow_route(_left.arrival_route([_entrance, _entrance_clear, _west_turn]))
		Leg.CLEARING_ENTRY:
			if _left.has_cleared_passage(ground.global_position):
				_left.end_passage(ground)
			if not walker.is_processing():
				_left.end_passage(ground)
				_presentation.end_rear_passage(ground)
				if _is_east(_spots[_moving.spot]):
					_leg = Leg.WAIT_EAST
				else:
					_walk_to_interest()
		Leg.WAIT_EAST:
			if not paused and _reserve_crossing(ground):
				_leg = Leg.CROSSING_EAST
				walker.follow_route([_rear_turn, _exit_wait, _east_turn])
		Leg.CROSSING_EAST:
			if not walker.is_processing():
				_right.end_passage(ground)
				_presentation.end_rear_passage(ground)
				_walk_to_interest()
		Leg.TO_INTEREST:
			if not walker.is_processing():
				_presentation.end_corridor_passage(ground)
				if paused:
					return
				var spot := _spots[_moving.spot]
				_moving.facing.face_when_idle(spot.approach)
				if spot.seat and not _draining:
					_leg = Leg.SITTING
				else:
					_begin_dwell()
		Leg.SITTING:
			if _draining:
				_leg = Leg.STANDING
			elif not paused and _move_seat_pose(delta, 1.0):
				_begin_dwell()
		Leg.STANDING:
			if not paused and _move_seat_pose(delta, 0.0):
				_leave_spot()
		Leg.TO_REAR:
			if not walker.is_processing():
				_moving.spot = -1
				_leg = Leg.WAIT_EXIT
		Leg.WAIT_EXIT:
			if not paused and _reserve_crossing(ground, _leaving_from_east):
				_right.open()
				_leg = Leg.OPENING_EXIT
		Leg.OPENING_EXIT:
			if _right.state == Door.State.OPEN:
				if _leaving_from_east:
					var route := _route_to_spot(_spots[_moving.spot])
					route.pop_back()
					route.reverse()
					route.append(_east_turn)
					route.append_array(_right.departure_route(_exit_entrance))
					_leg = Leg.EXIT
					walker.follow_route(route)
				else:
					_leg = Leg.ACROSS_REAR
					walker.follow_route([_rear_turn, _exit_wait])
		Leg.ACROSS_REAR:
			if not walker.is_processing():
				_presentation.end_rear_passage(ground)
				_leg = Leg.EXIT
				walker.follow_route(_right.departure_route(_exit_wait))
		Leg.EXIT:
			_right.update_departure(ground, not walker.is_processing())
			if not walker.is_processing():
				_leg = Leg.CLOSING_EXIT
		Leg.CLOSING_EXIT:
			if _right.update_departure(ground, true):
				_remove_extra(_moving)
				_moving = null


func _reserve_crossing(ground: Node3D, needs_corridor := true) -> bool:
	# The east crossing uses the same floor space as the right-door approach.
	if _presentation._service_needs_exit() or _right.has_passage():
		return false
	if not _presentation.begin_rear_passage(ground):
		return false
	if needs_corridor and not _presentation.begin_corridor_passage(ground):
		_presentation.end_rear_passage(ground)
		return false
	if not _right.begin_passage(ground, false):
		_presentation.end_corridor_passage(ground)
		_presentation.end_rear_passage(ground)
		return false
	return true


func _walk_to_interest() -> void:
	_leg = Leg.TO_INTEREST
	_moving.movement.follow_route(_route_to_spot(_spots[_moving.spot]))


func _move_seat_pose(delta: float, target: float) -> bool:
	var extra := _moving
	var spot := _spots[extra.spot]
	var duration := maxf(0.1, _presentation.ambient_seat_transition_seconds)
	extra.seat_blend = move_toward(extra.seat_blend, target, delta / duration)
	var weight := smoothstep(0.0, 1.0, extra.seat_blend)
	var seated := spot.seat.global_position + spot.seat.global_basis.z * 0.1
	var floor_position := spot.point.global_position.lerp(seated, weight)
	floor_position.y = extra.ground.global_position.y
	extra.ground.global_position = floor_position
	# Keep the standing art grounded while lowering the silhouette into the chair.
	var height_scale := lerpf(1.0, SEATED_HEIGHT_SCALE, weight)
	extra.facing.paper_height_scale = height_scale
	extra.facing.sprite.position.y = extra.standing_sprite_y * height_scale
	return extra.seat_blend == target


func _begin_dwell() -> void:
	var extra := _moving
	_moving = null
	var earliest := maxf(0.1, _presentation.ambient_dwell_min_seconds)
	var latest := maxf(earliest, _presentation.ambient_dwell_max_seconds)
	extra.dwell_left = _rng.randf_range(earliest, latest)
	if _phase == Phase.OPENING and _extras.size() >= _population_limit:
		_opening_filled = true
	var group := _spots[extra.spot].group
	if group and _population_limit >= 2:
		var members := _group_members(group)
		if members.size() >= 2:
			for peer in members:
				peer.dwell_left = extra.dwell_left
				var target: Node3D = group
				if members.size() == 2:
					target = members[1 - members.find(peer)].ground
				peer.facing.face_when_idle(target)
				peer.talking = true
		else:
			extra.dwell_left = maxf(extra.dwell_left, _presentation.ambient_group_wait_seconds)
	elif not _spots[extra.spot].seat:
		extra.dwell_left = minf(extra.dwell_left, 3.0)


func _group_members(group: Marker3D) -> Array[Extra]:
	var members: Array[Extra] = []
	for extra in _extras:
		if extra != _moving and extra.spot >= 0 and _spots[extra.spot].group == group:
			members.append(extra)
	return members


func _leave_spot() -> void:
	var spot := _spots[_moving.spot]
	_moving.talking = false
	_moving.facing.idle_yaw_offset = 0.0
	if spot.group:
		var remaining := _group_members(spot.group)
		if remaining.size() == 2:
			remaining[0].facing.face_when_idle(remaining[1].ground)
			remaining[1].facing.face_when_idle(remaining[0].ground)
		elif remaining.size() == 1:
			var peer := remaining[0]
			peer.talking = false
			peer.facing.idle_yaw_offset = 0.0
			peer.facing.face_when_idle(_spots[peer.spot].approach)
	_leaving_from_east = _is_east(spot)
	if _leaving_from_east:
		_leg = Leg.WAIT_EXIT
		return
	_leg = Leg.TO_REAR
	var route := _route_to_spot(spot)
	route.pop_back()
	route.reverse()
	route.append(_west_turn)
	_moving.movement.follow_route(route)


func _route_to_spot(spot: Spot) -> Array[Marker3D]:
	var route: Array[Marker3D] = []
	route.append(spot.approach)
	if spot.turn:
		route.append(spot.turn)
	route.append(spot.point)
	return route


func _available_spot() -> int:
	var chairs: Array[int] = []
	var groups: Array[int] = []
	var building: Array[int] = []
	var walk := -1
	var west := 0
	var east := 0
	var occupied: Array[int] = []
	for extra in _extras:
		if extra.spot < 0:
			continue
		occupied.append(extra.spot)
		if _is_east(_spots[extra.spot]):
			east += 1
		else:
			west += 1
	for i in _spots.size():
		if i in occupied:
			continue
		var spot := _spots[i]
		if not _spot_has_clearance(spot):
			continue
		if spot.seat:
			chairs.append(i)
		elif spot.group:
			var count := _group_members(spot.group).size()
			if count == 0:
				groups.append(i)
			elif count < _group_sizes.get(spot.group, 2):
				building.append(i)
		else:
			walk = i

	if _population_limit >= 2 and not building.is_empty():
		return building[_rng.randi_range(0, building.size() - 1)]
	var seat_chance: float = _presentation.ambient_seat_chance
	var roll := _rng.randf()
	if walk >= 0 and roll < _presentation.ambient_walk_chance:
		return walk
	var start_group := (_extras.size() == 1 or _population_limit == 2) and _population_limit >= 2 \
		and seat_chance < 1.0 and not groups.is_empty()
	if not chairs.is_empty() and not start_group \
			and (roll < seat_chance or (_extras.is_empty() and seat_chance > 0.0)):
		return chairs[_rng.randi_range(0, chairs.size() - 1)]
	if _population_limit >= 2 and not groups.is_empty():
		var preferred := groups.filter(func(i: int) -> bool: return _is_east(_spots[i]) == (east < west))
		if east != west and not preferred.is_empty():
			groups = preferred
		var index := groups[_rng.randi_range(0, groups.size() - 1)]
		var minimum: int = _presentation.ambient_group_min_size
		var maximum := maxi(minimum, _presentation.ambient_group_max_size)
		_group_sizes[_spots[index].group] = _rng.randi_range(minimum, maximum)
		return index
	if not chairs.is_empty():
		return chairs[_rng.randi_range(0, chairs.size() - 1)]
	return walk


func _is_east(spot: Spot) -> bool:
	return _room.to_local(spot.approach.global_position).x > 0.0


func _choose_texture() -> Texture2D:
	var usage: Dictionary[Texture2D, int] = {}
	for data in COMMON_NPCS:
		for texture in data.sprites:
			usage[texture] = 0
	for extra in _extras:
		var texture: Texture2D = extra.facing.sprite.source_texture
		if usage.has(texture):
			usage[texture] += 1
	var least: int = usage.values().min()
	var choices: Array[Texture2D] = []
	for texture in usage:
		if usage[texture] == least:
			choices.append(texture)
	return choices[_rng.randi_range(0, choices.size() - 1)]


func _schedule_entry() -> void:
	var earliest := maxf(0.1, _entry_min)
	var latest := maxf(earliest, _entry_max)
	_entry_left = _rng.randf_range(earliest, latest)


func _add_extra(spot: int, texture: Texture2D = null) -> Texture2D:
	_schedule_entry()
	var ground := Node3D.new()
	ground.name = "AmbientNPC"
	ground.hide()
	for part in ["TestVisitor", "ContactShadow"]:
		ground.add_child(_template.get_node(part).duplicate())
	_room.add_child(ground, true)
	ground.global_position = _left.arrival_point().global_position
	var sprite := ground.get_node("TestVisitor") as Paper
	var appearance := texture if texture else _choose_texture()
	if not sprite.apply_visit_texture(appearance):
		ground.queue_free()
		return null

	var walker := Movement.new()
	walker.visitor = ground
	walker.floor_reference = _presentation.service_point
	walker.movement_speed = _presentation.movement.movement_speed
	ground.add_child(walker)
	var facing := VisitorOrientation.new()
	facing.sprite = sprite
	facing.movement = walker
	facing.service_point = _presentation.service_point
	facing.camera = _presentation.orientation.camera
	facing.orientation_mode = _presentation.orientation.orientation_mode
	facing.allow_mode_key = false
	ground.add_child(facing)
	facing.face_when_idle(null)

	var extra := Extra.new()
	extra.ground = ground
	extra.movement = walker
	extra.facing = facing
	extra.standing_sprite_y = sprite.position.y
	extra.spot = spot
	_extras.append(extra)
	_moving = extra
	_leg = Leg.WAIT_ENTRY
	return appearance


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
			_presentation.end_corridor_passage(ground)
		ground.queue_free()
	_extras.erase(extra)


func cancel() -> void:
	set_process(false)
	while not _extras.is_empty():
		_remove_extra(_extras.back())
	_moving = null
	_started = false
	_draining = false
	_opening_filled = false
	_group_sizes.clear()
	_phase = Phase.INACTIVE
	_population_limit = 0
	_entry_left = 0.0


func _exit_tree() -> void:
	cancel()
