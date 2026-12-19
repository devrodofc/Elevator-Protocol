extends SceneTree
## Novo jogo -> Prólogo -> tutorial, nas cenas de produção e com slots em diretório temporário.
## godot --headless --fixed-fps 60 --path . -s res://tests/campaign_saves/campaign_prologue_test.gd

const Lines = preload("res://src/gameplay/reception_25d/scripts/story_lines.gd")
const PROLOGUE := "res://src/gameplay/prologue/prologue.tscn"
const TUTORIAL := "res://src/gameplay/reception_25d/scenes/tutorial_3d.tscn"
const GAME := "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
const URBAN := "res://src/ui/menus/scenes/menu_urban_blockout.tscn"
const AFTER_PROLOGUE := "res://src/gameplay/prologue/tutorial_after_prologue.gd"
const PLAIN := "res://src/gameplay/reception_25d/scripts/reception_3d.gd"
## O fade do Prólogo leva 36 quadros a 60 fps. Um corte direto cabe bem antes disso.
const CUT_FRAMES := 5

var _checks := 0
var _failures := 0
var _store: CampaignSaveStore
var _dir: String
var _run: Node


func _initialize() -> void:
	# Os asserts comparam texto em português: pt_BR só nesta execução, sem gravar preferências.
	# Adiado: o _ready do Locale roda depois de _initialize e aplicaria o idioma salvo.
	root.get_node("Locale").call_deferred("apply_language", "pt_BR")
	call_deferred("_test")


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error(message)


func _test() -> void:
	_run = root.get_node("CampaignRun")
	var temp := DirAccess.create_temp("elevator-campaign-prologue")
	if temp == null:
		quit(2)
		return
	_dir = temp.get_current_dir()
	_store = CampaignSaveStore.new(_dir)
	# Cada cenário devolve false se não puder continuar; isso conta como falha.
	_check(await _new_game_and_continue(), "cenário: novo jogo e continuar")
	_check(await _skip_to_tutorial(), "cenário: Esc até o Dia 1")
	_check(await _natural_end(), "cenário: fim natural")
	_check(await _skip_during_marta(), "cenário: Esc durante fala da Marta")
	_check(await _save_failure(), "cenário: falha de gravação no corte")
	_check(await _old_tutorial_save(), "cenário: save antigo no tutorial")
	_check(await _completed_save(), "cenário: save concluído e replay")
	_check(await _standalone(), "cenário: Prólogo solto")
	print("CAMPAIGN_PROLOGUE_RESULT checks=%d failures=%d" % [_checks, _failures])
	quit(int(_failures > 0))


func _new_game_and_continue() -> bool:
	_check(_run.start_new_campaign(1, _store).error == OK, "novo jogo aceita o slot vazio")
	var data: Dictionary = _store.load_slot(1).data
	_check(data.checkpoint == "prologue" and data.snapshots.size() == 1,
		"novo jogo nasce em prologue, com um único snapshot")
	if not await _wait_scene(PROLOGUE):
		_check(false, "novo jogo abre PROLOGUE_SCENE")
		return false
	_check(_run.PROLOGUE_SCENE == PROLOGUE, "PROLOGUE_SCENE aponta para o Prólogo novo")
	for frame in 10:
		await process_frame
	_check(_run.is_active() and _run.slot == 1 and _run.checkpoint == "prologue",
		"a campanha não é apagada ao entrar no Prólogo")
	_check(current_scene.cut_on_finish, "Prólogo de campanha termina em corte")
	var link := current_scene.get_node("CampaignLink")
	_check(link._requested and ResourceLoader.load_threaded_get_status(link.TUTORIAL_SCENE)
		!= ResourceLoader.THREAD_LOAD_INVALID_RESOURCE, "o tutorial é pré-carregado em paralelo")
	var before := _bytes(1)
	if not await _leave():
		return false
	_check(_bytes(1) == before, "sair durante o Prólogo preserva o save")
	_check(_run.is_checkpoint_available("prologue"), "o checkpoint prologue é jogável")
	_check(_run.continue_slot(1, _store).error == OK, "continuar aceita um save em prologue")
	if not await _wait_scene(PROLOGUE):
		_check(false, "continuar um save em prologue reabre o Prólogo")
		return false
	_check(_run.slot == 1 and _run.checkpoint == "prologue" and _bytes(1) == before,
		"reabrir o Prólogo não avança nem regrava o save")
	return true


