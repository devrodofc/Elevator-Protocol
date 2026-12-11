extends SceneTree
## Exercises the real 3D campaign with isolated slots and scripted player input.

const Validator = preload("res://src/shared/scripts/rule_validator.gd")
const Session = preload("res://src/gameplay/scripts/reception_session.gd")
const LUCAS := "res://src/npcs/resources/birdTest.tres"
const SCRIPT := "res://tests/campaign_saves/campaign_flow_test.gd"

var _checks := 0
var _failures := 0
var _store: CampaignSaveStore
var _dir: String
var _run: Node


func _initialize() -> void:
	call_deferred("_test")


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error(message)


func _test() -> void:
	_run = root.get_node("CampaignRun")
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "--resume-day-two":
		var receipt: Dictionary = _run.continue_slot(1, CampaignSaveStore.new(args[1]))
		_check(receipt.error == OK, "segundo processo abre o Dia 2")
		await scene_changed
		_check(current_scene.session.day_number == 2 and current_scene.session.served_count == 0,
			"segundo processo começa do início do expediente")
		_finish()
		return
	var temp := DirAccess.create_temp("elevator-campaign-flow")
	if temp == null:
		quit(2)
		return
	_dir = temp.get_current_dir()
	_store = CampaignSaveStore.new(_dir)
	seed(4900)
	_check(_store.create_campaign(1).error == OK, "cria campanha no prólogo")
	_check(_run.continue_slot(1, _store).error == ERR_UNAVAILABLE, "prólogo indisponível preservado")
	_check(_store.load_slot(1).data.checkpoint == "prologue", "prólogo não é pulado implicitamente")
	_check(_run.start_development_tutorial(1, _store).error == OK, "abre tutorial de teste")
	await scene_changed
	_check(_store.load_slot(1).data.checkpoint == "tutorial", "tutorial já está salvo ao abrir")
	await _abandon(true)
	_check(await _resume(1, "tutorial"), "tutorial abandonado continua do início")
	var tutorial := current_scene
	var room := tutorial.get_node("RoomViewport")
	_check(await _drive_until(func(): return not current_scene.tutorial_mode), "tutorial concluído")
	_check(current_scene == tutorial and current_scene.get_node("RoomViewport") == room,
		"tutorial e Dia 1 compartilham cena e viewport")
	_check(not root.get_node("SceneTransition").is_busy(), "Dia 1 sem transição de tela")
	_check(_store.load_slot(1).data.checkpoint == "day_1", "Dia 1 salvo antes da introdução")
	_check(await _drive_until(func(): return current_scene.session.served_count > 0), "atende Dia 1")
	var before := _bytes(1)
	await _abandon()
	_check(_bytes(1) == before, "abandono do Dia 1 preserva o arquivo")
	await _verify_new_draw(410)
	await _abandon()
	await _verify_new_draw(825)
	var prior_scene := current_scene.get_instance_id()
	_check(await _drive_until(func(): return current_scene.get_instance_id() != prior_scene, true),
		"três erros acionam reinício real")
	_check(current_scene.session.served_count == 0 and current_scene.session.wrong_dispatches == 0,
		"nova tentativa começa com contadores zerados")
	_check(_bytes(1) == before, "reinício não grava resultados parciais")
	var block := _dir.path_join("slot_1.json.tmp")
	_check(DirAccess.make_dir_absolute(block) == OK, "prepara falha de gravação")
	_check(await _drive_until(func(): return current_scene.has_node("CampaignSaveError")),
		"falha de gravação é apresentada ao concluir Dia 1")
	_check(current_scene.get_node("CampaignSaveError").dialog_text.contains("temporário"),
		"falha vem do bloqueio injetado: " + current_scene.get_node("CampaignSaveError").dialog_text)
	_check(_bytes(1) == before and _run.checkpoint == "day_1", "falha mantém último checkpoint")
	_check(DirAccess.remove_absolute(block) == OK, "libera o caminho de gravação")
	current_scene.get_node("CampaignSaveError").confirmed.emit()
	_check(await _drive_until(func(): return current_scene.session.day_number == 2),
		"nova tentativa grava e abre o Dia 2")
	var first := _store.load_slot(1).data as Dictionary
	_check(first.day_results.size() == 1 and first.day_results[0].report.served > 0,
		"consolida dados da tentativa jogada uma vez")
	_check(first.day_results[0].story.has("lucas"), "registra atendimento real de Lucas do Dia 1")
	_verify_restart()
	var guest_announced := func(): return not current_scene.note._list.is_empty()
	_check(await _drive_until(guest_announced), "Dia 2 gera uma autorização telefônica")
	before = _bytes(1)
	await _abandon()
	_check(_bytes(1) == before, "abandono do Dia 2 preserva histórico")
	_check(await _resume(1, "day_2"), "retoma Dia 2")
	_check(current_scene.session.served_count == 0 and _run.history() == first.day_results,
		"retoma Dia 2 com histórico e contadores zerados")
	_check(current_scene.note._list.is_empty() and current_scene.story.guard.convidados.is_empty(),
		"autorização da tentativa anterior é descartada")
	var visitors: Array = first.day_results[0].story.get("basement_visitors", [])
	var names := visitors.map(func(visitor): return visitor.name)
	_check(not names.is_empty() and _victim_names() == names.slice(maxi(0, names.size() - 4)),
		"restaura nomes dos vultos efetivamente consolidados no Dia 1")
	_check(await _drive_until(guest_announced), "nova tentativa sorteia uma autorização")
	var reached_day_3 := await _drive_until(func(): return current_scene.session.day_number == 3)
	_check(reached_day_3, "Dia 2 conclui")
	if not reached_day_3:
		_finish()
		return
	var second: Dictionary = _store.load_slot(1).data
	_check(second.day_results.size() == 2 and second.day_results[0] == first.day_results[0],
		"Dia 2 acrescenta resultado sem alterar Dia 1")
	_check(second.day_results[1].story.has("lucas"), "registra atendimento real de Lucas do Dia 2")
	_check(await _drive_until(func(): return current_scene.session.served_count > 0), "atende Dia 3")
	before = _bytes(1)
	await _abandon()
	_check(_bytes(1) == before, "abandono do Dia 3 preserva histórico")
	_check(await _resume(1, "day_3"), "retoma Dia 3")
	_check(current_scene.session.served_count == 0 and _run.history() == second.day_results,
		"Dia 3 reabre com os dois resultados anteriores")
	var at_credits := func(): return current_scene.scene_file_path.ends_with("/end_screen.tscn")
	_check(await _drive_until(at_credits), "encerramento provisório abre os créditos existentes")
	var provisional: Dictionary = _store.load_slot(1).data
	_check(provisional.checkpoint == "day_4" and not provisional.completed,
		"Dia 3 prepara Dia 4 sem concluir campanha")
	_check(provisional.snapshots.size() == 6 and provisional.day_results.size() == 3,
		"snapshot e relatório do Dia 3 aparecem uma vez")
	_check(provisional.day_results[2].story.has("tiao"), "registra atendimento real de Tião")
	before = _bytes(1)
	_check(_run.continue_slot(1, _store).error == ERR_UNAVAILABLE and _bytes(1) == before,
		"Dia 4 indisponível preserva save")
	await _test_isolation()
	_finish()


