extends SceneTree
## Menu urbano real com arquivos de campanha criados em diretório temporário.

enum Intro { AFTER_PROLOGUE, SKIPPED, FULL }

const Lines = preload("res://src/gameplay/reception_25d/scripts/story_lines.gd")
const Session = preload("res://src/gameplay/scripts/reception_session.gd")
const URBAN := "res://src/ui/menus/scenes/menu_urban_blockout.tscn"
const PROLOGUE := "res://src/gameplay/prologue/prologue.tscn"
const TUTORIAL := "res://src/gameplay/reception_25d/scenes/tutorial_3d.tscn"
const SCRIPT := "res://tests/campaign_saves/urban_save_integration_test.gd"

class PendingCleanupStore extends CampaignSaveStore:
	func _cleanup_deleted_slot(_directory: DirAccess, _files: Array[String], _marker: String) -> Error:
		return ERR_FILE_CANT_WRITE

var _store: CampaignSaveStore
var _dir: String
var _menu: CanvasLayer
var _selection: Control
var _start: Button
var _row: HBoxContainer
var _checks := 0
var _failures := 0


func _initialize() -> void:
	# Os asserts comparam texto em português: pt_BR só nesta execução, sem gravar preferências.
	# Adiado: o _ready do Locale roda depois de _initialize e aplicaria o idioma salvo.
	root.get_node("Locale").call_deferred("apply_language", "pt_BR")
	call_deferred("_test")


func _test() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "--reopen":
		_dir = args[1]
		_store = CampaignSaveStore.new(_dir)
		await _open_menu()
		_open_selection()
		_check(_caption(1) == "Dia 1" and _caption(2) == "Novo jogo" and _caption(3) == "Tutorial",
			"novo processo lê progresso, exclusão e slot independente")
		_finish()
		return
	var temp := DirAccess.create_temp("elevator-urban-save-integration")
	if temp == null:
		quit(2)
		return
	_dir = temp.get_current_dir()
	_store = CampaignSaveStore.new(_dir)
	await _open_menu()
	_key(KEY_ENTER)
	_check(_selection.visible and not _start.is_visible_in_tree(),
		"Jogar substitui os comandos do menu")
	_check(root.gui_get_focus_owner() == _card(1).primary, "seletor recebe o foco")
	_check(_caption(1) == "Novo jogo" and _caption(2) == "Novo jogo" and _caption(3) == "Novo jogo",
		"lê três slots vazios do store")
	_key(KEY_ESCAPE)
	_check(not _selection.visible and root.gui_get_focus_owner() == _start,
		"Esc devolve foco para Jogar")
	_open_selection()
	var temp_save := _dir.path_join("slot_1.json.tmp")
	DirAccess.make_dir_absolute(temp_save)
	_key(KEY_ENTER)
	_check(_selection.visible and _feedback().contains("criar") and _caption(1) == "Novo jogo",
		"falha atômica de criação deixa o slot vazio e a seleção disponível")
	_check(_store.load_slot(1).status == CampaignSaveStore.Status.EMPTY, "nenhum prólogo órfão")
	DirAccess.remove_absolute(temp_save)
	await process_frame
	await _create_in_ui(1)
	_check(DirAccess.make_dir_absolute(temp_save) == OK, "bloqueia o avanço do tutorial")
	var tutorial := current_scene
	_check(_run().checkpoint == "tutorial" and tutorial.tutorial_mode,
		"pular o Prólogo grava o checkpoint e começa o tutorial")
	await _play_tutorial(Intro.AFTER_PROLOGUE)
	var save_error := tutorial.get_node_or_null("CampaignSaveError") as ConfirmationDialog
	_check(save_error != null, "avanço bloqueado oferece voltar ao menu")
	if save_error == null:
		_finish()
		return
	var before := _bytes(1)
	save_error.canceled.emit()
	await scene_changed
	_check(current_scene.scene_file_path == URBAN and not _run().is_active()
		and _bytes(1) == before, "cancelar a gravação volta ao menu e preserva o tutorial")
	_check(DirAccess.remove_absolute(temp_save) == OK, "restaura escrita antes de continuar")
	await _bind_menu()
	_open_selection()
	_select(1)
	await scene_changed
	_check(DirAccess.make_dir_absolute(temp_save) == OK, "bloqueia o avanço do tutorial retomado")
	tutorial = current_scene
	_key(KEY_ESCAPE)
	_check(_run().checkpoint == "tutorial" and tutorial.tutorial_mode,
		"pular introdução preserva o checkpoint e começa o tutorial")
	await _play_tutorial(Intro.SKIPPED)
	save_error = tutorial.get_node_or_null("CampaignSaveError") as ConfirmationDialog
	_check(save_error != null, "avanço bloqueado do tutorial retomado oferece voltar ao menu")
	if save_error == null:
		_finish()
		return
	save_error.canceled.emit()
	await scene_changed
	_check(current_scene.scene_file_path == URBAN and not _run().is_active()
		and _bytes(1) == before, "cancelar de novo volta ao menu e preserva o tutorial")
	_check(DirAccess.remove_absolute(temp_save) == OK, "restaura escrita antes de concluir")
	await _bind_menu()
	_open_selection()
	_select(1)
	await scene_changed
	tutorial = current_scene
	var viewport := tutorial.get_node("RoomViewport")
	var camera := viewport.get_node("Room/ReceptionCamera")
	await _play_tutorial(Intro.FULL)
	_check(current_scene == tutorial and tutorial.get_node("RoomViewport") == viewport
		and viewport.get_node("Room/ReceptionCamera") == camera and _run().checkpoint == "day_1",
		"tutorial grava Dia 1 na mesma cena, viewport e câmera")
	await _play_day_one_opening()
	await _return_to_urban()
	_open_selection()
	_check(_caption(1) == "Dia 1", "reabertura lê o checkpoint real")
	_select(1)
	await scene_changed
	_check(_run().slot == 1 and _run().checkpoint == "day_1"
		and not current_scene.get("tutorial_mode"),
		"Continuar abre diretamente o Dia 1")
	_check(
		not root.get_node("MusicMenu").playing
			and root.get_node("Audio").current_track() == root.get_node("Audio").TRACK_DIA1E2,
		"música do menu encerra ao continuar (Dia 1 pede a sua faixa)"
	)
	await _play_day_one_opening()
	await _return_to_urban()
	for slot in [2, 3]:
		_open_selection()
		await _create_in_ui(slot)
		await _return_to_urban()
	await _delete_in_ui()
	await _reopen_process()
	await _special_states()
	await _existing_campaigns()
	_finish()