func _skip_to_tutorial() -> bool:
	for frame in 90:
		await process_frame
	var prologue := current_scene
	var black := prologue.get_node("Overlay/Black") as ColorRect
	var alpha := [-1.0]
	prologue.prologue_finished.connect(func() -> void: alpha[0] = black.color.a)
	var alpha_before := black.color.a
	var transition := root.get_node("SceneTransition")
	# PAUSA-2: Esc abre o menu de pausa; o pulo é o "Pular cena" do menu.
	var pause := prologue.get_node("Pause") as CanvasLayer
	_key(KEY_ESCAPE)
	_check(paused and pause.overlay.visible and pause.skip_button.visible,
		"Esc no Prólogo abre a pausa com \"Pular cena\"")
	_check(not prologue._skipping, "Esc sozinho não pula o Prólogo")
	pause.skip_button.pressed.emit()
	_check(not paused, "\"Pular cena\" retoma antes de pular")
	var frames := await _frames_until_tutorial()
	_check(frames >= 0, "pular o Prólogo leva ao tutorial")
	if frames < 0:
		return false
	_check(alpha[0] >= 0.0 and alpha[0] <= alpha_before, "Esc não escurece a tela antes do corte")
	_check(not transition.is_busy(), "o corte não usa SceneTransition")
	_check(_store.load_slot(1).data.checkpoint == "tutorial" and _run.checkpoint == "tutorial",
		"pular o Prólogo grava o checkpoint tutorial")
	_check(_store.load_slot(1).data.snapshots.size() == 2, "o corte acrescenta um único snapshot")
	var game := current_scene
	_check(game.scene_file_path == TUTORIAL, "a variante assume o caminho oficial do tutorial")
	_check(game.get_script().resource_path == AFTER_PROLOGUE and game.tutorial_mode,
		"o corte abre a variante pós-Prólogo, em modo tutorial")
	_check(game._shift_scene_path() == GAME, "o reinício do turno continua indo à recepção")
	_check(not game.hud.narration.visible, "sem tela preta de narração após o Prólogo")
	_check(is_equal_approx(game.director.light_level, 1.0)
		and is_equal_approx(game.director.room_brightness(), 1.0), "a sala já chega iluminada")
	_check(game.marta.ground.visible and game.marta.ground.global_position.is_equal_approx(
		game.service_point.global_position), "Marta já chega no balcão")
	var camera: Camera3D = game.get_node("RoomViewport/Room/ReceptionCamera")
	_check(camera.position.is_equal_approx(Vector3(0.0, 1.62, 2.4)),
		"câmera do tutorial na posição final do Prólogo")
	_check(not game.director.breathing and camera.effect_rotation == Vector3.ZERO,
		"tutorial pós-Prólogo começa sem o balanço da câmera")
	var sway := [0.0]
	_key(KEY_ESCAPE)
	_check(paused, "Esc abre a pausa no tutorial pós-Prólogo")
	_check(not game.get_node("Pause").skip_button.visible, "tutorial sem \"Pular cena\"")
	_key(KEY_ESCAPE)
	_check(not paused, "Esc fecha a pausa no tutorial pós-Prólogo")

	# Fala da Marta no tutorial: não avança por tempo; clique no balão e Espaço avançam
	# (página seguinte ou fala seguinte).
	var speeches: Array[String] = []
	var paper: Node3D = game.marta.paper
	for frame in 600:
		if paper.visible:
			break
		await process_frame
	var states: Array[String] = [_speech_state(paper)]
	_check(paper.visible and not paper.dialogue._skip_hint.visible,
		"tutorial pós-Prólogo: o balão da Marta não mostra dica de avanço")
	_check(not game.hud.hint.visible, "tutorial pós-Prólogo: sem a dica de controles do HUD")
	for frame in 400:
		sway[0] = maxf(sway[0], camera.effect_rotation.length())
		await process_frame
	_check(paper.visible and _speech_state(paper) == states[0],
		"tutorial: a fala da Marta não avança por tempo")
	var room_view: Node2D = game.get_node("RoomView")
	_click(room_view.get_global_transform() * paper.camera.unproject_position(
		paper.paper.global_position))
	for frame in 3:
		await process_frame
	states.append(_speech_state(paper))
	_check(paper.visible and states[1] != states[0],
		"tutorial: clique no balão avança a fala da Marta")
	for frame in 600:
		if not paper.dialogue._is_typing():
			break
		await process_frame
	_key(KEY_SPACE)
	for frame in 3:
		await process_frame
	states.append(_speech_state(paper))
	_check(paper.visible and states[2] != states[1], "tutorial: Espaço avança a fala da Marta")
	for state in states:
		var line := state.get_slice("#", 0)
		if speeches.is_empty() or speeches.back() != line:
			speeches.append(line)
	var narrated := false
	for frame in 7200:
		if not game.tutorial_mode:
			break
		narrated = narrated or game.hud.narration.visible
		if game.tutorial_mode:
			sway[0] = maxf(sway[0], camera.effect_rotation.length())
		if game.marta.paper.visible:
			var line: String = "".join(game.marta.paper.dialogue._pages)
			if not line.is_empty() and (speeches.is_empty() or speeches.back() != line):
				speeches.append(line)
		if frame % 8 == 0:
			_key(KEY_SPACE)
		await process_frame
	var expected := Lines.TUTORIAL.slice(2).map(func(step): return step[1])
	expected.append_array(Lines.DAY1_FAREWELL)
	_check(not narrated, "a narração provisória não aparece em nenhum momento")
	_check(speeches == expected, "Marta continua da 3ª fala até a despedida: %s" % [speeches])
	_check(not game.tutorial_mode and current_scene == game and _run.checkpoint == "day_1",
		"o tutorial pós-Prólogo grava o Dia 1 e continua na mesma cena")
	_check(sway[0] == 0.0, "sem balanço da câmera durante todo o tutorial pós-Prólogo: %f" % sway[0])
	_check(not game.director.breathing, "o Dia 1 não religa o balanço da câmera (BREATHING_ENABLED)")
	_check(await _max_sway(camera, 240, 60) == 0.0, "o Dia 1 segue sem o balanço da câmera")
	return await _leave()


