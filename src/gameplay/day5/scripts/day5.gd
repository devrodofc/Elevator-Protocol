extends Node3D
## Base jogável isolada do Dia 5 (F6). Entrada mínima → viagem no E3 → Subsolo.
## O Subsolo é filho desta cena: a viagem desloca a jogadora entre duas cabines iguais
## com as portas fechadas, sem troca de cena.
## D5-AJUSTES: a porta do E3 no Subsolo fecha quando a jogadora sai da cabine na chegada. Na fuga,
## o E na janela abre a porta e a encenação (day5_finale.gd) a leva para dentro e a fecha. Balão de
## quem está fora da cabine, visto de dentro dela, só aparece pela fresta da porta (`balloon_clip`).

signal arrived
## A sala terminou (Marta caiu). A perseguição começa neste sinal.
signal chase_ready
## Desfechos exclusivos da perseguição, para a sprint dos finais. Só um dispara, uma vez.
signal escaped
signal captured

enum Stage { WAITING, BOARDING, CLOSING, TRAVELING, SUBSOLO }

const ARRIVAL_SOUND := preload("res://sounds/sfx/chegou_elevador.mp3")
## Vão da porta do E3 (local ao Subsolo, como o Doorway do blockout): meia largura, altura e as
## faces interna e externa da parede. A folha desliza no plano do E3Door.
const DOORWAY_HALF_WIDTH := 0.7
const DOORWAY_HEIGHT := 2.2
const DOORWAY_INNER_Z := -0.3
const DOORWAY_OUTER_Z := 0.1
## Interior da cabine (local, XZ), sem o vão da porta.
const CABIN_INSIDE := Rect2(-1.1, -2.4, 2.2, 2.1)
## A cápsula da jogadora inteira já passou da face externa do vão (z local maior que isto).
const CABIN_EXIT_Z := 0.45
## D5-03 / IDX-D504: mochila de Lucas, só se ele foi enviado ao Subsolo (S) no Dia 2. Fica no
## corredor, rente à parede oeste (fora da rota, sem colisão), voltada para quem chega do E3.
const LUCAS_BACKPACK_TEXTURE := preload("res://src/gameplay/day5/assets/props/bloody_backpack.png")
const LUCAS_BACKPACK_AT := Vector3(-1.45, 0.0, 7.1)
const LUCAS_BACKPACK_YAW := PI + 0.35
const LUCAS_BACKPACK_PIXEL_SIZE := 0.0028
## Godofredo foge para dentro da cabine: a porta abre quando ele chega a esta distância dela.
const GODOFREDO_DOOR_RANGE := 4.0

@export_range(1.0, 15.0, 0.5, "suffix:s") var travel_time: float = 5.0
@export_range(0.0, 0.2, 0.005, "suffix:m") var shake_strength: float = 0.035
@export_range(0.5, 4.0, 0.1, "suffix:m") var interact_range: float = 1.7

var stage: Stage = Stage.WAITING
var travel_elapsed: float = 0.0
## Chegou ao Subsolo e ainda não saiu da cabine: a porta fecha quando ela sair.
var closes_on_exit: bool = false
## A porta abriu para a fuga de Godofredo e fecha quando ele some na cabine.
var _door_for_godofredo: bool = false
## B04 (descida ao Subsolo) da viagem em andamento; some com fade na chegada.
var _descent_sound: Node

@onready var player: CharacterBody3D = $Player
@onready var hud: CanvasLayer = $HUD
@onready var lobby: Node3D = $Entrada
@onready var subsolo: Node3D = $Subsolo
@onready var lobby_door: AnimatableBody3D = $Entrada/E3Door
@onready var subsolo_door: AnimatableBody3D = $Subsolo/E3Door
@onready var ambience: AudioStreamPlayer = $Subsolo/Ambience
@onready var room: Node3D = $Subsolo/Sala
@onready var chaser: Node = $Subsolo/Perseguicao


func _ready() -> void:
	# Sprint 45.2: portas do E3 (térreo e Subsolo) com o som das portas do elevador.
	for door in [lobby_door, subsolo_door]:
		door.open_sound = &"B01"
		door.close_sound = &"B02"
	subsolo.visible = false
	if lucas_was_sent_to_basement():
		_place_lucas_backpack()
	player.interact_pressed.connect(_on_interact)
	room.setup(player, hud)
	room.chase_ready.connect(chase_ready.emit)
	chaser.setup(player, room, hud)
	room.chase_ready.connect(chaser.start)
	room.chase_ready.connect(hud.show_sprint_hint)
	chaser.escaped.connect(escaped.emit)
	chaser.captured.connect(captured.emit)
	chaser.escaped.connect(hud.hide_sprint_hint)
	chaser.captured.connect(hud.hide_sprint_hint)
	# O wav é importado sem loop.
	ambience.finished.connect(ambience.play)
	hud.speech.clip_provider = balloon_clip