func _open_menu() -> void:
	var main: String = ProjectSettings.get_setting("application/run/main_scene")
	if main != URBAN or change_scene_to_file(main) != OK:
		_check(false, "entrada oficial deve abrir o menu urbano")
		_finish()
		return
	await scene_changed
	await _bind_menu()


func _bind_menu() -> void:
	_menu = current_scene.get_node("MainMenuInterface")
	_menu._store = _store
	_selection = _menu.get_node("SaveSelection")
	_row = _selection.get_node("Layout/Column/Elevators")
	_start = _menu.get_node("Overlay/SafeArea/Stack/Actions/Start")
	for frame in 120:
		if not _menu._loading:
			return
		await process_frame
	_check(false, "menu terminou de carregar")


func _play_tutorial(intro: Intro) -> void:
	var game := current_scene
	var narration: Array[String] = []
	var speeches: Array[String] = []
	var was_visible := false
	var appearances := 0
	var departures := 0
	var started_at_desk := false
	var boarded_e3 := false
	var opened_entrance := false
	var saved_early := false
	var marta = game.marta
	for frame in 3600:
		var narration_text: String = game.hud.narration_label.text
		if not narration_text.is_empty() and not narration.has(narration_text):
			narration.append(narration_text)
		var visible_now: bool = marta.ground.visible
		if visible_now and not was_visible:
			appearances += 1
			started_at_desk = marta.ground.global_position.is_equal_approx(
				game.service_point.global_position
			) and not marta.movement.is_processing()
		if was_visible and not visible_now:
			departures += 1
			boarded_e3 = marta.cabin.name == "Elevator03" \
				and marta.is_in_cabin() \
				and marta.passenger_id in marta.cabin.occupants
		was_visible = visible_now
		if not game.tutorial_mode or game.has_node("CampaignSaveError"):
			break
		opened_entrance = opened_entrance or game._door.has_passage()
		saved_early = saved_early or _run().checkpoint != "tutorial"
		if marta.paper.visible:
			var line: String = "".join(marta.paper.dialogue._pages)
			if not line.is_empty() and (speeches.is_empty() or speeches.back() != line):
				speeches.append(line)
		if frame % 8 == 0:
			_key(KEY_SPACE)
		await process_frame
	match intro:
		Intro.AFTER_PROLOGUE:
			_check(narration.is_empty(), "depois do Prólogo não há narração provisória")
		Intro.SKIPPED:
			_check(narration.is_empty(), "Esc pula a narração provisória")
		Intro.FULL:
			_check(narration == Lines.INTRO_NARRATION, "retomada do tutorial apresenta toda a introdução")
	# As duas primeiras falas já foram ditas pela Marta no Prólogo.
	var first_step := 2 if intro == Intro.AFTER_PROLOGUE else 0
	var expected := Lines.TUTORIAL.slice(first_step).map(func(step): return step[1])
	expected.append_array(Lines.DAY1_FAREWELL)
	_check(speeches == expected, "Marta apresenta todas as falas e a despedida em ordem: %s" % [speeches])
	_check(appearances == 1 and started_at_desk and not opened_entrance,
		"Marta aparece uma vez, já parada diante do balcão, sem passar pela entrada")
	_check(departures == 1 and boarded_e3 and marta.cabin.state == marta.cabin.State.CLOSED,
		"Marta embarca uma vez no E3 e a cabine fecha antes de concluir o tutorial")
	_check(not saved_early and game.find_child("BadgeRest", true, false) == null,
		"tutorial não publica progresso antecipado nem repõe o crachá")


