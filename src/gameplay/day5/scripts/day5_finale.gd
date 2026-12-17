extends Node
## Finais encenados do Dia 5 (roteiro v4.1, D5-FR, D5-FB, D5-FI), ligados aos sinais `captured` e
## `escaped` de day5.gd. A seleção é a do módulo de finais (Selector), sem mudança: a escolha do
## Geraldo vem do CampaignState ("geraldo_d4"; 999/"X" = X, -1/"S" = S) e, ausente, é "S".
##   Ruim: a câmera vira para Boris, escurece, Game Over e "Tentar novamente" (só o Dia 5).
##   Bom: Geraldo uniformizado e dois policiais surgem na cabine do E3 (aberta) e saem até ficar
##   entre a jogadora e Boris; Geraldo fala no balão; Godofredo surge na cabine do E3 e diz o
##   epílogo na cena iluminada; corte para o preto; mensagem final.
##   Intermediário: sem polícia; Godofredo, que fugiu para a cabine do E3, fala; preto; mensagem.
## A jogadora fica travada onde estava (contrato da perseguição): só a câmera vira.
## O relatório acumulado e a tela de créditos definitiva são da sprint 43: o relatório é pulado
## (report_requested → continue_after_report) e o destino é a cena de créditos existente.

## A encenação de um final começou. Emitido uma vez.
signal sequence_started(ending: int)
## Final ruim: a jogadora pediu para tentar o Dia 5 de novo.
signal retry_requested
## Final de fuga concluído: segue para os créditos.
signal completed(ending: int)

const EndingScreen := preload("res://src/gameplay/day5/endings/day5_ending.gd")
const Selector := preload("res://src/gameplay/day5/endings/day5_ending_selector.gd")
const Texts := preload("res://src/gameplay/day5/endings/day5_ending_texts.gd")
const Lines := preload("res://src/gameplay/day5/scripts/day5_lines.gd")
const PaperSprite := preload("res://src/gameplay/reception_25d/scripts/test_sprite.gd")
const Campaign := preload("res://src/gameplay/day5/scripts/day5_campaign.gd")
const DEFAULT_GERALDO := Selector.SENT_TO_S
## Policiais do final bom: nome, animação, textura parada, saída na cabine e parada no corredor,
## em coordenadas locais ao Subsolo. Geraldo vem no meio, à frente.
const POLICE: Array[Dictionary] = [
	{
		"name": "Geraldo",
		"animation": "res://src/npcs/assets/geraldo/police/paper_animation.tres",
		"texture": "res://src/npcs/assets/geraldo/police/front/idle.png",
		"from": Vector3(0.0, 0.0, -1.2),
		"to": Vector3(-0.2, 0.0, 1.9),
	},
	{
		"name": "Policial1",
		"animation": "res://src/npcs/assets/npc_police_1/paper_animation.tres",
		"texture": "res://src/npcs/assets/npc_police_1/front/idle.png",
		"from": Vector3(-0.45, 0.0, -1.8),
		"to": Vector3(-0.8, 0.0, 1.4),
	},
	{
		"name": "Policial2",
		"animation": "res://src/npcs/assets/npc_police_2/paper_animation.tres",
		"texture": "res://src/npcs/assets/npc_police_2/front/idle.png",
		"from": Vector3(0.45, 0.0, -1.8),
		"to": Vector3(0.35, 0.0, 2.5),
	},
]
## Godofredo na cabine do E3, no canto oposto ao da jogadora (x é espelhado).
const GODOFREDO_CABIN_SPOT := Vector3(-0.5, 0.0, -1.8)

@export_range(0.1, 3.0, 0.05, "suffix:s") var turn_time: float = 0.6
@export_range(0.0, 5.0, 0.1, "suffix:s") var hold_time: float = 1.0
@export_range(0.1, 3.0, 0.05, "suffix:s") var fade_time: float = 0.8
@export_range(0.5, 5.0, 0.1, "suffix:m/s") var walk_speed: float = 2.2
## Tempo máximo de cada fala no balão, além de 1 s por 16 letras; a jogadora pode adiantar.
@export_range(0.5, 10.0, 0.1, "suffix:s") var line_time: float = 2.0
## Trocar de cena no fim (créditos ou o Dia 5 de novo). Desligado nos testes.
@export var navigate: bool = true

var ending: int = Selector.Ending.NONE
var geraldo_choice: String = ""
var screen: CanvasLayer
var cover: ColorRect
var police: Array[Node3D] = []

var _day5: Node3D
var _advanced: bool = false
var _walking: Dictionary = {}


