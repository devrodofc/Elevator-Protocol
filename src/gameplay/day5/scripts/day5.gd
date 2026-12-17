extends Node3D
## Base jogável isolada do Dia 5 (F6). Entrada mínima → viagem no E3 → Subsolo.
## O Subsolo é filho desta cena: a viagem desloca a jogadora entre duas cabines iguais
## com as portas fechadas, sem troca de cena.

signal arrived
## A sala terminou (Marta caiu). A perseguição começa neste sinal.
signal chase_ready
## Desfechos exclusivos da perseguição, para a sprint dos finais. Só um dispara, uma vez.
signal escaped
signal captured

enum Stage { WAITING, BOARDING, CLOSING, TRAVELING, SUBSOLO }

const ARRIVAL_SOUND := preload("res://sounds/sfx/chegou_elevador.mp3")

@export_range(1.0, 15.0, 0.5, "suffix:s") var travel_time: float = 5.0
@export_range(0.0, 0.2, 0.005, "suffix:m") var shake_strength: float = 0.035
@export_range(0.5, 4.0, 0.1, "suffix:m") var interact_range: float = 1.7

var stage: Stage = Stage.WAITING
var travel_elapsed: float = 0.0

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
	subsolo.visible = false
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
	hud.set_prompt_visible(
		can_interact() or (stage == Stage.SUBSOLO and (room.can_interact() or chaser.can_escape()))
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
				player.global_position += subsolo.global_position - lobby.global_position
				player.reset_physics_interpolation()
		Stage.TRAVELING:
			travel_elapsed += delta
			if travel_elapsed >= travel_time:
				_arrive()
			else:
				_shake()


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
	player.camera.h_offset = 0.0
	player.camera.v_offset = 0.0
	lobby.visible = false
	subsolo.visible = true
	subsolo_door.open()
	ambience.play()
	Audio.play_sfx(ARRIVAL_SOUND, Audio.ELEVADOR_VOLUME_DB)
	arrived.emit()
