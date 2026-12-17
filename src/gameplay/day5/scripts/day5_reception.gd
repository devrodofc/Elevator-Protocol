extends Node2D
## Entrada do Dia 5 (roteiro v4.1, D5-00 a D5-02), herdando a recepção 2.5D sem editar a base.
## Recepção vazia, sentada no posto com a câmera fixa: pensamentos → clique no telefone da mesa
## para ligar para Marta (ninguém atende) → a protagonista se levanta → movimento livre em
## primeira pessoa → clique no E3 → fade, descida e chegada ao Subsolo da cena day5.tscn.
## O RoomView é um Sprite2D sem SubViewportContainer: a entrada do jogador é repassada ao
## RoomViewport por push_input.

signal stage_changed(stage: Stage)

enum Stage { INTRO, CALL_READY, CALLING, STANDING, FREE, DESCENDING }

const DAY5_SCENE_PATH := "res://src/gameplay/day5/scenes/day5.tscn"
## Mesa do jogo 3D (balcão, superfície de trabalho, abajur, monitor) e telefone, como no Prólogo.
const Dressing := preload("res://src/gameplay/reception_25d/scripts/desk_dressing.gd")
const Devices := preload("res://src/gameplay/reception_25d/scripts/desk_devices.gd")
const PHONE_SOUND := preload("res://sounds/sfx/telephone/telephone_ring.wav")
const PHONE_VOLUME_DB := -20.0
## Grupos da sala cujas malhas viram colisores (AABB de cada MeshInstance3D visível).
const COLLIDER_ROOTS: Array[NodePath] = [
	^"Structure", ^"ReceptionDesk", ^"WaitingArea", ^"Elevators", ^"Entrances"
]
const MIN_THICKNESS := 0.06
## Folga em volta da caixa de clique do telefone.
const PHONE_HITBOX_MARGIN := 0.05
const SEATED_PITCH_DEG := -14.0
const STANDING_PITCH_DEG := -4.0
## Cabeça (base da câmera) acima dos pés: sentada e em pé.
const SEATED_HEAD := 1.25
const STANDING_HEAD := 1.6
## Atrás da superfície de trabalho (z até 2,65), no espaço da sala.
const SEAT_POSITION := Vector3(0.0, 0.05, 2.95)
## Ao levantar, a cadeira é empurrada para trás e a protagonista recua junto.
const STAND_BACKOFF := 0.3

const INTRO_LINES: Array[String] = [
	"O dia está tão calmo... Pra onde será que foi todo mundo?",
	"Acho que vou ligar para Marta.",
]
const CALL_PROMPT := "Clique no telefone para ligar para Marta."
const CALLING_TEXT := "Ligando para Marta..."
const NO_ANSWER := "Ninguém atendeu. Acho que devo conferir eu mesma."
const MOVE_LABEL := "Mover"
const BOARD_PROMPT := "Clique para entrar no elevador"

@export_range(0.5, 10.0, 0.1, "suffix:s") var thought_time: float = 3.0
@export_range(0.5, 10.0, 0.1, "suffix:s") var call_time: float = 4.0
@export_range(0.3, 5.0, 0.1, "suffix:s") var stand_time: float = 1.4
@export_range(0.1, 3.0, 0.1, "suffix:s") var fade_time: float = 0.6
@export_range(0.0, 10.0, 0.1, "suffix:s") var descent_time: float = 2.5
@export_range(0.5, 4.0, 0.1, "suffix:m") var interact_range: float = 1.8

var stage: Stage = Stage.INTRO
var devices: Node
var phone: StaticBody3D
## Caixa de clique do telefone no espaço da sala (a forma de colisão dele, com folga).
var phone_box: AABB
var colliders: StaticBody3D

var _elapsed: float = 0.0
var _line: int = 0
var _free_start: Vector3
var _moved: bool = false

@onready var room_view: Sprite2D = $RoomView
@onready var room_viewport: SubViewport = $RoomViewport
@onready var room: Node3D = $RoomViewport/Room
@onready var seated_camera: Camera3D = $RoomViewport/Room/ReceptionCamera
@onready var player: CharacterBody3D = $RoomViewport/Room/Player
@onready var e3: Node3D = $RoomViewport/Room/Elevators/Elevator03
@onready var phone_audio: AudioStreamPlayer = $PhoneAudio
@onready var thought: Label = $Day5UI/Thought
@onready var prompt: Label = $Day5UI/Prompt
@onready var tutorial: Control = $Day5UI/Tutorial
@onready var move_label: Label = $Day5UI/Tutorial/MoveLabel
@onready var fade: ColorRect = $Day5UI/Fade


