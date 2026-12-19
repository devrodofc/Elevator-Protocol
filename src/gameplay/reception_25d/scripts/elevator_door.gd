extends Node3D

enum State { CLOSED, OPENING, OPEN, CLOSING }

## Som (Sprint 45.2): B01/B02 acompanham a animação das portas (cortados DOOR_TAIL s depois do fim);
## B03 motor em loop enquanto a cabine viaja; depois de andar, MOTOR_IDLE s sem mudar de andar é a
## parada num andar (motor para e soa B06, o tranco). B05 a cada andar do indicador em viagem.
## end_travel com o motor ligado também soa B06; cancel_operation (soltar, reiniciar) só o para.
const DOOR_TAIL := 0.3
const MOTOR_IDLE := 0.7

@export_range(0.05, 5.0, 0.05, "or_greater", "suffix:s") var opening_duration: float = 0.6
@export_range(0.05, 5.0, 0.05, "or_greater", "suffix:s") var closing_duration: float = 0.6
@export_range(0.1, 3.0, 0.05, "or_greater") var slide_distance: float = 1.1
# Door-local distance behind the leaf plane, including the sprite/shadow footprint.
@export_range(0.1, 3.0, 0.05, "or_greater") var passage_clearance: float = 1.0

var state: State = State.CLOSED
var floor: int = 0:
	set(value):
		if value != floor and moving:
			_floor_step()
		floor = value
var moving: bool = false
var occupants: Array[String]:
	get: return _occupants.duplicate()
var _operation: int = 0
var _serial: int = 0
var _manifest: Array[String] = []
var _occupants: Array[String] = []
var _crossing: String = ""
var _openness: float = 0.0
var _tween: Tween
var _closed_positions: Array[Vector3] = []
var _door_sound: AudioStreamPlayer3D
var _motor_idle: float = 0.0
## A cabine já mudou de andar nesta viagem (sem isso, esperar não é parada).
var _stepped: bool = false

@onready var entry_point: Marker3D = $EntryPoint
@onready var cabin_stop_point: Marker3D = $CabinStopPoint
@onready var cabin_facing_target: Node3D = $DoorAssembly/RecessBack
@onready var _leaves: Array[Node3D] = [$DoorAssembly/LeftPanel, $DoorAssembly/RightPanel]


func _ready() -> void:
	for leaf in _leaves:
		_closed_positions.append(leaf.position)
	reset_closed()
	set_process(false)


func open() -> void:
	if floor == 0 and not moving and state != State.OPEN and state != State.OPENING:
		_animate_to(1.0, State.OPENING, State.OPEN, opening_duration)


func close() -> void:
	if _crossing.is_empty() and state != State.CLOSED and state != State.CLOSING:
		_animate_to(0.0, State.CLOSING, State.CLOSED, closing_duration)


func reset_closed() -> void:
	_cancel_tween()
	_set_openness(0.0)
	state = State.CLOSED


func is_available(at_lobby: bool = true) -> bool:
	return _operation == 0 and state == State.CLOSED and (not at_lobby or floor == 0)


## A reservation covers a single boarding, an explicitly shared group or an empty repositioning.
func reserve(passengers: Array[String], at_lobby: bool = true, aboard: bool = false) -> int:
	if not is_available(at_lobby):
		return 0
	var unique: Array[String] = []
	for passenger in passengers:
		if passenger.is_empty() or passenger in unique:
			return 0
		unique.append(passenger)
	_serial += 1
	_operation = _serial
	_manifest = unique
	if aboard:
		_occupants.assign(unique)
	return _operation


func owns(operation: int) -> bool:
	return operation != 0 and _operation == operation


func has_passenger(operation: int, passenger: String) -> bool:
	return owns(operation) and passenger in _manifest


func begin_passage(operation: int, passenger: String) -> bool:
	if not has_passenger(operation, passenger) or moving or floor != 0 or not _crossing.is_empty():
		return false
	_crossing = passenger
	return true


