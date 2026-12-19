extends "res://src/gameplay/day5/scripts/day5_reception.gd"
## D5-CENA: epílogo dos finais de fuga (bom e intermediário) na recepção oficial do Dia 5.
## A jogadora sobe sozinha no E3 (day5_finale.gd troca para esta cena no escuro); aqui a cabine
## abre, ela sai, Godofredo a espera no saguão e diz as falas existentes do epílogo no balão preso
## a ele; depois os dois saem pela porta da frente (caminhada encenada, porta automática abre),
## a tela escurece na rua e seguem as telas finais existentes (day5_ending.gd).
## A jogadora não tem controle em nenhum momento: só a câmera gira para quem fala e para o caminho.
## Reaproveita a vista e a mesa da recepção do Dia 5 (day5_reception.gd), sem a abertura.

signal beat_changed(beat: Beat)
## Fim do epílogo e das telas finais: segue para os créditos (ou volta do replay).
signal completed(ending: int)

enum Beat { ARRIVING, LEAVING_CABIN, TALKING, WALKING_OUT, OUTSIDE, SCREEN, DONE }

const EndingScreen := preload("res://src/gameplay/day5/endings/day5_ending.gd")
const Selector := preload("res://src/gameplay/day5/endings/day5_ending_selector.gd")
const Texts := preload("res://src/gameplay/day5/endings/day5_ending_texts.gd")
const Lines := preload("res://src/gameplay/day5/scripts/day5_lines.gd")
const Speech := preload("res://src/gameplay/day5/scripts/day5_speech.gd")
const PaperSprite := preload("res://src/gameplay/reception_25d/scripts/test_sprite.gd")
const PaperAnimation := preload("res://src/gameplay/reception_25d/scripts/paper_animation.gd")
const Finale := preload("res://src/gameplay/day5/scripts/day5_finale.gd")
const ARRIVAL_SOUND := preload("res://sounds/sfx/chegou_elevador.mp3")
## Godofredo ferido (os mesmos quadros do Subsolo).
const GODOFREDO_FRAMES := "res://src/npcs/assets/manfredo/states/bloody/%s/%s.png"
## Pontos no espaço da sala (Room). Cabine do E3 (CabinStopPoint) e saída dela (ApproachPoint).
const CABIN_SPOT := Vector3(9.6, 0.05, -8.6)
const CABIN_EXIT := Vector3(6.2, 0.05, -8.6)
## Onde a conversa acontece: a jogadora no saguão, Godofredo perto do balcão, olhando o E3.
const TALK_SPOT := Vector3(4.6, 0.05, -6.6)
const GODOFREDO_SPOT := Vector3(2.4, 0.0, -5.6)
## Antes da porta da frente (EntranceRight); depois dela, a rota de saída dos visitantes.
const DOOR_APPROACH := Vector3(3.6, 0.0, -9.4)
const DOOR := Vector3(3.6, 0.0, -11.0)
const EXIT_MARKERS: Array[NodePath] = [^"ExitTurn", ^"ExitBend", ^"ExitHidden"]
## Olhos da jogadora em pé (cabeça 1,6 m + base 0,05 m) e cabeça de Godofredo.
const GODOFREDO_HEAD := 1.45
## Na saída Godofredo anda ao lado da linha da jogadora, para a câmera não atravessá-lo.
const GODOFREDO_SIDE := Vector3(-0.5, 0.0, 0.0)
## Luz de preenchimento, local a Godofredo: à frente dele, na altura do rosto.
const GODOFREDO_LIGHT := Vector3(0.0, 1.5, 0.9)

@export_range(0.5, 5.0, 0.1, "suffix:m/s") var walk_speed: float = 1.5
@export_range(0.1, 3.0, 0.05, "suffix:s") var turn_time: float = 0.6
@export_range(0.1, 5.0, 0.05, "suffix:s") var door_wait: float = 1.0
@export_range(0.1, 5.0, 0.05, "suffix:s") var outside_fade: float = 1.4
## Tempo máximo de cada fala no balão, além de 1 s por 16 letras; a jogadora pode adiantar.
@export_range(0.5, 10.0, 0.1, "suffix:s") var line_time: float = 2.0
## Trocar de cena no fim (créditos ou retorno do replay). Desligado nos testes.
@export var navigate: bool = true