func _ready() -> void:
	# Depois do DeskDevices: o LED do telefone piscando aqui não é sobrescrito no mesmo quadro.
	process_priority = 1
	# day5_player captura o mouse no _ready; sentada, a jogadora clica no telefone.
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	player.position = SEAT_POSITION
	player.head.position.y = SEATED_HEAD
	player.head.rotation_degrees.x = SEATED_PITCH_DEG
	# A câmera do balcão fica exatamente onde está a cabeça sentada: levantar não dá salto.
	seated_camera.global_transform = player.camera.global_transform
	player.interact_pressed.connect(_try_board)
	_furnish_desk()
	colliders = build_colliders()
	phone_audio.stream = PHONE_SOUND
	phone_audio.volume_db = PHONE_VOLUME_DB
	move_label.text = tr(MOVE_LABEL)
	tutorial.hide()
	prompt.hide()
	fade.color.a = 0.0
	_show_thought(INTRO_LINES[0])


## Mesma montagem da mesa do jogo usada no Prólogo (prologue_desk.gd), sem livro nem modal.
func _furnish_desk() -> void:
	var dressing := Dressing.new()
	dressing._dress_counter(room)
	dressing._build_lamp(room)
	dressing._build_monitor(room)
	dressing.free()
	devices = Devices.new()
	devices.name = "DeskDevices"
	add_child(devices)
	devices.build(room)
	phone = devices.phone
	var shape: CollisionShape3D
	for child in phone.get_children():
		if child is CollisionShape3D:
			shape = child
	var size: Vector3 = (shape.shape as BoxShape3D).size
	var local := AABB(-size * 0.5, size)
	phone_box = (room.global_transform.affine_inverse() * shape.global_transform * local).grow(
		PHONE_HITBOX_MARGIN
	)


## Um StaticBody3D com uma caixa por malha visível, no espaço da sala.
func build_colliders() -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Colliders"
	room.add_child(body)
	var to_room: Transform3D = room.global_transform.affine_inverse()
	for path in COLLIDER_ROOTS:
		for node in room.get_node(path).find_children("*", "MeshInstance3D", true, false):
			var mesh_instance := node as MeshInstance3D
			if mesh_instance.mesh == null or not mesh_instance.is_visible_in_tree():
				continue
			var box: AABB = to_room * mesh_instance.global_transform * mesh_instance.get_aabb()
			var shape := BoxShape3D.new()
			shape.size = box.size.max(Vector3.ONE * MIN_THICKNESS)
			var collision := CollisionShape3D.new()
			collision.shape = shape
			collision.position = box.get_center()
			body.add_child(collision)
	return body


func _set_stage(next: Stage) -> void:
	stage = next
	_elapsed = 0.0
	stage_changed.emit(next)


func _show_thought(text: String) -> void:
	thought.text = tr(text)
	thought.visible = not text.is_empty()


func _process(delta: float) -> void:
	_elapsed += delta
	match stage:
		Stage.INTRO:
			if _elapsed >= thought_time:
				_line += 1
				_elapsed = 0.0
				if _line < INTRO_LINES.size():
					_show_thought(INTRO_LINES[_line])
				else:
					_show_thought("")
					prompt.text = tr(CALL_PROMPT)
					prompt.show()
					_set_stage(Stage.CALL_READY)
		Stage.CALL_READY:
			# O telefone pisca para indicar a ação (D5-00).
			devices._led.visible = fmod(_elapsed, 0.8) < 0.4
		Stage.CALLING:
			if _elapsed >= call_time + thought_time:
				_show_thought("")
				start_standing()
			elif _elapsed >= call_time and devices.off_hook:
				devices.set_off_hook(false)
				phone_audio.stop()
				_show_thought(NO_ANSWER)
		Stage.STANDING:
			_update_standing()
		Stage.FREE:
			if not _moved and player.global_position.distance_to(_free_start) > 0.05:
				_moved = true
				tutorial.hide()
			prompt.visible = can_board()
			if prompt.visible:
				prompt.text = tr(BOARD_PROMPT)
		Stage.DESCENDING:
			fade.color.a = minf(_elapsed / fade_time, 1.0)
			if _elapsed >= fade_time + descent_time:
				_enter_subsolo()