func _ready() -> void:
	_day5 = get_parent()
	_day5.captured.connect(_on_captured)
	_day5.escaped.connect(_on_escaped)
	var layer := CanvasLayer.new()
	layer.name = "FinaleCover"
	# Abaixo do balão (Dialogue, camada 10) e da tela do final (camada 50).
	layer.layer = 9
	add_child(layer)
	cover = ColorRect.new()
	cover.name = "Cover"
	cover.color = Color(0, 0, 0, 0)
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(cover)
	_hud().speech.advanced.connect(func() -> void: _advanced = true)


## A escolha do Geraldo registrada no Dia 4, como o seletor a espera ("S" ou "X"). Sem registro,
## o padrão "S" (pedido da integração, até o Dia 4 existir nesta branch).
static func read_geraldo_choice(state: Node) -> String:
	var value: Variant = null
	if state and state.has_method("get_choice"):
		value = state.get_choice("geraldo_d4")
	if value == null:
		return DEFAULT_GERALDO
	if (typeof(value) == TYPE_INT and value == 999) or str(value) == Selector.REFUSED_X:
		return Selector.REFUSED_X
	if (typeof(value) == TYPE_INT and value == -1) or str(value) == Selector.SENT_TO_S:
		return Selector.SENT_TO_S
	push_warning("Dia 5: escolha do Geraldo inesperada (%s); usando S" % str(value))
	return DEFAULT_GERALDO


func is_running() -> bool:
	return ending != Selector.Ending.NONE


func _begin(outcome: String) -> bool:
	if is_running():
		return false
	geraldo_choice = read_geraldo_choice(get_node_or_null(^"/root/CampaignState"))
	ending = Selector.select(outcome, geraldo_choice)["ending"]
	sequence_started.emit(ending)
	return true


func _on_captured() -> void:
	if not _begin(Selector.CAPTURED):
		return
	var boris: Node3D = _day5.room.boris
	await _turn_to(boris.global_position)
	if not await _wait(hold_time):
		return
	if not await _fade_cover(1.0):
		return
	_show_screen(Selector.CAPTURED)


func _on_escaped() -> void:
	if not _begin(Selector.ESCAPED):
		return
	if ending == Selector.Ending.GOOD:
		await _stage_police()
		if is_inside_tree():
			await _stage_epilogue()
	else:
		await _stage_godofredo()
	if not is_inside_tree():
		return
	if not await _fade_cover(1.0):
		return
	_show_screen(Selector.ESCAPED)


func _stage_police() -> void:
	await _turn_to(_subsolo_point(Vector3(0.0, 1.2, -1.3)))
	var boris_z: float = _local(_day5.room.boris.global_position).z
	var fade_in := create_tween().set_parallel()
	for entry: Dictionary in POLICE:
		var officer := _make_actor(entry)
		officer.position = entry["from"]
		var sprite: Sprite3D = officer.get_node("Sprite")
		sprite.modulate.a = 0.0
		fade_in.tween_property(sprite, "modulate:a", 1.0, fade_time)
		police.append(officer)
	await fade_in.finished
	if not is_inside_tree():
		return
	for i in police.size():
		var target: Vector3 = POLICE[i]["to"]
		# Param antes de Boris, sem atravessá-lo.
		target.z = minf(target.z, maxf(boris_z - 1.0, 0.6))
		_walking[police[i]] = target
	await _turn_to(_day5.room.boris.global_position)
	if not await _until(func() -> bool: return _walking.is_empty(), 8.0):
		return
	for officer in police:
		_face(officer, _local(_day5.room.boris.global_position))
	_face(_day5.room.boris, police[0].position)
	for line in Texts.GOOD_POLICE:
		if not await _say(Texts.GERALDO, line, police[0]):
			return


## Final bom: o epílogo de Godofredo na cena normal, com ele visível na cabine do E3.
func _stage_epilogue() -> void:
	var godofredo := await _show_godofredo()
	for line in Texts.GOOD_EPILOGUE:
		if not await _say(Texts.GODOFREDO, line, godofredo):
			return


func _stage_godofredo() -> void:
	var godofredo := await _show_godofredo()
	await _say(Texts.GODOFREDO, Texts.INTERMEDIATE_LINE, godofredo)


## Godofredo na cabine do E3, de frente para a jogadora, que vira a câmera para ele.
func _show_godofredo() -> Node3D:
	var godofredo: Node3D = _day5.room.godofredo
	var here: Vector3 = _local(_day5.player.global_position)
	var spot := GODOFREDO_CABIN_SPOT
	if here.x < 0.0:
		spot.x = -spot.x
	godofredo.position = spot
	godofredo.show()
	_face(godofredo, here)
	await _turn_to(_subsolo_point(spot + Vector3.UP * 1.4))
	return godofredo