func _play_day_one_opening() -> void:
	var game := current_scene
	var marta_reappeared := false
	var godofredo_spoke := false
	var queue_formed_during_intro := false
	var first_service := false
	for frame in 3600:
		marta_reappeared = marta_reappeared or game.marta.ground.visible
		if game.story.godofredo.paper.visible:
			godofredo_spoke = true
			queue_formed_during_intro = queue_formed_during_intro or game.waiting_line.front_is_ready()
		if game.session.state == Session.State.SERVING:
			first_service = true
			break
		if frame % 8 == 0:
			_key(KEY_SPACE)
		await process_frame
	_check(not marta_reappeared and godofredo_spoke and queue_formed_during_intro and first_service,
		"fila se forma durante a fala de Godofredo e primeiro atendimento começa sem reentrada de Marta")


func _return_to_urban() -> void:
	current_scene.get_node("Pause").go_to_main_menu()
	await scene_changed
	_check(current_scene.scene_file_path == URBAN and not _run().is_active(),
		"pausa de campanha urbana volta ao menu urbano e libera o slot")
	await _bind_menu()


func _open_selection() -> void:
	_start.pressed.emit()


func _create_in_ui(slot: int) -> void:
	var panel := _selection
	_select(slot)
	panel.slot_requested.emit(slot)
	panel.slot_requested.emit(slot % 3 + 1)
	await scene_changed
	var data: Dictionary = _store.load_slot(slot).data
	_check(current_scene.scene_file_path == PROLOGUE and _run().slot == slot
		and data.checkpoint == "prologue" and data.snapshots.size() == 1,
		"slot %d nasce no prólogo e abre o Prólogo" % slot)
	_check(_store.load_slot(slot).data.day_results.is_empty(), "campanha nova sem histórico")
	if slot == 1:
		_check(_store.load_slot(2).status == CampaignSaveStore.Status.EMPTY,
			"duplo acionamento e clique em outro slot não criam um segundo save")
	for frame in 10:
		await process_frame
	_check(_run().slot == slot, "a campanha não é apagada ao entrar no Prólogo")
	# PAUSA-2: Esc abre o menu de pausa; o pulo é o "Pular cena".
	_key(KEY_ESCAPE)
	current_scene.get_node("Pause").skip_button.pressed.emit()
	for frame in 600:
		if current_scene and current_scene.scene_file_path == TUTORIAL:
			break
		await process_frame
	data = _store.load_slot(slot).data
	_check(current_scene != null and current_scene.scene_file_path == TUTORIAL
		and _run().slot == slot and data.checkpoint == "tutorial" and data.snapshots.size() == 2,
		"slot %d abre tutorial com os dois snapshots publicados" % slot)