## Lucas foi enviado ao Subsolo no Dia 2 (lucas_d2 == -1). Recusado (999) ou sem registro: não.
static func lucas_was_sent_to_basement() -> bool:
	var state: Node = (Engine.get_main_loop() as SceneTree).root.get_node_or_null("CampaignState")
	if state == null or not state.has_method("get_choice"):
		return false
	var value: Variant = state.get_choice("lucas_d2")
	return typeof(value) == TYPE_INT and value == -1


## Sprite PAPER parado (sem billboard, colisão nem interação), sombreado na camada 1 como os props.
func _place_lucas_backpack() -> void:
	var sprite := Sprite3D.new()
	sprite.name = "MochilaDeLucas"
	sprite.texture = LUCAS_BACKPACK_TEXTURE
	sprite.pixel_size = LUCAS_BACKPACK_PIXEL_SIZE
	sprite.shaded = true
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	sprite.position = (
		LUCAS_BACKPACK_AT
		+ Vector3.UP * (LUCAS_BACKPACK_TEXTURE.get_height() * LUCAS_BACKPACK_PIXEL_SIZE * 0.5)
	)
	sprite.rotation.y = LUCAS_BACKPACK_YAW
	subsolo.add_child(sprite)


func can_interact() -> bool:
	if stage != Stage.WAITING:
		return false
	var local: Vector3 = lobby.to_local(player.global_position)
	return local.z > 0.0 and Vector2(local.x, local.z).length() <= interact_range


func _on_interact() -> void:
	if can_interact():
		stage = Stage.BOARDING
		lobby_door.open()
	elif stage == Stage.SUBSOLO and not chaser.escape():
		room.interact()


## A cápsula inteira passou da folha da porta e está dentro da cabine.
func is_player_inside_cabin() -> bool:
	var local: Vector3 = lobby.to_local(player.global_position)
	return absf(local.x) < 1.1 and local.z < -0.55 and local.z > -2.4


func _physics_process(delta: float) -> void:
	var escape_window: bool = stage == Stage.SUBSOLO and chaser.can_escape()
	hud.set_prompt_visible(
		can_interact() or escape_window or (stage == Stage.SUBSOLO and room.can_interact()),
		hud.ESCAPE_PROMPT if escape_window else ""
	)
	match stage:
		Stage.BOARDING:
			if lobby_door.is_open() and is_player_inside_cabin():
				stage = Stage.CLOSING
				lobby_door.close()
		Stage.CLOSING:
			if not is_player_inside_cabin():
				stage = Stage.BOARDING
				lobby_door.open()
			elif lobby_door.is_closed():
				stage = Stage.TRAVELING
				travel_elapsed = 0.0
				_descent_sound = Audio.play_id(&"B04")
				player.global_position += subsolo.global_position - lobby.global_position
				player.reset_physics_interpolation()
		Stage.TRAVELING:
			travel_elapsed += delta
			if travel_elapsed >= travel_time:
				_arrive()
			else:
				_shake()
		Stage.SUBSOLO:
			_godofredo_door()
			if closes_on_exit and subsolo.to_local(player.global_position).z > CABIN_EXIT_Z:
				closes_on_exit = false
				subsolo_door.close()


## Entrada pela recepção do Dia 5 (day5_reception): a viagem já aconteceu lá, no escuro.
## Põe a jogadora na cabine do Subsolo, de frente para a saída, e chega.
func start_in_subsolo() -> void:
	if stage != Stage.WAITING:
		return
	player.global_position = subsolo.to_global(Vector3(0.0, player.position.y, -1.5))
	player.rotation.y = PI
	player.reset_physics_interpolation()
	_arrive()


func _shake() -> void:
	var envelope: float = sin(PI * travel_elapsed / travel_time)
	var amount: float = shake_strength * envelope
	player.camera.h_offset = amount * sin(travel_elapsed * 31.0)
	player.camera.v_offset = amount * sin(travel_elapsed * 43.0 + 1.3)