func _natural_end() -> bool:
	_check(_run.start_new_campaign(2, _store).error == OK, "novo jogo no slot 2")
	if not await _wait_scene(PROLOGUE):
		return false
	var prologue := current_scene
	prologue.time_scale = 100.0
	var black := prologue.get_node("Overlay/Black") as ColorRect
	var alpha := [-1.0]
	prologue.prologue_finished.connect(func() -> void: alpha[0] = black.color.a)
	# Legendas saem sozinhas até a Marta falar; o jogador dispensa os balões dela e os
	# pensamentos que vêm depois (Espaço).
	for frame in 12000:
		if alpha[0] >= 0.0:
			break
		if prologue._waits_for_player(prologue._line) and frame % 8 == 0:
			_key(KEY_SPACE)
		await process_frame
	_check(alpha[0] >= 0.0 and alpha[0] < 0.01, "o fim natural emite o sinal sem tela preta")
	if alpha[0] < 0.0:
		return false
	var frames := await _frames_until_tutorial()
	_check(frames >= 0 and frames <= CUT_FRAMES,
		"o corte acontece sem a espera de um fade: %d" % frames)
	_check(_store.load_slot(2).data.checkpoint == "tutorial" and _run.slot == 2,
		"terminar o Prólogo grava o checkpoint tutorial")
	return await _leave()