func _unhandled_input(event: InputEvent) -> void:
	var to_view: Transform2D = room_view.get_global_transform_with_canvas().affine_inverse()
	var motion := event as InputEventMouseMotion
	if motion and stage == Stage.CALL_READY:
		phone.set_hover(phone_at(to_view * motion.position))
	var click := event as InputEventMouseButton
	if click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		if stage == Stage.CALL_READY:
			click_at(to_view * click.position)
			return
		if stage == Stage.FREE:
			_try_board()
	if stage == Stage.FREE:
		room_viewport.push_input(event)


## Clique num ponto do RoomView (pixels do viewport 640x360). Liga se acertar o telefone.
func click_at(view_point: Vector2) -> bool:
	if stage != Stage.CALL_READY or not phone_at(view_point):
		return false
	phone.set_hover(false)
	devices._led.visible = false
	devices.set_off_hook(true)
	phone_audio.play()
	prompt.hide()
	_show_thought(CALLING_TEXT)
	_set_stage(Stage.CALLING)
	return true


## O raio da câmera do balcão por este ponto do RoomView acerta a caixa do telefone?
func phone_at(view_point: Vector2) -> bool:
	var to_room: Transform3D = room.global_transform.affine_inverse()
	var origin: Vector3 = to_room * seated_camera.project_ray_origin(view_point)
	var direction: Vector3 = to_room.basis * seated_camera.project_ray_normal(view_point)
	return phone_box.intersects_ray(origin, direction) != null


## Sem animação de corpo: a câmera passa à da protagonista na mesma pose, recua com a cadeira
## e sobe da altura sentada à em pé.
func start_standing() -> void:
	player.camera.make_current()
	_set_stage(Stage.STANDING)


func _update_standing() -> void:
	var t: float = minf(_elapsed / stand_time, 1.0)
	var eased: float = smoothstep(0.0, 1.0, t)
	player.position = SEAT_POSITION + Vector3.BACK * STAND_BACKOFF * eased
	player.head.position.y = lerpf(SEATED_HEAD, STANDING_HEAD, eased)
	player.head.rotation_degrees.x = lerpf(SEATED_PITCH_DEG, STANDING_PITCH_DEG, eased)
	if t >= 1.0:
		start_free_movement()


## Libera a protagonista em primeira pessoa a partir do posto (D5-01).
func start_free_movement() -> void:
	player.head.position.y = STANDING_HEAD
	player.process_mode = Node.PROCESS_MODE_INHERIT
	player.camera.make_current()
	player.reset_physics_interpolation()
	_free_start = player.global_position
	_moved = false
	tutorial.show()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_set_stage(Stage.FREE)


func can_board() -> bool:
	if stage != Stage.FREE:
		return false
	# Os elevadores ficam na parede x = 7,5, abertos para -X.
	var here: Vector3 = room.to_local(player.global_position)
	var door: Vector3 = e3.position
	return here.x < door.x and Vector2(here.x - door.x, here.z - door.z).length() <= interact_range


func _try_board() -> void:
	if not can_board():
		return
	player.locked = true
	prompt.hide()
	tutorial.hide()
	_set_stage(Stage.DESCENDING)


## Troca para day5.tscn já no Subsolo; a viagem aconteceu no escuro.
func _enter_subsolo() -> void:
	set_process(false)
	var next: Node = load(DAY5_SCENE_PATH).instantiate()
	var tree := get_tree()
	get_parent().add_child(next)
	if tree.current_scene == self:
		tree.current_scene = next
	next.start_in_subsolo()
	# Clareia por cima da cena nova, numa camada que pertence a ela.
	var layer := CanvasLayer.new()
	layer.layer = 50
	var cover := ColorRect.new()
	cover.color = Color.BLACK
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(cover)
	next.add_child(layer)
	var tween := cover.create_tween()
	tween.tween_property(cover, "color:a", 0.0, fade_time)
	tween.tween_callback(layer.queue_free)
	queue_free()
