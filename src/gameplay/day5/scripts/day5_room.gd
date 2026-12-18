extends Node3D
## Sala do Subsolo (roteiro v4.1, D5-04 a D5-06): discussão, resgate, pá e golpe.
## Filha do Subsolo: todas as posições são locais a ele. A sala só avança por `step`, que nunca
## retrocede; sair e voltar não reinicia nada. Termina em `chase_ready`; a perseguição fica em
## `day5_chaser.gd`, que move Boris e informa a velocidade dele em `boris_speed`.

## Emitido uma única vez, depois que o golpe termina e Marta está no chão.
signal chase_ready
signal step_changed(step: Step)
signal line_shown(speaker: String, text: String)

enum Step { WAITING, DISCUSSION, TIAO_LEAVING, RESCUE, SHOVEL, APPROACH, STRIKING, DONE }

const Lines := preload("res://src/gameplay/day5/scripts/day5_lines.gd")
## Sprint 45.4: o whoosh da pá (D08) soa nesta fração do golpe (a pá acelera no fim); o impacto
## (D07) no fim do golpe e a queda do corpo (D09) BODY_FALL_DELAY s depois.
const WHOOSH_AT := 0.55
const BODY_FALL_DELAY := 0.25
## Marta caída: o quadro de idle normal do perfil PAPER dela, deitado de costas no piso (sem
## billboard nem colisão), a 0,02 m do chão como as peças deitadas de body_parts_loader.gd.
const PaperAnimation := preload("res://src/gameplay/reception_25d/scripts/paper_animation.gd")
const MARTA_PAPER := preload("res://src/npcs/assets/marta/paper_animation.tres")
const MARTA_FLAT_HEIGHT := 0.02
## Interior da sala em XZ, local ao Subsolo. D5-CENA: alargada de 10 × 10 m para 11,5 × 13 m
## (paredes x 14–25,5, z 6,25–19,25); os atores ficam onde estavam.
const AREA := Rect2(14.2, 6.25, 11.3, 13.0)
## Godofredo sai pelo mesmo caminho da jogadora, até dentro da cabine do E3.
const ESCAPE_ROUTE: Array[Vector3] = [
	Vector3(19, 0, 16.4),
	Vector3(15.5, 0, 12.75),
	Vector3(13, 0, 12.75),
	Vector3(0, 0, 12.75),
	Vector3(0, 0, 1),
	Vector3(0, 0, -1.6),
]
## O último ponto fica dentro do vão da porta de serviço (parede x 25,5): Tião passa por ela.
const TIAO_ROUTE: Array[Vector3] = [Vector3(22.6, 0, 11.3), Vector3(25.85, 0, 10)]
## A porta de serviço começa a abrir quando Tião chega a esta distância (no chão) dela.
const SERVICE_DOOR_OPEN_RANGE := 1.7
## Porta da sala (por onde a jogadora entra), local ao Subsolo: referência das poses fixas.
const ROOM_ENTRANCE := Vector3(14.2, 0, 12.75)

