extends Node2D
## Entrada do Dia 5 (roteiro v4.1, D5-00 a D5-02), herdando a recepção 2.5D sem editar a base.
## Sentada no posto, câmera fixa: pensamentos → clique num elevador para ligar para Marta (sem
## resposta) → Marta sai da cadeira e some no E3 → movimento livre em primeira pessoa → clique
## no E3 → fade, descida e chegada ao Subsolo da cena day5.tscn.
## O RoomView é um Sprite2D sem SubViewportContainer: a entrada do jogador é repassada ao
## RoomViewport por push_input.

signal stage_changed(stage: Stage)

enum Stage { INTRO, CALL_READY, CALLING, CUTSCENE, FREE, DESCENDING }
enum MartaLook { NORMAL, ANGER, BLOODY }

const DAY5_SCENE_PATH := "res://src/gameplay/day5/scenes/day5.tscn"
const MARTA_PAPER := preload("res://src/npcs/assets/marta/paper_animation.tres")
const MARTA_ANGER := preload("res://src/npcs/assets/marta/states/anger_paper_animation.tres")
const MARTA_BLOODY := preload("res://src/npcs/assets/marta/states/bloody_paper_animation.tres")
## Grupos da sala cujas malhas viram colisores (AABB de cada MeshInstance3D visível).
const COLLIDER_ROOTS: Array[NodePath] = [
	^"Structure", ^"ReceptionDesk", ^"WaitingArea", ^"Elevators", ^"Entrances"
]
const ELEVATORS: Array[NodePath] = [
	^"Elevators/Elevator01", ^"Elevators/Elevator02", ^"Elevators/Elevator03"
]
const MIN_THICKNESS := 0.06
const SEATED_PITCH_DEG := -14.0
## Posição da protagonista no posto, no espaço da sala (mesma câmera do balcão).
const SEAT_POSITION := Vector3(0.0, 0.05, 2.4)
## Diante da Chair02 (x = -5,6; z = -4), visível da câmera fixa.
const MARTA_CHAIR := Vector3(-5.0, 0.0, -4.0)
const MARTA_ROUTE: Array[Vector3] = [Vector3(4.6, 0.0, -8.6), Vector3(6.6, 0.0, -8.6)]
const MARTA_RISE_DEPTH := 0.3

const INTRO_LINES: Array[String] = [
	"O dia está tão calmo... Pra onde será que foi todo mundo?",
	"Acho que vou ligar para Marta.",
]
const CALL_PROMPT := "Clique em um elevador para ligar para Marta."
const CALLING_TEXT := "Ligando para Marta..."
const NO_ANSWER := "Ninguém atendeu. Acho que devo conferir eu mesma."
const MOVE_LABEL := "Mover"
const BOARD_PROMPT := "Clique para entrar no elevador"

@export var marta_look: MartaLook = MartaLook.NORMAL
@export_range(0.5, 10.0, 0.1, "suffix:s") var thought_time: float = 3.0
@export_range(0.5, 10.0, 0.1, "suffix:s") var call_time: float = 3.0
@export_range(0.1, 3.0, 0.1, "suffix:s") var marta_fade_time: float = 0.8
@export_range(0.3, 5.0, 0.1, "suffix:m/s") var marta_speed: float = 1.6
@export_range(0.1, 3.0, 0.1, "suffix:s") var fade_time: float = 0.6
@export_range(0.0, 10.0, 0.1, "suffix:s") var descent_time: float = 2.5
@export_range(0.5, 4.0, 0.1, "suffix:m") var interact_range: float = 1.8

var stage: Stage = Stage.INTRO
var marta_ground: Node3D
var marta_sprite: Sprite3D
## AABBs dos elevadores no espaço da sala, para o clique da ligação.
var elevator_boxes: Array[AABB] = []
var colliders: StaticBody3D

var _elapsed: float = 0.0
var _line: int = 0
var _marta_step: int = 0
var _free_start: Vector3
var _moved: bool = false

@onready var room_view: Sprite2D = $RoomView
@onready var room_viewport: SubViewport = $RoomViewport
@onready var room: Node3D = $RoomViewport/Room
@onready var seated_camera: Camera3D = $RoomViewport/Room/ReceptionCamera
@onready var player: CharacterBody3D = $RoomViewport/Room/Player
@onready var e3: Node3D = $RoomViewport/Room/Elevators/Elevator03
@onready var thought: Label = $Day5UI/Thought
@onready var prompt: Label = $Day5UI/Prompt
@onready var tutorial: Control = $Day5UI/Tutorial
@onready var move_label: Label = $Day5UI/Tutorial/MoveLabel
@onready var fade: ColorRect = $Day5UI/Fade