## Final de fuga (Selector.Ending.GOOD ou INTERMEDIATE) e escolha do Geraldo ("S"/"X"). Definidos
## por day5_finale.gd antes de a cena entrar; sem isso (F6), lidos do CampaignState.
var ending: int = Selector.Ending.NONE
var geraldo_choice: String = ""
var beat: Beat = Beat.ARRIVING
var godofredo: Node3D
var speech: Node
var screen: CanvasLayer
## Quem anda agora e até onde (espaço da sala).
var walking: Dictionary = {}

var _advanced: bool = false
var _elevator: Node3D
var _front_door: Node3D


func _ready() -> void:
	player.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	# Sem super._ready(): a faixa do Dia 5 volta aqui (a perseguição a apagou no Subsolo).
	var audio := get_node_or_null(^"/root/Audio")
	if audio:
		audio.play_track(audio.TRACK_DIA5)
	_setup_view()
	$ElevatorUI/Selection.hide()
	_furnish_desk()
	tutorial.hide()
	prompt.hide()
	thought.hide()
	if ending == Selector.Ending.NONE:
		geraldo_choice = Finale.read_geraldo_choice(get_node_or_null(^"/root/CampaignState"))
		ending = Selector.select(Selector.ESCAPED, geraldo_choice)["ending"]
	elif geraldo_choice.is_empty():
		geraldo_choice = Finale.read_geraldo_choice(get_node_or_null(^"/root/CampaignState"))
	_elevator = room.get_node("Elevators/Elevator03")
	_front_door = room.get_node("Entrances/EntranceRight")
	# Sem controle: o corpo fica desligado e só a encenação move a jogadora e a câmera.
	player.process_mode = Node.PROCESS_MODE_DISABLED
	player.locked = true
	player.position = CABIN_SPOT
	player.rotation.y = _yaw_to(CABIN_SPOT, CABIN_EXIT)
	player.head.position.y = STANDING_HEAD
	player.head.rotation.x = 0.0
	player.camera.make_current()
	godofredo = _make_godofredo()
	godofredo.position = GODOFREDO_SPOT
	_face(godofredo, CABIN_EXIT)
	speech = Speech.new()
	speech.name = "Speech"
	add_child(speech)
	speech.view_camera = player.camera
	speech.advanced.connect(func() -> void: _advanced = true)
	fade.color.a = 1.0
	_play.call_deferred()


## Coordenadas do RoomViewport para a interface mudam com a janela: o balão segue o mapa atual.
func _process(delta: float) -> void:
	speech.view_to_screen = room_view.get_global_transform_with_canvas()
	for actor: Node3D in walking.keys():
		var target: Vector3 = walking[actor]
		var flat := Vector3(target.x, actor.position.y, target.z)
		if actor == godofredo:
			_face(actor, flat)
		actor.position = actor.position.move_toward(flat, walk_speed * delta)
		if actor.position.is_equal_approx(flat):
			walking.erase(actor)
	_animate_godofredo(delta)


## Sem controle durante o epílogo: nada é repassado ao RoomViewport.
func _unhandled_input(_event: InputEvent) -> void:
	pass


func _set_beat(next: Beat) -> void:
	beat = next
	beat_changed.emit(next)


