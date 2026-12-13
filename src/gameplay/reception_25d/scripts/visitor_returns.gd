extends Node
## Roteiro v4.1 (G06): a visitor who rode cabin 1 and did not disappear comes back down in cabin 2 (E2) and
## leaves through the right door. The return starts when the NEXT visitor actually boards cabin 1; at the end
## of the day the ones still upstairs come down after the first line of the closing speech (flush).
## Only presentation: no new visit, no counter changes. Whoever disappeared never comes back.

const ActorScript = preload("res://src/gameplay/reception_25d/scripts/marta_actor.gd")
## Outcomes eligible for the existing E2 return.
const SAFE_OUTCOMES: Array[String] = ["arrived", "saved", "saved_basement"]

var presentation: Node2D
var actor: ActorScript
## Resolved occurrences waiting for a return trigger.
var pending: Array[Dictionary] = []
var active_return: Dictionary = {}
var _queue: Array[Dictionary] = []
var _accepted: Dictionary = {}
var _last_boarding: String = ""
var _version: int = 0
var _walking: bool = false


func setup(owner_scene: Node2D, cabin_name: String) -> void:
	presentation = owner_scene
	actor = ActorScript.new()
	actor.name = "ReturningVisitor"
	actor.cabin_name = cabin_name
	add_child(actor)
	actor.setup(presentation)
	actor.ground.name = "ReturningVisitorGround"
	presentation.watch.ride_resolved.connect(_on_ride_resolved)


## A visitor boarded cabin 1 (doors closed with them inside): whoever was safe upstairs comes down now.
func on_boarding(visit_id: String) -> void:
	if visit_id.is_empty() or visit_id == _last_boarding \
			or presentation.watch.active_ride.get("visit_id") != visit_id:
		return
	_last_boarding = visit_id
	_queue.append_array(pending)
	pending.clear()
	_walk()


## End of day: everyone safe upstairs comes down. Waits for the ride still running, then for the walk.
func flush() -> void:
	var version := _version
	var waited := 0.0
	while _still(version) and presentation.watch.riding and waited < 12.0:
		waited += get_process_delta_time()
		await get_tree().process_frame
	if not _still(version):
		return
	_queue.append_array(pending)
	pending.clear()
	_walk()


func is_idle() -> bool:
	return not _walking and _queue.is_empty()


func _on_ride_resolved(result: Dictionary) -> void:
	var visit_id: String = result.get("visit_id", "")
	var outcome: String = result.get("outcome", "")
	if visit_id.is_empty() or _accepted.has(visit_id) or outcome not in SAFE_OUTCOMES:
		return
	if result.get("generation") != presentation.session.generation \
			or result.get("cabin") != presentation.watch.cabin.name:
		return
	var floor_code: Variant = result.get("effective_floor")
	if not floor_code is int:
		return
	var valid_floor: bool = (
		floor_code == 0 if outcome == "saved_basement" else floor_code in range(1, 7)
	)
	if not valid_floor:
		return
	_accepted[visit_id] = true
	pending.append(result)


func _walk() -> void:
	if _walking or _queue.is_empty():
		return
	var version := _version
	_walking = true
	while _still(version) and not _queue.is_empty():
		while _still(version) and not actor.cabin.is_available(false):
			await get_tree().process_frame
		if not _still(version):
			return
		active_return = _queue.pop_front()
		var visit_id: String = active_return["visit_id"]
		actor.ground.set_meta("visit_id", visit_id)
		var keep_open := func() -> bool:
			var stage: int = presentation.stage
			var s = presentation.Stage
			return stage in [s.TO_EXIT, s.EXITING] or not _queue.is_empty()
		var finished := await actor.exit_cabin_through(
			presentation._exit_door, presentation._exit_entrance, active_return["texture"],
			keep_open, visit_id, active_return["effective_floor"],
		)
		if not _still(version):
			return
		active_return = {}
		actor.ground.remove_meta("visit_id")
		if not finished:
			break
	_walking = false


func _still(version: int) -> bool:
	return is_inside_tree() and version == _version


func cancel() -> void:
	_version += 1
	_queue.clear()
	pending.clear()
	active_return = {}
	_accepted.clear()
	_last_boarding = ""
	if is_instance_valid(actor):
		actor.cancel()
		if is_instance_valid(actor.ground):
			actor.ground.remove_meta("visit_id")
	_walking = false