func _skip_during_marta() -> bool:
	_check(_store.delete_slot(2).error == OK, "libera o slot 2")
	_check(_run.start_new_campaign(2, _store).error == OK, "novo jogo no slot reutilizado")
	if not await _wait_scene(PROLOGUE):
		return false
	var prologue := current_scene
	prologue.time_scale = 40.0
	var marta: RefCounted = prologue.marta
	for frame in 12000:
		if marta.speaking:
			break
		await process_frame
	_check(marta.speaking, "Marta está falando quando o Esc chega")
	_skip_prologue(prologue)
	_check(not marta.speaking, "o corte encerra a fala em curso")
	_check(await _frames_until_tutorial() >= 0, "Esc durante a fala leva ao tutorial")
	# Dá tempo de o timer da fala interrompida disparar, já sem o Prólogo.
	for frame in 180:
		await process_frame
	_check(current_scene.scene_file_path == TUTORIAL, "o tutorial segue depois do timer antigo")
	return await _leave()


func _save_failure() -> bool:
	_check(_store.delete_slot(2).error == OK, "libera o slot 2 outra vez")
	_check(_run.start_new_campaign(2, _store).error == OK, "novo jogo para a falha de gravação")
	if not await _wait_scene(PROLOGUE):
		return false
	var prologue := current_scene
	for frame in 30:
		await process_frame
	var before := _bytes(2)
	var block := _dir.path_join("slot_2.json.tmp")
	_check(DirAccess.make_dir_absolute(block) == OK, "bloqueia a escrita no fim do Prólogo")
	_skip_prologue(prologue)
	var link := prologue.get_node("CampaignLink")
	for frame in 600:
		if link.has_node("CampaignSaveError"):
			break
		await process_frame
	_check(link.has_node("CampaignSaveError"), "falha de gravação oferece nova tentativa")
	_check(current_scene == prologue and _run.checkpoint == "prologue" and _bytes(2) == before,
		"falha de gravação mantém o Prólogo, o checkpoint e o arquivo")
	_check(DirAccess.remove_absolute(block) == OK, "libera a escrita")
	if not link.has_node("CampaignSaveError"):
		return false
	link.get_node("CampaignSaveError").confirmed.emit()
	_check(await _frames_until_tutorial() >= 0, "a nova tentativa abre o tutorial")
	_check(_store.load_slot(2).data.checkpoint == "tutorial", "a nova tentativa grava o tutorial")
	return await _leave()


func _old_tutorial_save() -> bool:
	_check(_store.create_campaign(3, true).error == OK, "prepara um save antigo em tutorial")
	var before := _bytes(3)
	_check(_run.continue_slot(3, _store).error == OK, "save antigo em tutorial continua")
	if not await _wait_scene(TUTORIAL):
		_check(false, "save antigo abre o tutorial")
		return false
	var game := current_scene
	_check(game.get_script().resource_path == AFTER_PROLOGUE and game.tutorial_mode,
		"save antigo usa a variante pós-Prólogo, como depois do corte")
	for frame in 30:
		await process_frame
	_check(not game.hud.narration.visible
		and game.hud.narration_label.text != Lines.INTRO_NARRATION[0],
		"save antigo não repete a introdução antiga")
	_check(_run.is_active() and _run.checkpoint == "tutorial", "save antigo mantém a campanha")
	var camera: Camera3D = game.get_node("RoomViewport/Room/ReceptionCamera")
	_check(not game.director.breathing and await _max_sway(camera, 0, 60) == 0.0,
		"o tutorial comum também fica sem o balanço da câmera")
	_check(_bytes(3) == before, "abrir o save antigo não o altera")
	return await _leave()


