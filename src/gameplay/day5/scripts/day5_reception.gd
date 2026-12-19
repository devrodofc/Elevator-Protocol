extends Node2D
## Entrada do Dia 5 (roteiro v4.1, D5-00 a D5-02), herdando a recepção oficial (reception_3d.tscn)
## sem editá-la: o script da raiz é trocado, então nada do fluxo dos dias normais roda (história,
## fila, visitantes, despacho). Recepção vazia, sentada na vista de mesa oficial: pensamentos →
## clique no telefone da mesa para ligar para Marta (ninguém atende) → a protagonista se
## levanta → movimento livre em primeira pessoa → clique no E3 → fade, descida e chegada ao
## Subsolo da cena day5.tscn.
## O RoomView é um Sprite2D sem SubViewportContainer: a entrada do jogador é repassada ao
## RoomViewport por push_input.

signal stage_changed(stage: Stage)

enum Stage { INTRO, CALL_READY, CALLING, STANDING, FREE, DESCENDING }

const DAY5_SCENE_PATH := "res://src/gameplay/day5/scenes/day5.tscn"
const Campaign := preload("res://src/gameplay/day5/scripts/day5_campaign.gd")
## Composição oficial: vista de mesa da recepção dos Dias 1–3 (reception_3d.CAMERA_POSITION e
## CAMERA_PITCH_DEG, copiadas: pré-carregar reception_3d.gd exige os autoloads já na compilação).
const DESK_CAMERA_POSITION := Vector3(0.0, 1.62, 2.4)
const PREFERENCES_PATH := "res://src/ui/menus/scripts/menu_urban_preferences.gd"
## Mesa oficial completa: balcão, abajur, monitor, livro, prancheta, painel, telefone e alarme.
const Models := preload("res://src/gameplay/reception_25d/scripts/desk_models.gd")
const DeskPages := preload("res://src/gameplay/reception_25d/scripts/desk_modal.gd")
const PANEL_CODES: Array[int] = [5, 6, 3, 4, 1, 2, -1, 999]
const Dressing := preload("res://src/gameplay/reception_25d/scripts/desk_dressing.gd")
const Devices := preload("res://src/gameplay/reception_25d/scripts/desk_devices.gd")
const PanelFlicker := preload("res://src/gameplay/day5/scripts/day5_panel_flicker.gd")
const PrologueWorld := preload("res://src/gameplay/prologue/prologue_world.gd")
const PrologueLobby := preload("res://src/gameplay/prologue/prologue_lobby.gd")
const PHONE_SOUND := preload("res://sounds/sfx/telephone/telephone_ring.wav")
const PHONE_VOLUME_DB := -20.0
## Grupos da sala cujas malhas viram colisores (AABB de cada MeshInstance3D visível).
const COLLIDER_ROOTS: Array[NodePath] = [
	^"Structure", ^"ReceptionDesk", ^"WaitingArea", ^"Elevators", ^"Entrances",
	^"Decor/Seating", ^"Decor/Plants", ^"EntryStairs",
]
const MIN_THICKNESS := 0.06
## Folga em volta da caixa de clique do telefone.
const PHONE_HITBOX_MARGIN := 0.05
const SEATED_PITCH_DEG := -14.0
const STANDING_PITCH_DEG := -4.0
## Os pés da protagonista sentada, sob a câmera de mesa oficial (0; 1,62; 2,4), no espaço da sala.
const SEAT_POSITION := Vector3(0.0, 0.05, 2.4)
## Cabeça (base da câmera) acima dos pés. Sentada: a altura da vista oficial (olho a 1,62 m).
## Em pé: a mesma do Subsolo (olho a 1,65 m).
const SEATED_HEAD := 1.57
const STANDING_HEAD := 1.6
## Ao levantar, a cadeira é empurrada para trás e a protagonista recua junto, até sair da
## superfície de trabalho (z até 2,65) com a cápsula de 0,25 m.
const STAND_BACKOFF := 0.6
## Cadeira de balcão (mesmo desenho e tamanho do DeskChair do Prólogo), só visual, sem colisor.
## Sentada: sob a protagonista (assento atrás da cabeça, encosto atrás, voltada ao balcão).
## Empurrada: 1,0 m além da posição sentada, para trás de quem se levantou, fora das rotas.
const CHAIR_SEATED_Z := 2.5
const CHAIR_PUSHED_Z := 3.6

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
## Itens da mesa oficial, estáticos no Dia 5 (sem o fluxo do dia não há o que consultar).
var desk_props: DeskProps
## Cadeira de balcão da protagonista (só visual): sob ela sentada, empurrada ao levantar.
var chair: Node3D
## B04 da descida em andamento (Sprint 45.2).
var _descent_sound: Node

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