func _play() -> void:
	# Cabine do E3 chegando à recepção: clareia, a campainha toca e a porta abre.
	if not await _fade_to(0.0, fade_time):
		return
	var audio := get_node_or_null(^"/root/Audio")
	if audio:
		audio.play_sfx(ARRIVAL_SOUND, audio.ELEVADOR_VOLUME_DB)
	if _elevator.has_method("open"):
		_elevator.open()
	if not await _wait(door_wait):
		return
	_set_beat(Beat.LEAVING_CABIN)
	if not await _walk_player([CABIN_EXIT, TALK_SPOT]):
		return
	_set_beat(Beat.TALKING)
	await _turn_to(godofredo.position + Vector3.UP * GODOFREDO_HEAD)
	_face(godofredo, player.position)
	var lines: Array[String] = []
	if ending == Selector.Ending.GOOD:
		lines.assign(Texts.GOOD_EPILOGUE)
	else:
		lines.append(Texts.INTERMEDIATE_LINE)
	for line in lines:
		if not await _say(Texts.GODOFREDO, line, godofredo):
			return
	_set_beat(Beat.WALKING_OUT)
	var route: Array[Vector3] = [DOOR_APPROACH, DOOR]
	for marker in EXIT_MARKERS:
		route.append(room.to_local((_front_door.get_node(marker) as Node3D).global_position))
	# Godofredo vai na frente, um pouco ao lado; a jogadora o segue e a porta automática abre.
	if _front_door.has_method("open"):
		_front_door.open()
	var beside: Array[Vector3] = []
	for point in route:
		beside.append(point + GODOFREDO_SIDE)
	_walk_route(godofredo, beside)
	if not await _wait(0.8):
		return
	if not await _walk_player(route, true):
		return
	_set_beat(Beat.SCREEN)
	_show_screen()


## Leva a jogadora pelos pontos, com a câmera virando para o caminho. Com `fade_outside`, a tela
## escurece depois que ela passa a porta da frente (a rua é a cena de fuga). Falso: saiu da árvore.
func _walk_player(points: Array[Vector3], fade_outside: bool = false) -> bool:
	for point in points:
		var target := Vector3(point.x, player.position.y, point.z)
		await _turn_to(target + Vector3.UP * (STANDING_HEAD + 0.05), 0.35)
		walking[player] = target
		while walking.has(player) and is_inside_tree():
			if fade_outside and beat != Beat.OUTSIDE and player.position.z < DOOR.z - 0.3:
				_set_beat(Beat.OUTSIDE)
				_fade_to(1.0, outside_fade)
			await get_tree().process_frame
		if not is_inside_tree():
			return false
	if fade_outside and fade.color.a < 1.0:
		return await _until(func() -> bool: return fade.color.a >= 1.0, outside_fade + 0.5)
	return is_inside_tree()


## Godofredo segue a rota sozinho, ponto a ponto, sem esperar ninguém.
func _walk_route(actor: Node3D, points: Array[Vector3]) -> void:
	for point in points:
		walking[actor] = Vector3(point.x, actor.position.y, point.z)
		while walking.has(actor) and is_inside_tree():
			await get_tree().process_frame
		if not is_inside_tree():
			return


func _show_screen() -> void:
	speech.clear()
	screen = EndingScreen.new()
	screen.name = "EndingScreen"
	screen.staged_speech = true
	add_child(screen)
	screen.report_requested.connect(func(_ending: int) -> void: screen.continue_after_report())
	screen.finished.connect(_on_screen_finished)
	if screen.play(Selector.ESCAPED, geraldo_choice) != OK:
		push_error("Dia 5: final recusado: " + screen.error_message)


func _on_screen_finished(finished_ending: int) -> void:
	_set_beat(Beat.DONE)
	completed.emit(finished_ending)
	if navigate:
		Campaign.finish_day5(get_tree(), finished_ending)


func _make_godofredo() -> Node3D:
	var animation := PaperAnimation.new()
	animation.front_idle = load(GODOFREDO_FRAMES % ["front", "idle"])
	animation.front_walk_01 = load(GODOFREDO_FRAMES % ["front", "walk_01"])
	animation.front_walk_02 = load(GODOFREDO_FRAMES % ["front", "walk_02"])
	animation.back_idle = load(GODOFREDO_FRAMES % ["back", "idle"])
	animation.back_walk_01 = load(GODOFREDO_FRAMES % ["back", "walk_01"])
	animation.back_walk_02 = load(GODOFREDO_FRAMES % ["back", "walk_02"])
	animation.base_texture = animation.front_idle
	var actor := Node3D.new()
	actor.name = "Godofredo"
	var sprite := PaperSprite.new()
	sprite.name = "Sprite"
	sprite.pixel_size = 0.0075
	sprite.shaded = true
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.source_texture = animation.base_texture
	sprite.paper_animations = [animation]
	actor.add_child(sprite)
	# D5-CENA-2: luz de preenchimento à frente dele (+Z, para onde olha): de frente para a jogadora
	# fica bem iluminado (sem ela o plano sai preto no saguão); de costas, ao sair, fica na sombra.
	var light := OmniLight3D.new()
	light.name = "Luz"
	light.position = GODOFREDO_LIGHT
	light.light_color = Color(1.0, 0.92, 0.82)
	light.light_energy = 1.2
	light.omni_range = 3.0
	actor.add_child(light)
	room.add_child(actor)
	return actor


