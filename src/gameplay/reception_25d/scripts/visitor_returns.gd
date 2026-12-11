extends Node
## Roteiro v4.1 (G06): a visitor who rode cabin 1 and did not disappear comes back down in cabin 2 (E2) and
## leaves through the right door. The return starts when the NEXT visitor actually boards cabin 1; at the end
## of the day the ones still upstairs come down after the first line of the closing speech (flush).
## Only presentation: no new visit, no counter changes. Whoever disappeared never comes back.

const ActorScript = preload("res://src/gameplay/reception_25d/scripts/marta_actor.gd")
## Ride outcomes (elevator_watch.gd) that leave the passenger upstairs and safe.
const SAFE_OUTCOMES: Array[String] = ["arrived", "saved", "saved_basement"]

var presentation: Node2D
var actor: ActorScript
## Visitors safe upstairs, waiting for the next boarding (textures, in order).
var pending: Array[Texture2D] = []
## Visitors walking down/out right now or about to.
var _queue: Array[Texture2D] = []
## Texture of the visitor riding cabin 1 now.
var _riding: Texture2D
var _walking: bool = false


func setup(owner_scene: Node2D, cabin_name: String) -> void:
	presentation = owner_scene
	actor = ActorScript.new()
	actor.name = "ReturningVisitor"
	actor.cabin_name = cabin_name
	add_child(actor)
	actor.setup(presentation)
	actor.ground.name = "ReturningVisitorGround"
	presentation.watch.ride_ended.connect(_on_ride_ended)


## A visitor boarded cabin 1 (doors closed with them inside): whoever was safe upstairs comes down now.
func on_boarding(texture: Texture2D) -> void:
	_queue.append_array(pending)
	pending.clear()
	_riding = texture
	_walk()


## End of day: everyone safe upstairs comes down. Waits for the ride still running, then for the walk.
func flush() -> void:
	var waited := 0.0
	while is_inside_tree() and presentation.watch.riding and waited < 12.0:
		waited += get_process_delta_time()
		await get_tree().process_frame
	_queue.append_array(pending)
	pending.clear()
	_walk()


func is_idle() -> bool:
	return not _walking and _queue.is_empty()


func _on_ride_ended(outcome: String, _passenger: String, _floor: int) -> void:
	if _riding != null and outcome in SAFE_OUTCOMES:
		pending.append(_riding)
	_riding = null


func _walk() -> void:
	if _walking or _queue.is_empty():
		return
	_walking = true
	while not _queue.is_empty() and is_inside_tree():
		var texture: Texture2D = _queue.pop_front()
		var keep_open := func() -> bool:
			var stage: int = presentation.stage
			var s = presentation.Stage
			return stage in [s.TO_EXIT, s.EXITING] or not _queue.is_empty()
		if not await actor.exit_cabin_through(presentation._exit_door, presentation._exit_entrance, texture, keep_open):
			break
	_walking = false


func cancel() -> void:
	_queue.clear()
	pending.clear()
	_riding = null
	if is_instance_valid(actor):
		actor.cancel()
	_walking = false