func board(operation: int, passenger: String) -> bool:
	if not has_passenger(operation, passenger) or moving or floor != 0 or passenger in _occupants:
		return false
	_occupants.append(passenger)
	if _crossing == passenger:
		_crossing = ""
	return true


func disembark(operation: int, passenger: String) -> void:
	if owns(operation):
		_manifest.erase(passenger)
		_occupants.erase(passenger)
		if _crossing == passenger:
			_crossing = ""


func all_aboard(operation: int) -> bool:
	return owns(operation) and _manifest.size() == _occupants.size()


func begin_travel(operation: int, empty_call: bool = false) -> bool:
	if not owns(operation) or moving or state != State.CLOSED or not _crossing.is_empty():
		return false
	if not all_aboard(operation) and not (empty_call and _occupants.is_empty()):
		return false
	moving = true
	_motor_idle = 0.0
	_stepped = false
	_motor(true)
	set_process(true)
	return true


func end_travel(operation: int) -> void:
	if owns(operation):
		if moving and motor_playing():
			_play(&"B06")
		_motor(false)
		moving = false


func release(operation: int) -> void:
	if owns(operation):
		cancel_operation()


func cancel_operation() -> void:
	_operation = 0
	_motor(false)
	moving = false
	_crossing = ""
	_manifest.clear()
	_occupants.clear()
	reset_closed()


func has_cleared_passage(world_position: Vector3) -> bool:
	# Visitors enter along local -Z, regardless of the elevator's world rotation.
	return to_local(world_position).z <= _closed_positions[0].z - passage_clearance


func has_exited_passage(world_position: Vector3) -> bool:
	# Someone leaving the cabin is clear once beyond the same clearance on the room side (local +Z).
	return to_local(world_position).z >= _closed_positions[0].z + passage_clearance


func _animate_to(target: float, moving_state: State, final_state: State, duration: float) -> void:
	_cancel_tween()
	state = moving_state
	var seconds := maxf(duration, 0.05) * absf(target - _openness)
	_tween = create_tween()
	_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_method(_set_openness, _openness, target, seconds)
	_tween.tween_callback(func() -> void: state = final_state)
	_door_sound = _play(&"B01" if moving_state == State.OPENING else &"B02")
	var audio := _audio()
	if _door_sound and audio:
		_tween.tween_callback(audio.stop_sfx.bind(_door_sound, DOOR_TAIL))


func _set_openness(value: float) -> void:
	_openness = value
	for index in _leaves.size():
		var direction := -1.0 if index == 0 else 1.0
		_leaves[index].position = _closed_positions[index] + Vector3.RIGHT * direction * slide_distance * value


func _cancel_tween() -> void:
	if _tween != null:
		_tween.kill()
		_tween = null
	var audio := _audio()
	if audio and is_instance_valid(_door_sound):
		audio.stop_sfx(_door_sound)
	_door_sound = null


func _process(delta: float) -> void:
	if not moving:
		set_process(false)
		return
	_motor_idle += delta
	if _stepped and _motor_idle >= MOTOR_IDLE and motor_playing():
		_motor(false)
		_play(&"B06")


## Indicador mudou de andar com a cabine em viagem: bipe e motor (de novo, se tinha parado).
func _floor_step() -> void:
	_motor_idle = 0.0
	_stepped = true
	_play(&"B05")
	_motor(true)


func _motor(on: bool) -> void:
	var audio := _audio()
	if audio == null:
		return
	if on:
		audio.start_sfx_loop(_motor_key(), &"B03", self, 0.0, 0.25, true)
	else:
		audio.stop_sfx_loop(_motor_key(), 0.35)


func motor_playing() -> bool:
	var audio := _audio()
	return audio != null and audio.is_sfx_loop_playing(_motor_key())


func _motor_key() -> StringName:
	return StringName("elevator_motor_%d" % get_instance_id())


func _play(id: StringName) -> AudioStreamPlayer3D:
	var audio := _audio()
	if audio == null or not is_inside_tree():
		return null
	return audio.play_id_at(id, self)


func _audio() -> Node:
	return get_node_or_null(^"/root/Audio") if is_inside_tree() else null