## O mesmo PAPER do Subsolo: o plano encara a câmera e o lado (frente/costas) vem da âncora.
func _animate_godofredo(delta: float) -> void:
	var camera: Camera3D = player.camera
	if godofredo == null or not camera.is_inside_tree():
		return
	var sprite: Sprite3D = godofredo.get_node("Sprite")
	var view: Vector3 = camera.global_position - godofredo.global_position
	var yaw: float = atan2(view.x, view.z)
	if godofredo.global_basis.z.dot(Vector3(view.x, 0.0, view.z)) < 0.0:
		yaw += PI
	sprite.global_rotation = Vector3(0.0, yaw, 0.0)
	if sprite.has_paper_animation():
		var speed: float = walk_speed if walking.has(godofredo) else 0.0
		sprite.update_paper_animation(delta, sprite.facing_camera(camera), speed)


## Fala no balão preso a `actor` até a jogadora avançar ou o tempo acabar. Falso: a cena saiu.
func _say(who: String, text: String, actor: Node3D) -> bool:
	speech.say(Lines.speaker_name(who), text, actor)
	_advanced = false
	if not await _until(func() -> bool: return _advanced, line_time + text.length() / 16.0):
		return false
	speech.say("", "")
	return true


## Vira o corpo (guinada) e a cabeça (inclinação) da jogadora para `point`, no espaço da sala.
func _turn_to(point: Vector3, seconds: float = -1.0) -> void:
	var eye: Vector3 = player.position + Vector3.UP * (STANDING_HEAD + 0.05)
	var offset: Vector3 = point - eye
	var yaw: float = player.rotation.y + wrapf(_yaw_to(eye, point) - player.rotation.y, -PI, PI)
	var pitch: float = atan2(offset.y, Vector2(offset.x, offset.z).length())
	var tween := create_tween().set_parallel()
	var time: float = turn_time if seconds < 0.0 else seconds
	tween.tween_property(player, "rotation:y", yaw, time)
	tween.tween_property(player.head, "rotation:x", clampf(pitch, -0.6, 0.6), time)
	await tween.finished


## Guinada de quem olha para -Z, de `from` para `point`.
func _yaw_to(from: Vector3, point: Vector3) -> float:
	var offset: Vector3 = point - from
	return atan2(-offset.x, -offset.z)


func _face(actor: Node3D, point: Vector3) -> void:
	var offset: Vector3 = point - actor.position
	actor.rotation.y = atan2(offset.x, offset.z)


func _fade_to(alpha: float, seconds: float) -> bool:
	var tween := create_tween()
	tween.tween_property(fade, "color:a", alpha, seconds)
	await tween.finished
	return is_inside_tree()


func _wait(seconds: float) -> bool:
	return await _until(func() -> bool: return false, seconds)


## Espera `condition` ou, no máximo, `seconds`. Falso só se a cena saiu da árvore no meio.
## O tempo não corre com a árvore pausada (menu de pausa): o sinal process_frame segue chegando.
func _until(condition: Callable, seconds: float) -> bool:
	var elapsed := 0.0
	while elapsed < seconds and is_inside_tree() and not condition.call():
		await get_tree().process_frame
		if is_inside_tree() and not get_tree().paused:
			elapsed += get_process_delta_time()
	return is_inside_tree()