@export_group("Falas")
@export_range(5.0, 120.0, 1.0, "suffix:car/s") var reading_speed: float = 16.0
@export_range(0.0, 5.0, 0.1, "suffix:s") var line_base_time: float = 1.2
@export_range(0.01, 2.0, 0.01) var pause_scale: float = 1.0
@export_group("Encenação")
## 1,723 m/s: a rota até dentro da porta ficou mais longa; a duração (4,82 s) é a de antes.
@export_range(0.5, 5.0, 0.001, "suffix:m/s") var tiao_speed: float = 1.723
@export_range(0.5, 10.0, 0.1, "suffix:m/s") var godofredo_speed: float = 4.0
@export_range(0.2, 3.0, 0.1, "suffix:s") var strike_time: float = 0.9
## Sem arquivo ainda: o som do golpe está pendente de produção.
@export var strike_sound: AudioStream
@export_group("Interações")
@export_range(0.5, 4.0, 0.1, "suffix:m") var rescue_range: float = 1.7
@export_range(0.5, 4.0, 0.1, "suffix:m") var shovel_range: float = 1.5
@export_range(0.5, 4.0, 0.1, "suffix:m") var strike_range: float = 1.6
## Meia-abertura do cone atrás de Marta em que o golpe é válido.
@export_range(15.0, 90.0, 1.0, "suffix:°") var strike_half_angle: float = 60.0
@export_group("Poses fixas")
## Não há quadros de perfil nem 3/4: Tião usa o quadro de frente parado, com o plano girado por
## este ângulo em relação à porta da sala (90° = de lado puro, invisível de lá).
@export_range(0.0, 85.0, 1.0, "suffix:°") var tiao_three_quarter_angle: float = 45.0
## D5-AJUSTES: Boris também usa o quadro de frente parado, com o plano girado por este ângulo da
## porta para o lado de Tião: de perfil/3/4, olhando para ele, sem ficar de costas para a jogadora.
@export_range(0.0, 85.0, 1.0, "suffix:°") var boris_three_quarter_angle: float = 55.0

var step: Step = Step.WAITING
## Velocidade de Boris na perseguição, para a animação de passos.
var boris_speed: float = 0.0
## Boris saiu da pose parada antes da perseguição (gatilho de proximidade, day5_chaser.gd).
var boris_alerted: bool = false

var _player: CharacterBody3D
var _hud: CanvasLayer
var _line: int = -1
var _line_left: float = 0.0
var _rescue_line_left: float = 0.0
var _tiao_waypoint: int = 0
var _godofredo_waypoint: int = 0
var _godofredo_fleeing: bool = false
var _strike_elapsed: float = 0.0
var _held_shovel: Node3D
## O balão mostra uma fala da sala (outras cenas, como os finais, usam o mesmo balão).
var _speaking: bool = false

@onready var marta: Node3D = $Marta
@onready var boris: Node3D = $Boris
@onready var tiao: Node3D = $Tiao
@onready var rodolfo: Node3D = $Rodolfo
@onready var godofredo: Node3D = $Godofredo
@onready var shovel: Node3D = $Pa
@onready var marta_down: Node3D = $MartaCaida
@onready var service_door: AnimatableBody3D = $PortaDeServico


func _ready() -> void:
	_build_marta_down()


func setup(player: CharacterBody3D, hud: CanvasLayer) -> void:
	_player = player
	_hud = hud
	service_door.open_sound = &"D05_ABRIR"
	service_door.close_sound = &"D05_FECHAR"
	_hud.speech.advanced.connect(_skip_line)


func player_inside() -> bool:
	var local: Vector3 = _player_local()
	return AREA.has_point(Vector2(local.x, local.z)) and absf(local.y) < 2.0


func can_interact() -> bool:
	if _player == null or boris_alerted or not is_visible_in_tree() or not player_inside():
		return false
	match step:
		Step.RESCUE:
			return _distance_to(godofredo) <= rescue_range
		Step.SHOVEL:
			return _distance_to(shovel) <= shovel_range
		Step.APPROACH:
			return is_behind_marta()
	return false


## Devolve true se havia uma interação válida e ela foi executada.
func interact() -> bool:
	if not can_interact():
		return false
	match step:
		Step.RESCUE:
			_free_godofredo()
		Step.SHOVEL:
			_take_shovel()
		Step.APPROACH:
			_strike_elapsed = 0.0
			_set_step(Step.STRIKING)
	return true


func is_behind_marta() -> bool:
	var offset: Vector3 = _player_local() - marta.position
	offset.y = 0.0
	var distance: float = offset.length()
	if distance < 0.01 or distance > strike_range:
		return false
	# A frente de um ator é o +Z da sua âncora.
	var behind: Vector3 = -marta.basis.z
	return offset.normalized().dot(behind) >= cos(deg_to_rad(strike_half_angle))


func _player_local() -> Vector3:
	return (get_parent() as Node3D).to_local(_player.global_position)