func _delete_in_ui() -> void:
	var first := _bytes(1)
	var second := _bytes(2)
	var third := _bytes(3)
	_open_selection()
	var card := _card(2)
	card.trash.pressed.emit()
	_check(card.confirming and root.gui_get_focus_owner() == card.cancel,
		"confirmação local começa em Cancelar")
	_select(3)
	_check(not _run().is_active(), "confirmação bloqueia os outros slots")
	_key(KEY_ESCAPE)
	_check(not card.confirming and _selection.visible and _bytes(2) == second,
		"Esc cancela sem apagar o save")
	card.trash.pressed.emit()
	DirAccess.make_dir_absolute(_dir.path_join("slot_2.json.tmp"))
	card.confirm.pressed.emit()
	_check(_bytes(2) == second and _caption(2) == "Tutorial" and _feedback().contains("excluir"),
		"falha de exclusão preserva o slot ocupado e informa o jogador")
	DirAccess.remove_absolute(_dir.path_join("slot_2.json.tmp"))
	await process_frame
	_menu._store = PendingCleanupStore.new(_dir)
	card.trash.pressed.emit()
	card.confirm.pressed.emit()
	_selection.delete_requested.emit(3)
	_check(_caption(2) == "Novo jogo" and _feedback().contains("pendente"),
		"marcador confirmado deixa slot vazio mesmo com limpeza pendente")
	_check(_store.load_slot(2).get("cleanup_pending", false) and _bytes(2) == second,
		"arquivo residual existe e fica invisível para o carregamento")
	_check(_bytes(1) == first and _bytes(3) == third, "exclusão afeta apenas o slot confirmado")


func _reopen_process() -> void:
	var output: Array = []
	var exit := OS.execute(OS.get_executable_path(), [
		"--headless", "--path", ProjectSettings.globalize_path("res://"),
		"-s", SCRIPT, "--", "--reopen", _dir,
	], output, true)
	_check(exit == 0 and "\n".join(output).contains("URBAN_SAVES_RESULT checks=1 failures=0"),
		"reabertura do processo preserva metadados: %s" % str(output))


func _special_states() -> void:
	await process_frame
	_menu._store = _store
	_check(_store.delete_slot(2).error == OK, "retoma limpeza do marcador")
	_check(_store.create_campaign(2).error == OK, "prepara save no prólogo")
	_key(KEY_ESCAPE)
	_open_selection()
	_check(_caption(2) == "Prólogo" and _detail(2).is_empty(), "save no prólogo é jogável")
	var prologue_bytes := _bytes(2)
	_select(2)
	await scene_changed
	_check(current_scene.scene_file_path == PROLOGUE and _run().slot == 2
		and _run().checkpoint == "prologue" and _bytes(2) == prologue_bytes,
		"continuar um save no prólogo reabre o Prólogo")
	change_scene_to_file(URBAN)
	await scene_changed
	_check(not _run().is_active() and _bytes(2) == prologue_bytes,
		"sair do Prólogo libera o slot e preserva o save")
	await _bind_menu()
	_check(_store.delete_slot(2).error == OK and _store.create_campaign(2, true).error == OK,
		"prepara etapa indisponível")
	for day in range(1, 5):
		var result := {} if day == 1 else {"day": day - 1}
		_check(_store.register_checkpoint(2, "day_%d" % day, result).error == OK,
			"avança o slot indisponível até o Dia %d" % day)
	_write(1, "{")
	_write(3, '{"version":2}')
	_open_selection()
	_check(_caption(1) == "Tutorial" and _detail(1) == "Backup recuperado",
		"backup jogável tem aviso no card")
	_check(_caption(2) == "Dia 4" and _detail(2) == "Etapa indisponível"
		and _caption(3) == "Versão incompatível", "distingue etapa indisponível e versão")
	_select(2)
	_select(3)
	_check(not _run().is_active() and _bytes(3) == '{"version":2}',
		"estados bloqueados preservam dados")
	_select(1)
	await scene_changed
	_check(_run().slot == 1 and _run().checkpoint == "tutorial",
		"continua usando checkpoint do backup")
	await _return_to_urban()
	# A criação pelo Prólogo faz duas gravações, então o slot já tem backup.
	DirAccess.remove_absolute(_slot_path(3) + ".bak")
	_check(not FileAccess.file_exists(_slot_path(3) + ".bak"), "prepara slot sem backup")
	_write(3, "{")
	_open_selection()
	_check(_caption(3) == "Save corrompido", "corrupção sem backup aparece no card")
	_select(3)
	_check(not _run().is_active() and _bytes(3) == "{", "save corrompido não é sobrescrito")
	_card(3).trash.pressed.emit()
	_card(3).confirm.pressed.emit()
	_check(_caption(3) == "Novo jogo" and not FileAccess.file_exists(_slot_path(3)),
		"exclusão explícita de save inválido atualiza o card")


