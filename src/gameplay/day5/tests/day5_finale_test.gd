extends SceneTree
## Run with --headless --fixed-fps 60 --path <project>
##   -s res://src/gameplay/day5/tests/day5_finale_test.gd
## D5-FINAL, Parte C: os três finais encenados pela cena real do Dia 5, a partir dos sinais da
## perseguição. Captura (com X registrado: a captura tem precedência) → Boris em cena, preto, Game
## Over e "Tentar novamente", que reabre só a recepção do Dia 5 sem tocar no histórico. Fuga + S
## (-1) → sem polícia. Fuga + X → Geraldo uniformizado e dois policiais saem do E3 e ficam no
## Subsolo. D5-CENA: nas fugas a jogadora entra sozinha na cabine, a porta fecha, escurece e a cena
## troca para o epílogo na recepção (day5_epilogue.tscn): Godofredo fala lá, com a cena iluminada,
## e as telas finais vêm de lá. Sem registro, "S".

const Selector = preload("res://src/gameplay/day5/endings/day5_ending_selector.gd")
const Texts = preload("res://src/gameplay/day5/endings/day5_ending_texts.gd")
const Lines = preload("res://src/gameplay/day5/scripts/day5_lines.gd")
const DAY5 := "res://src/gameplay/day5/scenes/day5.tscn"
const RECEPTION := "res://src/gameplay/day5/scenes/day5_reception.tscn"
const EPILOGUE := "res://src/gameplay/day5/scenes/day5_epilogue.tscn"

var failures: int = 0
var checks: int = 0
var scene: Node3D
var finale: Node
var state: Node
var epilogue: Node
## Policiais em cena no Subsolo quando a porta do E3 fechou com a jogadora dentro.
var police_at_close: int = 0
var _finished: bool = false


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func _frames(count: int) -> void:
	for frame in count:
		await process_frame


func _space() -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_SPACE
		event.physical_keycode = KEY_SPACE
		event.pressed = pressed
		root.push_input(event)
	await _frames(2)


func _until(condition: Callable, frames: int = 900) -> bool:
	for frame in frames:
		if condition.call():
			return true
		await process_frame
	return condition.call()


func _run() -> void:
	TranslationServer.set_locale("pt_BR")
	state = root.get_node("CampaignState")
	await _choices()
	await _captured()
	await _escape_s()
	await _escape_x()
	state.reset()
	_check(_finished, "O cenário chegou ao fim")
	if is_instance_valid(current_scene):
		current_scene.queue_free()
	await _frames(5)
	print("DAY5_FINALE_RESULT checks=", checks, " failures=", failures)
	quit(1 if failures else 0)


func _open(choice: Variant) -> void:
	if is_instance_valid(current_scene):
		current_scene.free()
	epilogue = null
	state.reset()
	if choice != null:
		state.set_choice("geraldo_d4", choice)
	scene = load(DAY5).instantiate()
	root.add_child(scene)
	current_scene = scene
	finale = scene.get_node("Finale")
	finale.navigate = false
	finale.turn_time = 0.2
	finale.hold_time = 0.2
	finale.fade_time = 0.2
	finale.line_time = 30.0
	finale.walk_speed = 6.0
	await _frames(5)
	scene.start_in_subsolo()
	await _frames(5)
	scene.player.locked = true


## O balão do Subsolo (HUD) ou, depois da subida, o do epílogo na recepção.
func _speech() -> Node:
	if is_instance_valid(epilogue):
		return epilogue.speech
	return scene.hud.speech


func _balloon_name() -> String:
	return root.get_node("Dialogue").get_node("%NameLabel").text


## Espera a fala `text` no balão, confere o falante e avança com Espaço.
func _hear(who: String, text: String, label: String) -> void:
	_check(await _until(func() -> bool: return _speech().text == text), "Fala: " + label)
	_check(_balloon_name() == tr(who), "Falante %s: %s" % [who, label])
	for press in 6:
		if _speech().text != text:
			break
		await _space()
		await _frames(2)
	_check(_speech().text != text, "Espaço avança: " + label)


func _screen_text() -> String:
	var screen: CanvasLayer = epilogue.screen if is_instance_valid(epilogue) else finale.screen
	return screen._body.text if screen else ""