func _distance_to(target: Node3D) -> float:
	var offset: Vector3 = _player_local() - target.position
	return Vector2(offset.x, offset.z).length()


func _set_step(next: Step) -> void:
	step = next
	step_changed.emit(next)


func _physics_process(delta: float) -> void:
	if _player == null or not is_visible_in_tree():
		return
	# Boris viu a jogadora (day5_chaser.gd): a cena da sala para e o balão é dele.
	if boris_alerted:
		return
	match step:
		Step.WAITING:
			if player_inside():
				_set_step(Step.DISCUSSION)
				_show_line(0)
		# A cena espera a jogadora: fora da sala, a fala e a saída de Tião ficam suspensas.
		Step.DISCUSSION:
			if player_inside():
				_line_left -= delta
				if _line_left <= 0.0:
					_advance_discussion()
		Step.TIAO_LEAVING:
			if player_inside():
				_walk_tiao(delta)
		Step.STRIKING:
			var before := _strike_elapsed
			_strike_elapsed += delta
			if before < strike_time * WHOOSH_AT and _strike_elapsed >= strike_time * WHOOSH_AT:
				Audio.play_id(&"D08")
			if _held_shovel:
				var swing: float = minf(_strike_elapsed / strike_time, 1.0)
				_held_shovel.rotation.x = lerpf(0.6, -1.3, swing * swing)
			if _strike_elapsed >= strike_time:
				_finish_strike()
	if _godofredo_fleeing:
		_walk_godofredo(delta)
	if _rescue_line_left > 0.0:
		_rescue_line_left = maxf(_rescue_line_left - delta, 0.0)
	_refresh_speech()