func _completed_save() -> bool:
	_check(_store.register_checkpoint(3, "day_1").error == OK, "fixture: Dia 1")
	for day in range(1, 5):
		_check(_store.register_checkpoint(3, "day_%d" % (day + 1), {"day": day}).error == OK,
			"fixture: consolida o Dia %d" % day)
	_check(_store.complete_campaign(3, {"day": 5, "story": {"pursuit": "escaped"}}).error == OK,
		"fixture: campanha concluída")
	var before := _bytes(3)
	_check(_run.continue_slot(3, _store).error == ERR_UNAVAILABLE, "save concluído não é continuado")
	var listed: Dictionary = _run.replay_stages(3, _store)
	_check(listed.error == OK, "save concluído lista as etapas")
	_check(not listed.stages.prologue.is_empty(), "o Prólogo continua bloqueado no replay")
	_check(listed.stages.tutorial.is_empty(), "o tutorial continua disponível no replay")
	_check(_run.start_replay(3, "prologue", _store).error == ERR_UNAVAILABLE and not _run.is_active(),
		"a API recusa o replay do Prólogo")
	_check(_bytes(3) == before, "consultar o save concluído não o altera")
	return true


func _standalone() -> bool:
	_check(change_scene_to_file(PROLOGUE) == OK, "abre o Prólogo solto")
	if not await _wait_scene(PROLOGUE):
		return false
	var prologue := current_scene
	_check(not _run.is_active() and not prologue.cut_on_finish,
		"sem campanha, o Prólogo não entra em modo de corte")
	var link := prologue.get_node("CampaignLink")
	_check(not link._requested and not prologue.prologue_finished.is_connected(link._enter_tutorial),
		"sem campanha, o controlador fica inerte")
	for frame in 30:
		await process_frame
	_skip_prologue(prologue)
	for frame in 180:
		if prologue.finished:
			break
		await process_frame
	var black := prologue.get_node("Overlay/Black") as ColorRect
	_check(prologue.finished and is_equal_approx(black.color.a, 1.0),
		"Prólogo solto ainda escurece antes de emitir o sinal")
	for frame in 30:
		await process_frame
	_check(current_scene == prologue, "Prólogo solto não troca de cena")
	return true


func _wait_scene(path: String) -> bool:
	for frame in 1200:
		if current_scene and current_scene.scene_file_path == path:
			return true
		await process_frame
	return false


## Maior balanço (effect_rotation) da câmera em `frames` quadros, depois de esperar `skip`.
func _max_sway(camera: Camera3D, skip: int, frames: int) -> float:
	for frame in skip:
		await process_frame
	var sway := 0.0
	for frame in frames:
		await process_frame
		sway = maxf(sway, camera.effect_rotation.length())
	return sway


## Quadros até o tutorial ser a cena atual, ou -1.
func _frames_until_tutorial() -> int:
	for frame in 600:
		if current_scene and current_scene.scene_file_path == TUTORIAL:
			return frame
		await process_frame
	return -1


func _leave() -> bool:
	for frame in 600:
		if not _run._transition_pending():
			break
		await process_frame
	change_scene_to_file(URBAN)
	var left := await _wait_scene(URBAN)
	_check(left and not _run.is_active(), "o menu libera a campanha em execução")
	for frame in 10:
		await process_frame
	return left


## PAUSA-2: o pulo do Prólogo é Esc (abre o menu de pausa) seguido de "Pular cena".
func _skip_prologue(prologue: Node) -> void:
	_key(KEY_ESCAPE)
	prologue.get_node("Pause").skip_button.pressed.emit()


func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)


## Fala no balão e página em que ela está, para notar o avanço de página ou de fala.
func _speech_state(paper: Node3D) -> String:
	return "%s#%d" % ["".join(paper.dialogue._pages), paper.dialogue._page]


func _click(at: Vector2) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = at
		event.global_position = at
		root.push_input(event, true)


func _bytes(slot: int) -> String:
	return FileAccess.get_file_as_string(_dir.path_join("slot_%d.json" % slot))