func _choices() -> void:
	state.reset()
	_check(finale_script().read_geraldo_choice(state) == "S", "Sem registro: S")
	for pair: Array in [[999, "X"], ["X", "X"], [-1, "S"], ["S", "S"]]:
		state.set_choice("geraldo_d4", pair[0])
		_check(finale_script().read_geraldo_choice(state) == pair[1], "Registro %s" % str(pair[0]))
	_check(finale_script().read_geraldo_choice(null) == "S", "Sem CampaignState: S")


func finale_script() -> GDScript:
	return load("res://src/gameplay/day5/scripts/day5_finale.gd")


func _captured() -> void:
	await _open(999)
	var started: Array[int] = []
	var retries: Array[int] = [0]
	finale.sequence_started.connect(func(e: int) -> void: started.append(e))
	finale.retry_requested.connect(func() -> void: retries[0] += 1)
	scene.chaser.captured.emit()
	_check(started == [Selector.Ending.BAD], "Captura com X → final ruim")
	scene.chaser.escaped.emit()
	_check(started.size() == 1, "Um só final por partida")
	var boris: Node3D = scene.room.boris
	await _frames(int(finale.turn_time * 60.0) + 4)
	var look: Vector3 = -scene.player.camera.global_basis.z
	var to_boris: Vector3 = boris.global_position - scene.player.global_position
	to_boris.y = 0.0
	_check(look.dot(to_boris.normalized()) > 0.9, "A câmera vira para Boris")
	_check(boris.visible, "Boris em cena")
	_check(await _until(func() -> bool: return finale.cover.color.a >= 0.99), "Escurece")
	_check(await _until(func() -> bool: return finale.screen != null), "Tela do final")
	_check(finale.screen.visible, "Game Over visível")
	_check(finale.screen._title.text == Texts.BAD_TITLE, "Título Game Over")
	_check(_screen_text() == Texts.BAD_MESSAGE, "Texto do final ruim")
	_check(finale.screen._retry.visible, "Botão Tentar novamente")
	_check(finale.screen._retry.text == Texts.RETRY_LABEL, "Rótulo do botão")
	var choices_before: Dictionary = state.choices.duplicate(true)
	await _until(func() -> bool: return not finale.screen.is_fading())
	finale.navigate = true
	finale.screen._retry.pressed.emit()
	_check(retries[0] == 1, "Tentar novamente pedido")
	_check(
		await _until(
			func() -> bool: return current_scene and current_scene.scene_file_path == RECEPTION, 900
		),
		"Reabre só a recepção do Dia 5"
	)
	_check(state.choices == choices_before, "Escolhas dos Dias 1–4 preservadas")
	await _frames(5)
	_check(current_scene.stage == 0, "Recomeça do início da recepção vazia")
	await _until(func() -> bool: return not root.get_node("SceneTransition").is_busy(), 600)


func _player_in_cabin(player: CharacterBody3D) -> bool:
	var at: Vector3 = scene.subsolo.to_local(player.global_position)
	return at.z < -1.2 and absf(at.x) < 0.6


## A jogadora entra sozinha na cabine do E3, a porta fecha, escurece e o epílogo abre na
## recepção (troca de cena real, com navigate). Devolve o epílogo, já sem navegação no fim.
func _ascend(expected: int) -> Node:
	var ascended: Array[int] = []
	finale.ascended.connect(func(e: int) -> void: ascended.append(e))
	var player: CharacterBody3D = scene.player
	_check(await _until(_player_in_cabin.bind(player)), "Jogadora entra na cabine do E3")
	var alone := true
	for officer: Node3D in finale.police:
		var at: Vector3 = scene.subsolo.to_local(officer.global_position)
		alone = alone and at.z > 0.0
	_check(alone, "Sobe sozinha (ninguém na cabine)")
	_check(await _until(func() -> bool: return scene.subsolo_door.is_closed()), "Porta do E3 fecha")
	police_at_close = finale.police.filter(
		func(o: Node3D) -> bool: return is_instance_valid(o) and o.is_visible_in_tree()
	).size()
	_check(await _until(func() -> bool: return finale.cover.color.a >= 0.99), "Escurece na subida")
	_check(await _until(func() -> bool: return ascended == [expected]), "Subiu (ascended)")
	_check(
		await _until(
			func() -> bool: return current_scene and current_scene.scene_file_path == EPILOGUE
		),
		"Troca para o epílogo na recepção"
	)
	epilogue = current_scene
	epilogue.navigate = false
	epilogue.walk_speed = 6.0
	epilogue.line_time = 30.0
	epilogue.door_wait = 0.2
	epilogue.outside_fade = 0.3
	_check(epilogue.ending == expected, "O epílogo recebe o final")
	return epilogue