func _resume(slot: int, checkpoint: String) -> bool:
	if _run.continue_slot(slot, _store).error != OK:
		return false
	await scene_changed
	return _run.checkpoint == checkpoint


func _abandon(tutorial := false) -> void:
	var transition := root.get_node("SceneTransition")
	if transition.is_busy():
		await transition.finished
	if tutorial:
		root.get_node("CheatMenu").go_to_menu()
	else:
		current_scene.get_node("Pause").go_to_main_menu()
	await scene_changed
	if transition.is_busy():
		await transition.finished
	_check(not _run.is_active() and current_scene.scene_file_path.ends_with("/menu.tscn"),
		"retorno ao menu libera a campanha em execução")


func _verify_new_draw(seed_value: int) -> void:
	var config := load("res://src/gameplay/schedules/day1.tres") as DayScheduleConfig
	seed(seed_value)
	var expected: Dictionary = config.montar_dia()
	seed(seed_value)
	_check(await _resume(1, "day_1"), "carrega uma nova tentativa do Dia 1")
	_check(_fingerprint(current_scene.session.queue_data) == _fingerprint(expected.fila),
		"nova tentativa refaz o sorteio com o estado RNG controlado")
	_check(current_scene.session.rules_today == expected.regras, "nova tentativa refaz as regras")
	var queue: Array = current_scene.session.queue_data
	var fixed := queue.filter(func(entry): return entry.get("fixo", false))
	_check(fixed.any(func(entry): return entry.visitor.resource_path == LUCAS),
		"mantém atendimento obrigatório de Lucas")


func _fingerprint(queue: Array) -> Array:
	return queue.map(func(entry): return [entry.nome, entry.dialogue.andar_desejado])