func _ready() -> void:
	# day5_player captura o mouse no _ready; sentada, a jogadora clica nos elevadores.
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	seated_camera.rotation_degrees.x = SEATED_PITCH_DEG
	player.position = SEAT_POSITION
	player.head.rotation_degrees.x = SEATED_PITCH_DEG
	player.interact_pressed.connect(_try_board)
	colliders = build_colliders()
	_build_marta()
	move_label.text = tr(MOVE_LABEL)
	tutorial.hide()
	prompt.hide()
	fade.color.a = 0.0
	_show_thought(INTRO_LINES[0])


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
	for path in ELEVATORS:
		var bounds := AABB()
		var first := true
		for node in room.get_node(path).find_children("*", "MeshInstance3D", true, false):
			var mesh_instance := node as MeshInstance3D
			var box: AABB = to_room * mesh_instance.global_transform * mesh_instance.get_aabb()
			bounds = box if first else bounds.merge(box)
			first = false
		elevator_boxes.append(bounds)
	return body


func _build_marta() -> void:
	# Mesmo sprite PAPER e sombra do visitante, como o MartaActor da recepção.
	var visitor: Node3D = room.get_node(^"VisitorGround")
	marta_ground = Node3D.new()
	marta_ground.name = "MartaGround"
	for part: NodePath in [^"TestVisitor", ^"ContactShadow"]:
		marta_ground.add_child(visitor.get_node(part).duplicate())
	marta_sprite = marta_ground.get_node(^"TestVisitor")
	var look: Resource = [MARTA_PAPER, MARTA_ANGER, MARTA_BLOODY][marta_look]
	# O duplicate() divide o array com o visitante: troca por uma cópia tipada.
	var animations: Array = marta_sprite.paper_animations.duplicate()
	animations.clear()
	animations.append(look)
	marta_sprite.paper_animations = animations
	marta_sprite.source_texture = look.base_texture
	marta_ground.position = MARTA_CHAIR
	room.add_child(marta_ground)
	marta_ground.hide()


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
		Stage.CALLING:
			if _elapsed >= call_time + thought_time:
				_show_thought("")
				start_marta_cutscene()
			elif _elapsed >= call_time and thought.text != tr(NO_ANSWER):
				_show_thought(NO_ANSWER)
		Stage.CUTSCENE:
			_update_marta(delta)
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
	var click := event as InputEventMouseButton
	if click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		if stage == Stage.CALL_READY:
			var to_view: Transform2D = room_view.get_global_transform_with_canvas().affine_inverse()
			click_at(to_view * click.position)
			return
		if stage == Stage.FREE:
			_try_board()
	if stage == Stage.FREE:
		room_viewport.push_input(event)


## Clique num ponto do RoomView (pixels do viewport 640x360). Liga se acertar um elevador.
func click_at(view_point: Vector2) -> bool:
	if stage != Stage.CALL_READY or elevator_at(view_point) < 0:
		return false
	prompt.hide()
	_show_thought(CALLING_TEXT)
	_set_stage(Stage.CALLING)
	return true


## Índice do elevador sob o ponto do RoomView, ou -1.
func elevator_at(view_point: Vector2) -> int:
	var to_room: Transform3D = room.global_transform.affine_inverse()
	var origin: Vector3 = to_room * seated_camera.project_ray_origin(view_point)
	var direction: Vector3 = to_room.basis * seated_camera.project_ray_normal(view_point)
	var nearest: int = -1
	var nearest_distance: float = INF
	for index in elevator_boxes.size():
		var hit: Variant = elevator_boxes[index].intersects_ray(origin, direction)
		if hit != null and origin.distance_to(hit) < nearest_distance:
			nearest = index
			nearest_distance = origin.distance_to(hit)
	return nearest


func start_marta_cutscene() -> void:
	_marta_step = 0
	marta_ground.position = MARTA_CHAIR + Vector3.DOWN * MARTA_RISE_DEPTH
	marta_sprite.transparency = 1.0
	marta_ground.show()
	_set_stage(Stage.CUTSCENE)


## Sem pose de levantar: sobe e aparece na cadeira, anda até o E3 e some.
func _update_marta(delta: float) -> void:
	var speed: float = 0.0
	if _marta_step == 0:
		var t: float = minf(_elapsed / marta_fade_time, 1.0)
		marta_sprite.transparency = 1.0 - t
		marta_ground.position = MARTA_CHAIR + Vector3.DOWN * MARTA_RISE_DEPTH * (1.0 - t)
		if t >= 1.0:
			_marta_step = 1
	elif _marta_step <= MARTA_ROUTE.size():
		var target: Vector3 = MARTA_ROUTE[_marta_step - 1]
		var offset: Vector3 = target - marta_ground.position
		var step: float = marta_speed * delta
		if offset.length() > 0.001:
			marta_ground.look_at(room.to_global(target), Vector3.UP, true)
		if offset.length() <= step:
			marta_ground.position = target
			_marta_step += 1
			_elapsed = 0.0
		else:
			marta_ground.position += offset.normalized() * step
		speed = marta_speed
	else:
		var t: float = minf(_elapsed / marta_fade_time, 1.0)
		marta_sprite.transparency = t
		if t >= 1.0:
			marta_ground.hide()
			start_free_movement()
			return
	marta_sprite.update_paper_animation(delta, marta_sprite.facing_camera(seated_camera), speed)


## Libera a protagonista em primeira pessoa a partir do posto (D5-01).
func start_free_movement() -> void:
	marta_ground.hide()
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