## O que desk_dressing.dress() lê do DeskService oficial, sem o atendimento.
class DeskProps:
	extends Node
	var book: StaticBody3D
	var clipboard: StaticBody3D
	var status: Label3D
	var buttons: Dictionary = {}
	var panel_highlight := 0.0


## Controlador do pisca dos plafons (nulo se a cena não tiver a decoração).
var panel_flicker: Node
## Porta de entrada do Prólogo (folhas, batentes, verga, rodapé e calçada), fechada.
var front_door: Node3D


func _ready() -> void:
	# Depois do DeskDevices: o LED do telefone piscando aqui não é sobrescrito no mesmo quadro.
	process_priority = 1
	# day5_player captura o mouse no _ready; sentada, a jogadora clica no telefone.
	player.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	Campaign.enter(get_tree())
	# Pela árvore, não pelo nome: os testes carregam esta cena antes dos autoloads.
	var audio := get_node_or_null(^"/root/Audio")
	if audio:
		audio.play_track(audio.TRACK_DIA5)
	_setup_view()
	$ElevatorUI/Selection.hide()
	player.position = SEAT_POSITION
	player.head.position.y = SEATED_HEAD
	player.head.rotation_degrees.x = SEATED_PITCH_DEG
	# A cabeça sentada fica exatamente na câmera de mesa oficial: levantar não dá salto.
	player.camera.fov = seated_camera.fov
	player.interact_pressed.connect(_try_board)
	_furnish_desk()
	_start_panel_flicker()
	chair = _build_chair()
	front_door = _build_front_door()
	colliders = build_colliders()
	phone_audio.stream = PHONE_SOUND
	phone_audio.volume_db = PHONE_VOLUME_DB
	move_label.text = tr(MOVE_LABEL)
	tutorial.hide()
	prompt.hide()
	fade.color.a = 0.0
	_show_thought(INTRO_LINES[0])


## A porta de entrada do Prólogo (vidro de duas folhas na parede esquerda, em z = DOOR_Z, com
## batentes, verga, soleira e escada), reaproveitando os construtores do Prólogo. Fechada e
## estática: o vão fica tapado pelas folhas e a parede continua sendo o colisor.
func _build_front_door() -> Node3D:
	var wall_cut := room.get_node_or_null("Structure/WindowWall")
	if wall_cut != null:
		wall_cut.free()  # refeito abaixo, com a porta além das janelas
	PrologueLobby._open_left_wall(room, room.get_node("StreetExterior"))
	PrologueLobby._build_entry(room)
	var facade := Node3D.new()
	facade.name = "FrontDoor"
	room.add_child(facade)
	PrologueWorld._build_facade(facade)
	return facade


## Vista de mesa oficial (reception_3d._setup_view), com a câmera fixa.
func _setup_view() -> void:
	load(PREFERENCES_PATH).new().attach_campaign_view(room_viewport)
	room_viewport.audio_listener_enable_3d = true
	room_view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_apply_resolution()
	get_tree().root.size_changed.connect(_apply_resolution)
	seated_camera.position = DESK_CAMERA_POSITION
	seated_camera.rotation = Vector3(deg_to_rad(SEATED_PITCH_DEG), 0.0, 0.0)
	seated_camera.far = 80.0


func _apply_resolution() -> void:
	var window := Vector2(get_tree().root.size)
	var factor := clampf(minf(window.x / 640.0, window.y / 360.0), 1.0, 4.0)
	var size := Vector2i(roundi(640.0 * factor), roundi(360.0 * factor))
	room_viewport.size = size
	room_view.scale = Vector2(640.0 / size.x, 360.0 / size.y)


## A mesma mesa dos Dias 1–3 (reception_3d._create_desk): livro, prancheta e painel nos apoios
## da cena oficial, vestidos por desk_dressing.dress(); telefone e alarme por desk_devices.
func _furnish_desk() -> void:
	var anchors: Node3D = room.get_node("ReceptionDesk/ServiceObjects")
	var pages := DeskPages.new()
	pages.name = "DeskPages"
	add_child(pages)
	desk_props = DeskProps.new()
	desk_props.name = "DeskProps"
	add_child(desk_props)
	desk_props.book = Models.book_at(
		anchors.get_node("BookRest"), pages.left_page, pages.right_page
	)
	desk_props.clipboard = Models.clipboard_at(anchors.get_node("ClipboardRest"), pages.floors)
	_build_panel(anchors.get_node("PanelRest"))
	var dressing := Dressing.new()
	dressing.name = "DeskDressing"
	add_child(dressing)
	dressing.dress(self, desk_props)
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