func _process(delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null or not is_visible_in_tree():
		return
	for actor: Node3D in [marta, boris, tiao, rodolfo, godofredo]:
		if not actor.visible:
			continue
		var sprite: Sprite3D = actor.get_node("Sprite")
		if is_static(actor):
			_hold_pose(actor, sprite)
			continue
		var view: Vector3 = camera.global_position - actor.global_position
		var yaw: float = atan2(view.x, view.z)
		# Vista por trás, a câmera olha o verso do plano: é o que escolhe os quadros `back`.
		if actor.global_basis.z.dot(Vector3(view.x, 0.0, view.z)) < 0.0:
			yaw += PI
		sprite.global_rotation = Vector3(0.0, yaw, 0.0)
		if sprite.has_paper_animation():
			sprite.update_paper_animation(delta, sprite.facing_camera(camera), _speed_of(actor))


## Marta, Boris, Tião e Godofredo ficam parados, com quadro e orientação fixos, enquanto não se
## movem pela cena: Marta até o golpe, Tião até sair, Boris até a perseguição (ou o alarme)
## começar, Godofredo preso à parede até ser solto.
func is_static(actor: Node3D) -> bool:
	if actor == marta:
		return true
	if actor == godofredo:
		return not _godofredo_fleeing
	if actor == tiao:
		return step < Step.TIAO_LEAVING
	if actor == boris:
		return step < Step.DONE and not boris_alerted
	return false


## Guinada fixa do plano do sprite e se mostra o quadro de costas, no espaço do Subsolo.
## Marta: o plano olha para onde ela olha (para longe da porta), de costas para quem entra.
## Godofredo: preso à parede do fundo, o plano olha para onde ele olha (para dentro da sala).
## Boris: quadro de frente, girado `boris_three_quarter_angle` da porta para o lado de Tião (onde
## Tião está, ou por onde saiu).
## Tião: de frente para a porta, girado `tiao_three_quarter_angle` para o lado de Rodolfo.
func static_pose(actor: Node3D) -> Dictionary:
	if actor == marta:
		return {"yaw": marta.rotation.y, "back": true}
	if actor == godofredo:
		return {"yaw": godofredo.rotation.y, "back": false}
	if actor == boris:
		return {"yaw": _turned_yaw(boris, tiao.position, boris_three_quarter_angle), "back": false}
	return {"yaw": _turned_yaw(tiao, rodolfo.position, tiao_three_quarter_angle), "back": false}


## Guinada do plano voltado para a porta da sala, girado `degrees` para o lado de `target`.
func _turned_yaw(actor: Node3D, target: Vector3, degrees: float) -> float:
	var to_door: Vector3 = ROOM_ENTRANCE - actor.position
	var door_yaw: float = atan2(to_door.x, to_door.z)
	var to_target: Vector3 = target - actor.position
	var turn: float = signf(wrapf(atan2(to_target.x, to_target.z) - door_yaw, -PI, PI))
	return door_yaw + turn * deg_to_rad(degrees)


func _hold_pose(actor: Node3D, sprite: Sprite3D) -> void:
	var pose: Dictionary = static_pose(actor)
	var area_yaw: float = (get_parent() as Node3D).global_rotation.y
	sprite.global_rotation = Vector3(0.0, area_yaw + pose["yaw"], 0.0)
	if sprite.has_paper_animation():
		# Quadro parado do lado pedido, sem depender da câmera nem da velocidade.
		sprite.update_paper_animation(0.0, -1.0 if pose["back"] else 1.0, 0.0)


func _speed_of(actor: Node3D) -> float:
	if actor == tiao and step == Step.TIAO_LEAVING and player_inside():
		return tiao_speed
	if actor == godofredo and _godofredo_fleeing:
		return godofredo_speed
	if actor == boris:
		return boris_speed
	return 0.0


func _show_line(index: int) -> void:
	_line = index
	var entry: Dictionary = Lines.DISCUSSION[index]
	if entry.has("pause"):
		_line_left = float(entry["pause"]) * pause_scale
		if entry["cue"] == &"tiao_looks_at_rodolfo":
			_face(tiao, rodolfo.position)
		return
	var text: String = entry["text"]
	_line_left = line_base_time + text.length() / reading_speed
	line_shown.emit(entry["speaker"], text)


func _advance_discussion() -> void:
	if _line + 1 < Lines.DISCUSSION.size():
		_show_line(_line + 1)
		return
	_line = -1
	tiao.get_node("Body/CollisionShape3D").disabled = true
	_set_step(Step.TIAO_LEAVING)


## A fala atual no balão oficial, com o nome do falante.
func _refresh_speech() -> void:
	var entry: Dictionary = {}
	if _rescue_line_left > 0.0:
		entry = Lines.RESCUE
	elif step == Step.DISCUSSION and player_inside():
		entry = Lines.DISCUSSION[_line]
	if entry.has("text"):
		_hud.say(Lines.speaker_name(entry["speaker"]), entry["text"], actor_for(entry["speaker"]))
		_speaking = true
	elif _speaking:
		_hud.say("", "")
		_speaking = false


## O ator que diz a fala (nome do roteiro: MARTA, TIÃO, BORIS, GODOFREDO); o balão o segue.
func actor_for(script_speaker: String) -> Node3D:
	match script_speaker:
		"MARTA":
			return marta
		"TIÃO":
			return tiao
		"BORIS":
			return boris
		"GODOFREDO":
			return godofredo
	return null


## A jogadora avançou o balão (clique, Espaço ou →): a fala termina agora.
func _skip_line() -> void:
	if _rescue_line_left > 0.0:
		_rescue_line_left = 0.0
	elif step == Step.DISCUSSION and _line >= 0 and Lines.DISCUSSION[_line].has("text"):
		_line_left = 0.0


func _face(actor: Node3D, point: Vector3) -> void:
	var offset: Vector3 = point - actor.position
	actor.rotation.y = atan2(offset.x, offset.z)


func _walk_tiao(delta: float) -> void:
	var target: Vector3 = TIAO_ROUTE[_tiao_waypoint]
	_face(tiao, target)
	tiao.position = tiao.position.move_toward(target, tiao_speed * delta)
	if _flat_to_door(tiao.position) <= SERVICE_DOOR_OPEN_RANGE:
		service_door.open()
	if not tiao.position.is_equal_approx(target):
		return
	_tiao_waypoint += 1
	if _tiao_waypoint == TIAO_ROUTE.size():
		# Tião já passou pela porta (aberta ao se aproximar): some no vão e ela fecha atrás dele.
		tiao.hide()
		service_door.close()
		_set_step(Step.RESCUE)


func _flat_to_door(point: Vector3) -> float:
	return Vector2(point.x - service_door.position.x, point.z - service_door.position.z).length()


func _free_godofredo() -> void:
	var sprite: Sprite3D = godofredo.get_node("Sprite")
	sprite.apply_visit_texture(sprite.paper_animations[0].base_texture)
	godofredo.get_node("Amarras").hide()
	Audio.play_id_at(&"D12_CORRENTE", godofredo)
	_godofredo_fleeing = true
	var text: String = Lines.RESCUE["text"]
	_rescue_line_left = line_base_time + text.length() / reading_speed
	line_shown.emit(Lines.RESCUE["speaker"], text)
	_set_step(Step.SHOVEL)


func _walk_godofredo(delta: float) -> void:
	var target: Vector3 = ESCAPE_ROUTE[_godofredo_waypoint]
	_face(godofredo, target)
	godofredo.position = godofredo.position.move_toward(target, godofredo_speed * delta)
	if not godofredo.position.is_equal_approx(target):
		return
	_godofredo_waypoint += 1
	if _godofredo_waypoint == ESCAPE_ROUTE.size():
		_godofredo_fleeing = false
		godofredo.hide()


func _take_shovel() -> void:
	shovel.hide()
	_held_shovel = shovel.get_node("Modelo").duplicate()
	_held_shovel.name = "PaNaMao"
	_held_shovel.transform = Transform3D(Basis(Vector3.RIGHT, 0.6), Vector3(0.35, -0.55, -0.6))
	_player.camera.add_child(_held_shovel)
	_set_step(Step.APPROACH)


## Sprite deitado de Marta em `marta_down`. A âncora fica nos pés de Marta, girada para que o -Z
## dela (para onde a cabeça aponta ao deitar, -90° em X) seja a frente de Marta: ela cai para
## frente, golpeada por trás, com a cabeça no sentido da queda.
func _build_marta_down() -> void:
	var frame: PaperAnimation.Frame = MARTA_PAPER.frame(false, 0)
	if frame == null:
		return
	var sprite := Sprite3D.new()
	sprite.name = "Sprite"
	sprite.texture = frame.texture
	sprite.pixel_size = 0.0075
	sprite.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	sprite.shaded = true
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.rotation.x = -PI * 0.5
	# Deitado, a base visível do quadro (os pés) fica na origem e o corpo se estende para -Z.
	sprite.position = Vector3(0.0, MARTA_FLAT_HEIGHT, -frame.bottom_offset * sprite.pixel_size)
	marta_down.add_child(sprite)


func _lay_marta_down() -> void:
	marta_down.position = marta.position
	marta_down.rotation = Vector3(0.0, marta.rotation.y + PI, 0.0)
	marta_down.show()


func _body_fall() -> void:
	if is_instance_valid(marta_down) and marta_down.is_inside_tree():
		Audio.play_id_at(&"D09", marta_down)


func _finish_strike() -> void:
	if is_instance_valid(_held_shovel):
		_held_shovel.queue_free()
	_held_shovel = null
	marta.hide()
	marta.get_node("Body/CollisionShape3D").disabled = true
	_lay_marta_down()
	_face(boris, _player_local())
	if strike_sound:
		Audio.play_sfx(strike_sound)
	Audio.play_id_at(&"D07", marta_down)
	get_tree().create_timer(BODY_FALL_DELAY, false).timeout.connect(_body_fall)
	_set_step(Step.DONE)
	chase_ready.emit()