func _verify_restart() -> void:
	var output: Array = []
	var exit := OS.execute(OS.get_executable_path(), PackedStringArray([
		"--headless", "--fixed-fps", "60", "--path", ProjectSettings.globalize_path("res://"),
		"-s", SCRIPT, "--", "--resume-day-two", _dir,
	]), output, true)
	_check(exit == 0 and "\n".join(output).contains("CAMPAIGN_FLOW_RESULT checks=2 failures=0"),
		"reinício em outro processo: " + str(output))


func _test_isolation() -> void:
	var transition := root.get_node("SceneTransition")
	if transition.is_busy():
		await transition.finished
	var prior := _bytes(1)
	_check(_store.create_campaign(2).error == OK, "cria segundo slot")
	_check(_run.start_development_tutorial(2, _store).error == OK, "inicia campanha no segundo slot")
	await scene_changed
	_check(_run.slot == 2 and _run.history().is_empty() and _victim_names().is_empty(),
		"segundo slot recomeça sem históricos ou vítimas do primeiro")
	await _abandon(true)
	_check(_bytes(1) == prior, "alternar para slot 2 não escreve no slot 1")
	var bad_path := _dir.path_join("slot_3.json")
	_write_fixture(bad_path, "{")
	var bad: Dictionary = _run.continue_slot(3, _store)
	_check(bad.status == CampaignSaveStore.Status.CORRUPT, "slot corrompido preserva diagnóstico")
	_write_fixture(bad_path, '{"version":2}')
	var future: Dictionary = _run.continue_slot(3, _store)
	_check(future.status == CampaignSaveStore.Status.INCOMPATIBLE, "versão incompatível preservada")
	var second_path := _dir.path_join("slot_2.json")
	_check(_store.register_checkpoint(2, "day_1").error == OK, "prepara backup")
	_write_fixture(second_path, "{")
	var recovery: Dictionary = _run.continue_slot(2, _store)
	_check(recovery.status == CampaignSaveStore.Status.RECOVERED, "comunica recuperação do backup")
	await scene_changed
	_check(current_scene.tutorial_mode, "backup abre seu checkpoint original")
	await _abandon(true)
	_check(_store.register_checkpoint(1, "day_5", {"day": 4}).error == OK, "fixture do Dia 5")
	prior = _bytes(1)
	_check(_store.complete_campaign(1, {"day": 5, "story": {"pursuit": "captured"}}).error != OK
		and _bytes(1) == prior, "captura sintética preserva o Dia 5 e resultados anteriores")
	_check(_store.complete_campaign(1, {"day": 5, "story": {"pursuit": "escaped"}}).error == OK,
		"fuga sintética permite conclusão")


func _drive_until(done: Callable, wrong := false) -> bool:
	for step in 23000:
		if current_scene == null:
			await process_frame
			continue
		if done.call():
			return true
		if step % 8 == 0 and current_scene.scene_file_path != CampaignRun.MENU_SCENE:
			_press_space()
			var game = current_scene
			if game.get("story") and game.devices.ringing:
				game.devices.phone_clicked.emit()
			if game.get("desk") and game.session.state == Session.State.SERVING:
				var entry: Dictionary = game.visit_entry
				var floor := Validator.andar_esperado(
					entry.visitor, entry.dialogue, game.session.day_number,
					game.session.active_rules, entry
				)
				game.desk.select_floor((1 if floor != 1 else 2) if wrong else floor)
				game.desk.confirm_selection()
		await process_frame
	printerr("Tempo esgotado. Checkpoint: ", _run.checkpoint, ", cena: ", current_scene)
	if current_scene and current_scene.get("session"):
		printerr("Estágio: ", current_scene.stage, ", estado: ", current_scene.session.state,
			", atendidos: ", current_scene.session.served_count,
			", erros: ", current_scene.session.wrong_dispatches,
			", diálogo de save: ", current_scene.get_node_or_null("CampaignSaveError"))
	return false


func _press_space() -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_SPACE
		event.pressed = pressed
		root.push_input(event, true)


func _write_fixture(path: String, content: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(content)
	file.close()


func _victim_names() -> Array[String]:
	var director = load("res://src/gameplay/reception_25d/scripts/horror_director.gd")
	return director.victim_names


func _bytes(slot: int) -> String:
	return FileAccess.get_file_as_string(_dir.path_join("slot_%d.json" % slot))


func _finish() -> void:
	print("CAMPAIGN_FLOW_RESULT checks=%d failures=%d" % [_checks, _failures])
	quit(int(_failures > 0))
