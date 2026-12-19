extends Node3D

enum State { CLOSED, OPENING, OPEN, CLOSING }

const SOUND_TAIL := 0.25

@export_range(0.1, 5.0, 0.05, "or_greater") var slide_distance: float = 1.2
@export_range(0.1, 10.0, 0.1, "or_greater") var animation_speed: float = 2.4
# Conservative clearance for the billboard sprite and contact shadow, in door-local units.
@export_range(0.1, 3.0, 0.1, "or_greater") var passage_clearance: float = 1.5

var state: State = State.CLOSED
var _passenger: Node3D
var _closing_behind_passenger := false
var _openness: float = 0.0
var _tween: Tween
var _closed_positions: Array[Vector3] = []
## Som das folhas em movimento (D06); termina SOUND_TAIL s depois do fim da animação.
var _sound: AudioStreamPlayer3D

@onready var spawn_point: Marker3D = $SpawnPoint
@onready var entry_hidden := get_node_or_null("EntryHidden") as Marker3D
@onready var exit_hidden := get_node_or_null("ExitHidden") as Marker3D
@onready var _leaves: Array[Node3D] = [
	$DoorAssembly/LeftPanel, $DoorAssembly/LeftPanelRail,
	$DoorAssembly/RightPanel, $DoorAssembly/RightPanelRail,
]


func _ready() -> void:
	for leaf in _leaves:
		_closed_positions.append(leaf.position)
	reset_closed()
	if entry_hidden or exit_hidden:
		$DoorAssembly/VestibuleBack.hide()


func arrival_point() -> Marker3D:
	return entry_hidden if entry_hidden else spawn_point


func arrival_route(waypoints: Array[Marker3D]) -> Array[Marker3D]:
	var route: Array[Marker3D] = []
	if entry_hidden:
		route.append($EntryTurn)
		route.append(spawn_point)
	route.append_array(waypoints)
	return route


func departure_point() -> Marker3D:
	return exit_hidden if exit_hidden else arrival_point()


func departure_route(entrance: Marker3D) -> Array[Marker3D]:
	var route: Array[Marker3D] = [entrance, spawn_point]
	if exit_hidden:
		route.append($ExitTurn)
		route.append($ExitBend)
		route.append(exit_hidden)
	elif entry_hidden:
		route.append($EntryTurn)
		route.append(entry_hidden)
	return route


func has_cleared_exit(world_position: Vector3) -> bool:
	return to_local(world_position).z <= _closed_positions[0].z - passage_clearance


## Keep the passage reserved while the actor walks beyond the panels.
func update_departure(passenger: Node3D, reached_end: bool) -> bool:
	if (has_cleared_exit(passenger.global_position) if exit_hidden else reached_end):
		close_behind(passenger)
	return reached_end and state == State.CLOSED and _passenger == passenger


func open() -> void:
	if _closing_behind_passenger or state == State.OPEN or state == State.OPENING:
		return
	_animate_to(1.0, State.OPENING, State.OPEN)


func close() -> void:
	if has_passage() or state == State.CLOSED or state == State.CLOSING:
		return
	_animate_to(0.0, State.CLOSING, State.CLOSED)


func has_passage() -> bool:
	return is_instance_valid(_passenger)


func begin_passage(passenger: Node3D, open_panels: bool = true) -> bool:
	if has_passage() and _passenger != passenger:
		return false
	_passenger = passenger
	if open_panels:
		open()
	return true


func end_passage(passenger: Node3D) -> void:
	if _passenger == passenger:
		_passenger = null
		_closing_behind_passenger = false
		if is_inside_tree():
			close()


## Close the panels without giving the next passenger access to the exit route.
func close_behind(passenger: Node3D) -> void:
	if has_passage() and _passenger == passenger and state == State.OPEN:
		_closing_behind_passenger = true
		_animate_to(0.0, State.CLOSING, State.CLOSED)


func reset_closed() -> void:
	_passenger = null
	_closing_behind_passenger = false
	_cancel_tween()
	_set_openness(0.0)
	state = State.CLOSED


func has_cleared_passage(world_position: Vector3) -> bool:
	# Reception interior is local +Z. No timer depends on the visitor's walking speed.
	return to_local(world_position).z >= _closed_positions[0].z + passage_clearance


func _animate_to(target: float, moving_state: State, final_state: State) -> void:
	_cancel_tween()
	state = moving_state
	var duration := absf(target - _openness) * slide_distance / maxf(animation_speed, 0.1)
	_tween = create_tween()
	_tween.tween_method(_set_openness, _openness, target, duration)
	_tween.tween_callback(func() -> void: state = final_state)
	# D06: portas de vidro, 3D na porta, do início ao fim do movimento das folhas.
	_play_glass(&"D06_VIDRO_ABRIR" if moving_state == State.OPENING else &"D06_VIDRO_FECHAR", duration)


func _play_glass(id: StringName, duration: float) -> void:
	var audio := get_node_or_null(^"/root/Audio")
	if audio == null:
		return
	if is_instance_valid(_sound):
		audio.stop_sfx(_sound)
	_sound = null
	if duration <= 0.0:
		return
	_sound = audio.play_id_at(id, self)
	if _sound:
		_tween.tween_callback(audio.stop_sfx.bind(_sound, SOUND_TAIL))


func _set_openness(value: float) -> void:
	_openness = value
	for index in _leaves.size():
		var direction := -1.0 if index < 2 else 1.0
		_leaves[index].position = _closed_positions[index] + Vector3.RIGHT * direction * slide_distance * value


func _cancel_tween() -> void:
	if _tween != null:
		_tween.kill()
		_tween = null
	var audio := get_node_or_null(^"/root/Audio") if is_inside_tree() else null
	if audio and is_instance_valid(_sound):
		audio.stop_sfx(_sound)
	_sound = null