## Cadeira de balcão por primitivas (o DeskChair do Prólogo, sem acoplar o Dia 5 a ele):
## encosto em +z, voltada ao balcão (-z).
func _build_chair() -> Node3D:
	var node := Node3D.new()
	node.name = "DeskChair"
	node.position = Vector3(SEAT_POSITION.x, 0.0, CHAIR_SEATED_Z)
	room.add_child(node)
	var tone := Color(0.16, 0.17, 0.19)
	var metal := Color(0.3, 0.3, 0.32)
	Models.box(node, Vector3(0.5, 0.06, 0.5), Vector3(0.0, 0.46, 0.0), tone)  # assento
	Models.box(node, Vector3(0.5, 0.5, 0.05), Vector3(0.0, 0.76, 0.225), tone)  # encosto
	Models.box(node, Vector3(0.06, 0.43, 0.06), Vector3(0.0, 0.215, 0.0), metal)  # coluna
	Models.box(node, Vector3(0.5, 0.04, 0.5), Vector3(0.0, 0.02, 0.0), metal)  # base
	return node


## Os plafons do teto piscam em quedas curtas e esparsas (day5_panel_flicker.gd). Não roda na pausa.
func _start_panel_flicker(seed_value: int = -1) -> void:
	var decor := room.get_node_or_null("Decor")
	if decor == null or not decor.has_method("panel_lights"):
		return
	panel_flicker = PanelFlicker.new()
	panel_flicker.name = "PanelFlicker"
	add_child(panel_flicker)
	panel_flicker.setup(decor.panel_lights(), seed_value)


## Painel de andares apagado, como fica fora de um atendimento (desk_service._build_panel).
func _build_panel(anchor: Node3D) -> void:
	Models.panel_case(anchor)
	var dim := Color("#CCCCCC") * Color(0.68, 0.68, 0.68)
	for i in PANEL_CODES.size():
		var code: int = PANEL_CODES[i]
		var title := str(code) if code > 0 and code < 999 else ("S" if code == -1 else "X")
		var at := Vector2(-0.086 + (i % 2) * 0.172, -0.196 + floori(i * 0.5) * 0.104)
		desk_props.buttons[code] = Models.button(anchor, title, at, Vector2(0.145, 0.080), dim)
	desk_props.buttons[0] = Models.button(
		anchor, "CONFIRMAR", Vector2(0, 0.218), Vector2(0.32, 0.065), dim
	)
	desk_props.status = Label3D.new()
	anchor.add_child(desk_props.status)
	for key: StaticBody3D in desk_props.buttons.values():
		key.set_available(false)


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
	# Controle: A atende o telefone (o mouse clica nele).
	var joy_accept := event is InputEventJoypadButton and event.is_action_pressed("ui_accept")
	if stage == Stage.CALL_READY and joy_accept:
		get_viewport().set_input_as_handled()
		_answer_phone()
		return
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
	_answer_phone()
	return true


func _answer_phone() -> void:
	phone.set_hover(false)
	devices._led.visible = false
	devices.set_off_hook(true)
	phone_audio.play()
	prompt.hide()
	_show_thought(CALLING_TEXT)
	_set_stage(Stage.CALLING)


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
	var audio := get_node_or_null(^"/root/Audio")
	if audio:
		audio.play_id(&"D12_CADEIRA") # a cadeira range ao ser empurrada


func _update_standing() -> void:
	var t: float = minf(_elapsed / stand_time, 1.0)
	var eased: float = smoothstep(0.0, 1.0, t)
	player.position = SEAT_POSITION + Vector3.BACK * STAND_BACKOFF * eased
	chair.position.z = lerpf(CHAIR_SEATED_Z, CHAIR_PUSHED_Z, eased)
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
	player.capture_mouse()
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
	var audio := get_node_or_null(^"/root/Audio")
	if audio:
		audio.fade_out_music() # a música do Dia 5 acaba ao entrar no elevador
		# B04: a descida ao Subsolo, no escuro; some com fade na chegada (_enter_subsolo).
		_descent_sound = audio.play_id(&"B04")
	_set_stage(Stage.DESCENDING)


## Troca para day5.tscn já no Subsolo; a viagem aconteceu no escuro.
func _enter_subsolo() -> void:
	set_process(false)
	var audio := get_node_or_null(^"/root/Audio")
	if audio and _descent_sound:
		audio.stop_sfx(_descent_sound, 0.8)
	_descent_sound = null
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
	# Depois do clarão o mouse segue preso: girar a câmera não exige clicar na tela.
	tween.tween_callback(next.player.capture_mouse)
	queue_free()