func _make_actor(entry: Dictionary) -> Node3D:
	var actor := Node3D.new()
	actor.name = entry["name"]
	var sprite := PaperSprite.new()
	sprite.name = "Sprite"
	sprite.pixel_size = 0.0084
	sprite.shaded = true
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.source_texture = load(entry["texture"])
	sprite.paper_animations = [load(entry["animation"])]
	actor.add_child(sprite)
	_day5.subsolo.add_child(actor)
	return actor


func _process(delta: float) -> void:
	for actor: Node3D in _walking.keys():
		var target: Vector3 = _walking[actor]
		_face(actor, target)
		actor.position = actor.position.move_toward(target, walk_speed * delta)
		if actor.position.is_equal_approx(target):
			_walking.erase(actor)
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	for actor in police:
		var sprite: Sprite3D = actor.get_node("Sprite")
		var view: Vector3 = camera.global_position - actor.global_position
		var yaw: float = atan2(view.x, view.z)
		if actor.global_basis.z.dot(Vector3(view.x, 0.0, view.z)) < 0.0:
			yaw += PI
		sprite.global_rotation = Vector3(0.0, yaw, 0.0)
		if sprite.has_paper_animation():
			var speed: float = walk_speed if _walking.has(actor) else 0.0
			sprite.update_paper_animation(delta, sprite.facing_camera(camera), speed)


func _show_screen(outcome: String) -> void:
	screen = EndingScreen.new()
	screen.name = "EndingScreen"
	screen.staged_speech = true
	add_child(screen)
	screen.report_requested.connect(func(_ending: int) -> void: screen.continue_after_report())
	screen.finished.connect(_on_screen_finished)
	if screen.play(outcome, geraldo_choice) != OK:
		push_error("Dia 5: final recusado: " + screen.error_message)


func _on_screen_finished(finished_ending: int) -> void:
	if finished_ending == Selector.Ending.BAD:
		retry_requested.emit()
		if navigate:
			Campaign.retry_day5(get_tree())
		return
	completed.emit(finished_ending)
	if navigate:
		Campaign.finish_day5(get_tree(), finished_ending)


## Fala no balão oficial até a jogadora avançar ou o tempo da fala acabar. Falso: a cena saiu.
func _say(speaker: String, text: String, actor: Node3D = null) -> bool:
	_hud().say(Lines.speaker_name(speaker), text, actor)
	_advanced = false
	if not await _until(func() -> bool: return _advanced, line_time + text.length() / 16.0):
		return false
	_hud().say("", "")
	return true


func _turn_to(point: Vector3) -> void:
	var player: CharacterBody3D = _day5.player
	var tween := create_tween().set_parallel()
	tween.tween_property(
		player, "rotation:y", _yaw_towards(player.global_position, point), turn_time
	)
	tween.tween_property(player.head, "rotation:x", 0.0, turn_time)
	await tween.finished


## Guinada da jogadora (olha para -Z) de `from` para `point`, pelo menor giro.
func _yaw_towards(from: Vector3, point: Vector3) -> float:
	var offset: Vector3 = point - from
	var yaw: float = atan2(-offset.x, -offset.z)
	var current: float = _day5.player.rotation.y
	return current + wrapf(yaw - current, -PI, PI)


func _face(actor: Node3D, local_point: Vector3) -> void:
	var offset: Vector3 = local_point - actor.position
	actor.rotation.y = atan2(offset.x, offset.z)


func _fade_cover(alpha: float) -> bool:
	var tween := create_tween()
	tween.tween_property(cover, "color:a", alpha, fade_time)
	await tween.finished
	return is_inside_tree()


func _wait(seconds: float) -> bool:
	return await _until(func() -> bool: return false, seconds)


## Espera `condition` ou, no máximo, `seconds`. Falso só se a cena saiu da árvore no meio.
func _until(condition: Callable, seconds: float) -> bool:
	var elapsed := 0.0
	while elapsed < seconds and is_inside_tree() and not condition.call():
		await get_tree().process_frame
		elapsed += get_process_delta_time()
	return is_inside_tree()


## O HUD pelo caminho: as @onready de day5.gd ainda não existem no _ready dos filhos.
func _hud() -> CanvasLayer:
	return _day5.get_node(^"HUD") as CanvasLayer


func _subsolo_point(local_point: Vector3) -> Vector3:
	return _day5.subsolo.to_global(local_point)


func _local(global_point: Vector3) -> Vector3:
	return _day5.subsolo.to_local(global_point)