func _existing_campaigns() -> void:
	await process_frame
	_check(_store.create_campaign(3, true).error == OK, "cria campanha depois de abrir a seleção")
	_check(_store.register_checkpoint(3, "day_1").error == OK, "prepara Dia 1")
	var day_one := {"day": 1, "report": {"served": 6}}
	_check(_store.register_checkpoint(3, "day_2", day_one).error == OK, "prepara Dia 2 com histórico")
	var before := _bytes(3)
	_select(3)
	_check(_caption(3) == "Dia 2" and _feedback().contains("mudou") and _bytes(3) == before
		and not _run().is_active(), "clique no antigo slot vazio atualiza sem abrir ou sobrescrever")
	await process_frame
	_select(3)
	await scene_changed
	_check(_run().checkpoint == "day_2" and _run().history() == [day_one]
		and root.get_node("CampaignState").totals().atendidos == 6,
		"continua Dia 2 e restaura o relatório")
	var credits := "res://src/ui/menus/scenes/end_screen.tscn"
	change_scene_to_file(credits)
	await scene_changed
	_check(not _run().is_active(), "tela final libera o slot")
	var back := current_scene.get_node("%Voltar") as LinkButton
	_key(KEY_ESCAPE)
	for frame in 240:
		if back.visible:
			break
		await process_frame
	_check(back.visible, "Esc conclui a exibição dos créditos")
	if not back.visible:
		return
	back.pressed.emit()
	await scene_changed
	_check(current_scene.scene_file_path == URBAN, "tela final retorna ao menu oficial")
	await _bind_menu()
	var transition := root.get_node("SceneTransition")
	if transition.is_busy():
		await transition.finished
	for day in range(2, 5):
		_check(_store.register_checkpoint(3, "day_%d" % (day + 1), {"day": day}).error == OK,
			"prepara avanço sintético do Dia %d" % day)
	_check(_store.complete_campaign(3, {"day": 5, "story": {"pursuit": "escaped"}}).error == OK,
		"prepara campanha concluída")
	_open_selection()
	before = _bytes(3)
	_select(3)
	var stages: Control = _menu.get_node("StageSelection")
	_check(_caption(3) == "Campanha concluída" and stages.visible and not _selection.visible
		and _menu._stage_slot == 3 and not _run().is_active() and _bytes(3) == before,
		"campanha concluída abre seletor do elevador 3 e preserva o save")


func _run() -> Node:
	return root.get_node("CampaignRun")


func _select(slot: int) -> void:
	_card(slot).primary.pressed.emit()


func _card(slot: int) -> Control:
	return _row.get_child(slot - 1)


func _caption(slot: int) -> String:
	return _card(slot).get_node("Content/Body/Display/Status/Text/Caption").text


func _detail(slot: int) -> String:
	return _card(slot).get_node("Content/Body/Display/Status/Text/Detail").text


func _feedback() -> String:
	return _selection.get_node("Layout/Column/Footer/Feedback").text


func _slot_path(slot: int) -> String:
	return _dir.path_join("slot_%d.json" % slot)


func _bytes(slot: int) -> String:
	return FileAccess.get_file_as_string(_slot_path(slot))


func _write(slot: int, contents: String) -> void:
	var file := FileAccess.open(_slot_path(slot), FileAccess.WRITE)
	file.store_string(contents)


func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		root.push_input(event, true)


func _check(ok: bool, description: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error(description)


func _finish() -> void:
	print("URBAN_SAVES_RESULT checks=%d failures=%d" % [_checks, _failures])
	quit(int(_failures > 0))