func _escape_s() -> void:
	await _open(-1)
	finale.navigate = true
	scene.chaser.escaped.emit()
	_check(finale.ending == Selector.Ending.INTERMEDIATE, "Fuga + S → intermediário")
	_check(finale.police.is_empty(), "Sem polícia no intermediário")
	_check(scene.subsolo.find_child("Policial1", true, false) == null, "Nenhum policial")
	await _ascend(Selector.Ending.INTERMEDIATE)
	var done: Array[int] = []
	epilogue.completed.connect(func(e: int) -> void: done.append(e))
	await _hear("Godofredo", Texts.INTERMEDIATE_LINE, "Godofredo na recepção")
	var godofredo: Node3D = epilogue.godofredo
	_check(godofredo.visible and godofredo.is_inside_tree(), "Godofredo em cena na recepção")
	_check(await _until(func() -> bool: return epilogue.screen != null), "Tela do final")
	_check(
		await _until(func() -> bool: return _screen_text() == Texts.INTERMEDIATE_MESSAGE),
		"Texto final intermediário"
	)
	_check(epilogue.fade.color.a >= 0.99, "Corte para o preto (saída)")
	await _until(func() -> bool: return not epilogue.screen.is_fading())
	await _space()
	_check(
		await _until(func() -> bool: return done == [Selector.Ending.INTERMEDIATE]),
		"Segue para os créditos"
	)


func _escape_x() -> void:
	await _open("X")
	finale.navigate = true
	scene.chaser.escaped.emit()
	_check(finale.ending == Selector.Ending.GOOD, "Fuga + X → bom")
	await _hear("Geraldo", Texts.GOOD_POLICE[0], "Geraldo 1")
	_check(finale.police.size() == 3, "Geraldo e dois policiais")
	var paths: Array[String] = []
	var outside := true
	for officer: Node3D in finale.police:
		var sprite: Sprite3D = officer.get_node("Sprite")
		paths.append(sprite.paper_animations[0].resource_path)
		outside = outside and scene.subsolo.to_local(officer.global_position).z > 0.3
		_check(sprite.is_visible_in_tree(), "Policial visível: " + officer.name)
	_check(
		paths.any(func(p: String) -> bool: return p.contains("npc_police_1")), "Sprite npc_police_1"
	)
	_check(
		paths.any(func(p: String) -> bool: return p.contains("npc_police_2")), "Sprite npc_police_2"
	)
	_check(
		paths.any(func(p: String) -> bool: return p.contains("geraldo/police")),
		"Geraldo uniformizado"
	)
	_check(outside, "Saíram do E3 para o corredor")
	var spawn_ok := true
	for i in finale.police.size():
		var from: Vector3 = finale.POLICE[i]["from"]
		spawn_ok = spawn_ok and from.z < -0.2 and absf(from.x) < 1.1
	_check(spawn_ok, "Surgem dentro da cabine do E3")
	await _hear("Geraldo", Texts.GOOD_POLICE[1], "Geraldo 2")
	# D5-CENA: a polícia continua no Subsolo; o epílogo é na recepção, iluminada.
	await _ascend(Selector.Ending.GOOD)
	var done: Array[int] = []
	epilogue.completed.connect(func(e: int) -> void: done.append(e))
	for i in Texts.GOOD_EPILOGUE.size():
		_check(
			await _until(func() -> bool: return _speech().text == Texts.GOOD_EPILOGUE[i]),
			"Epílogo %d começa" % i
		)
		_check(
			epilogue.fade.color.a <= 0.01 and epilogue.godofredo.visible,
			"Epílogo %d na recepção iluminada, com Godofredo" % i
		)
		await _hear("Godofredo", Texts.GOOD_EPILOGUE[i], "Epílogo %d" % i)
	_check(police_at_close == 3, "A polícia continua no Subsolo quando a jogadora sobe")
	_check(await _until(func() -> bool: return epilogue.fade.color.a >= 0.99), "Corte para o preto")
	_check(
		await _until(func() -> bool: return _screen_text() == Texts.GOOD_MESSAGE), "Texto final bom"
	)
	_check(not epilogue.screen._retry.visible, "Sem retry na fuga")
	await _until(func() -> bool: return not epilogue.screen.is_fading())
	await _space()
	_check(
		await _until(func() -> bool: return done == [Selector.Ending.GOOD]),
		"Segue para os créditos"
	)
	_finished = true