func _arrive() -> void:
	stage = Stage.SUBSOLO
	if _descent_sound:
		Audio.stop_sfx(_descent_sound, 0.8)
	_descent_sound = null
	player.camera.h_offset = 0.0
	player.camera.v_offset = 0.0
	lobby.visible = false
	subsolo.visible = true
	subsolo_door.open()
	closes_on_exit = true
	ambience.play()
	# Sprint 45.4: gotejamento (D13) e metal distante (C04) com pausas naturais, filhos do Subsolo.
	if not subsolo.has_node("ScatterD13"):
		Audio.start_sfx_scatter(&"D13", subsolo, 6.0, 14.0)
		Audio.start_sfx_scatter(&"C04", subsolo, 25.0, 45.0, -4.0)
	Audio.play_track(Audio.TRACK_SUBSOLO)
	Audio.play_sfx(ARRIVAL_SOUND, Audio.ELEVADOR_VOLUME_DB)
	arrived.emit()


## Godofredo foge até dentro da cabine do E3 (day5_room.gd): a porta abre quando ele se aproxima e,
## depois que ele some lá dentro, fecha assim que a jogadora estiver fora da cabine.
func _godofredo_door() -> void:
	var godofredo: Node3D = room.godofredo
	if not _door_for_godofredo:
		if godofredo.visible and not room.is_static(godofredo):
			var local: Vector3 = godofredo.position
			if Vector2(local.x, local.z).distance_to(Vector2(0.0, -0.1)) <= GODOFREDO_DOOR_RANGE:
				_door_for_godofredo = true
				subsolo_door.open()
		return
	if not godofredo.visible and chaser.state != chaser.State.ESCAPED:
		_door_for_godofredo = false
		closes_on_exit = true


## Ponto (global) dentro da cabine do E3 no Subsolo.
func is_in_subsolo_cabin(point: Vector3) -> bool:
	var local: Vector3 = subsolo.to_local(point)
	return CABIN_INSIDE.has_point(Vector2(local.x, local.z))


## Recorte do balão (coordenadas da interface): a câmera dentro da cabine e quem fala fora dela
## veem o balão só pela fresta da porta (vazio com a porta fechada). null: sem recorte.
func balloon_clip() -> Variant:
	var speaker: Node3D = hud.speech.actor
	var camera: Camera3D = get_viewport().get_camera_3d()
	if stage != Stage.SUBSOLO or camera == null or speaker == null:
		return null
	if not is_instance_valid(speaker) or not is_in_subsolo_cabin(camera.global_position):
		return null
	if is_in_subsolo_cabin(speaker.global_position):
		return null
	return door_gap_on_screen(camera, hud.speech.view_to_screen)


## Fresta visível da porta do E3 do Subsolo projetada na tela: interseção dos três planos do vão
## (face interna, folha e face externa). Rect2() se a folha cobre o vão ou o vão sai da vista.
func door_gap_on_screen(camera: Camera3D, to_screen: Transform2D = Transform2D.IDENTITY) -> Rect2:
	var leaf: BoxShape3D = subsolo_door.get_node("CollisionShape3D").shape
	var leaf_edge: float = subsolo_door.position.x - leaf.size.x * 0.5
	var gap_end: float = minf(DOORWAY_HALF_WIDTH, leaf_edge)
	if gap_end <= -DOORWAY_HALF_WIDTH:
		return Rect2()
	var planes: Array[Vector2] = [
		Vector2(DOORWAY_INNER_Z, DOORWAY_HALF_WIDTH),
		Vector2(subsolo_door.position.z, gap_end),
		Vector2(DOORWAY_OUTER_Z, DOORWAY_HALF_WIDTH),
	]
	var result := Rect2()
	for index in planes.size():
		var z: float = planes[index].x
		var right: float = planes[index].y
		var corners: Array[Vector2] = [
			Vector2(-DOORWAY_HALF_WIDTH, 0.0),
			Vector2(right, 0.0),
			Vector2(-DOORWAY_HALF_WIDTH, DOORWAY_HEIGHT),
			Vector2(right, DOORWAY_HEIGHT),
		]
		var rect := Rect2()
		for corner_index in corners.size():
			var corner: Vector2 = corners[corner_index]
			var point: Vector3 = subsolo.to_global(Vector3(corner.x, corner.y, z))
			if camera.is_position_behind(point):
				return Rect2()
			var on_screen: Vector2 = to_screen * camera.unproject_position(point)
			rect = Rect2(on_screen, Vector2.ZERO) if corner_index == 0 else rect.expand(on_screen)
		result = rect if index == 0 else result.intersection(rect)
		if not result.has_area():
			return Rect2()
	return result
