extends SceneTree
## Campanhas sintéticas v1 e gameplay nas cenas de produção.

const SCRIPT := "res://tests/campaign_saves/campaign_replay_test.gd"
const URBAN := "res://src/ui/menus/scenes/menu_urban_blockout.tscn"
const Validator = preload("res://src/shared/scripts/rule_validator.gd")
const Session = preload("res://src/gameplay/scripts/reception_session.gd")

var _store := CampaignSaveStore.new()
var _dir := ProjectSettings.globalize_path(CampaignSaveStore.DEFAULT_DIRECTORY)
var _run: Node
var _state: Node
var _menu: CanvasLayer
var _stages: Control
var _saves: Control
var _initial: Dictionary
var _checks := 0
var _failures := 0


func _initialize() -> void:
	# Os asserts comparam texto em português: pt_BR só nesta execução, sem gravar preferências.
	# Adiado: o _ready do Locale roda depois de _initialize e aplicaria o idioma salvo.
	root.get_node("Locale").call_deferred("apply_language", "pt_BR")
	call_deferred("_execute")


func _execute() -> void:
	var isolated := OS.get_environment("ELEVATOR_REPLAY_QA_DIR").simplify_path()
	if isolated.is_empty() or not isolated.is_absolute_path() or isolated == "/" \
		or not _dir.begins_with(isolated.path_join("data") + "/"):
		printerr("Use um diretório novo de QA e XDG_DATA_HOME dentro dele. user:// = ", _dir)
		quit(2)
		return
	print("REPLAY_QA user:// = ", ProjectSettings.globalize_path("user://"))
	_run = root.get_node("CampaignRun")
	_state = root.get_node("CampaignState")
	var args := OS.get_cmdline_user_args()
	if args == PackedStringArray(["--reopen-after-replay"]):
		_check(await _open_urban(), "novo processo abre menu urbano")
		_check(not _stages.visible and not _saves.visible and not _run.is_active()
			and _state.snapshots.is_empty(), "novo processo começou sem sessão residual")
		_open_elevators()
		_check(_action(1) == "Selecionar etapa" and _action(2) == "Selecionar etapa"
			and _action(3) == "Continuar", "novo processo lê os estados originais dos três slots")
		_finish()
		return
	if args == PackedStringArray(["--quit-in-replay"]):
		_check(await _open_urban(), "processo filho abre o menu")
		_open_elevators()
		_check(await _select_slot(1), "processo filho abre seleção")
		_check(await _launch("day_2"), "processo filho entra no replay")
		_check(await _drive(func(): return current_scene.story._choices.has("lucas_d2"), 999),
			"processo filho fecha após escolher X")
		print("REPLAY_QUIT checks=%d failures=%d" % [_checks, _failures])
		if _failures == 0:
			current_scene.get_node("Pause").quit_game()
		else:
			quit(1)
		return
	if DirAccess.dir_exists_absolute(_dir):
		printerr("A pasta de saves de QA já existe. Crie outro diretório de QA para preparar fixtures.")
		quit(2)
		return
	for slot in [1, 2]:
		_seed_completed(slot, -1 if slot == 1 else 999)
	if args == PackedStringArray(["--prepare"]):
		_finish()
		return
	if args.size() == 2 and args[0] == "--capture":
		_done(await _capture(args[1]), "capturas")
		_finish()
		return
	if args == PackedStringArray(["--day-four"]):
		_check(await _open_urban(), "abre o menu para o replay do Dia 4")
		_open_elevators()
		_check(await _select_slot(1), "abre o seletor do slot original")
		_initial = _files()
		_done(await _day_four_replay(1), "replay do Dia 4")
	else:
		_done(await _test(), "integração")
	_finish()


func _seed_completed(slot: int, lucas: int) -> void:
	_check(_store.create_campaign(slot, true).error == OK, "fixture abre o tutorial")
	_check(_store.register_checkpoint(slot, "day_1").error == OK, "fixture abre o Dia 1")
	_check(_store.register_checkpoint(slot, "day_2", {
		"day": 1, "report": {"served": 6, "basement_dispatches": 1},
		"story": {"lucas": {"destination": -1, "outcome": "left_alive"}},
	}).error == OK, "fixture consolida o Dia 1")
	_check(_store.register_checkpoint(slot, "day_3", {
		"day": 2, "report": {"served": 10}, "story": {
			"choices": {"lucas_d2": lucas}, "uncertain_fate": lucas == -1,
			"lucas": {"decision": lucas, "outcome": "uncertain" if lucas == -1 else "left_alive"},
		},
	}).error == OK, "fixture consolida o Dia 2")
	_check(_store.register_checkpoint(slot, "day_4", {
		"day": 3, "report": {"served": 12}, "story": {"choices": {"tiao_d3": 999}},
	}).error == OK, "fixture consolida o Dia 3")
	_check(_store.register_checkpoint(slot, "day_5", {
		"day": 4, "report": {"served": 12}, "story": {"geraldo_d4": "X"},
	}).error == OK, "fixture consolida o Dia 4")
	_check(_store.complete_campaign(slot, {
		"day": 5, "story": {"pursuit": "escaped", "ending": "good"},
	}).error == OK, "fixture usa o contrato de conclusão v1")


func _test() -> bool:
	_check(await _open_urban(), "abre a cena urbana real")
	_open_elevators()
	_check(_action(3) == "Iniciar", "save vazio permite iniciar")
	_check(_store.create_campaign(3, true).error == OK, "fixture de progresso em outro slot")
	_check(_store.register_checkpoint(3, "day_1").error == OK, "outro slot possui backup")
	_key(KEY_ESCAPE)
	_open_elevators()
	_check(_action(1) == "Selecionar etapa" and _action(3) == "Continuar",
		"desbloqueio distingue progresso e conclusão")
	_check(_run.replay_stages(3, _store).error != OK, "progresso não permite abrir o seletor")
	_check(_run.start_replay(3, "day_1", _store).error != OK, "progresso não permite replay direto")
	# Simula um backup concluído recuperável, inclusive com a corrupção do principal.
	var recovered := _dir.path_join("slot_2.json")
	_write(recovered + ".bak", FileAccess.get_file_as_string(recovered))
	_write(recovered, "{")
	_initial = _files()
	_print_hashes("before")
	_check(_store.load_slot(2).status == CampaignSaveStore.Status.RECOVERED, "backup concluído")
	_check(await _select_slot(1), "duplo clique em Selecionar etapa abre um painel")
	await _check_panel()
	_check(_run.start_replay(1, "invalid", _store).error != OK, "API rejeita etapa indisponível")
	_check(_run.start_replay(1, "prologue", _store).error == ERR_UNAVAILABLE and not _run.is_active(),
		"API rejeita o replay do Prólogo")
	_stages.stage_requested.emit("prologue")
	_key(KEY_ESCAPE)
	_check(_stages.visible, "falha e Esc simultâneo preservam o painel")
	await process_frame
	_check(_stages.get_node("Center/Panel/Content/Feedback").text.contains("disponível"),
		"falha tem mensagem e libera nova tentativa")
	_key(KEY_ESCAPE)
	_check(_saves.visible and _saves.selected_slot == 1, "Esc volta ao elevador de origem")
	_key(KEY_ESCAPE)
	_check(_menu.get_node("Overlay").visible, "segundo Esc volta ao menu")
	_open_elevators()
	_check(await _select_slot(1), "reabre o seletor")
	_check(await _day_four_replay(1), "Dia 4 permite replay em ambas as rotas")
	_check(await _launch("tutorial"), "tutorial restaura o snapshot sem dias")
	_history([])
	_check(current_scene.tutorial_mode, "cena carrega o tutorial")
	_check(await _abandon(1), "tutorial permite pausa e abandono")
	_check(await _launch("tutorial"), "tutorial pode ser aberto novamente")
	_key(KEY_F)
	_check(await _in_selector(1), "pular tutorial retorna à seleção sem iniciar Dia 1")
	_check(await _launch("tutorial"), "abre tutorial para conclusão natural")
	_check(await _drive(func(): return _selector_open(1)), "tutorial completo volta sem abrir Dia 1")
	_integrity("tutorial concluído e pulado")
	_check(await _launch("day_1", true), "replay inicia Dia 1 diretamente após clique duplo")
	_history([])
	_check(await _complete_shift(1, 1), "Dia 1 exibe relatório e retorna")
	var schedule: DayScheduleConfig = _run.schedule_for_day(2)
	seed(483)
	var first_rules: Array = schedule.montar_dia().regras
	seed(483)
	_check(await _launch("day_2"), "replay inicia o Dia 2 a partir da campanha S")
	_check(current_scene.session.rules_today == first_rules, "replay refaz o sorteio real de regras")
	_history([1])
	_check(await _retry_shift(), "erro de gameplay restaura snapshot ao reiniciar")
	_check(await _complete_shift(1, 2, 999), "campanha S permite jogar e concluir na rota X")
	_check(await _select_other(2), "abre o elevador X a partir do backup")
	seed(254)
	var second_rules: Array = schedule.montar_dia().regras
	seed(254)
	_check(await _launch("day_2"), "replay inicia Dia 2 a partir da campanha X")
	_check(first_rules != second_rules and current_scene.session.rules_today == second_rules,
		"outra tentativa recebe uma combinação diferente de regras da agenda")
	_history([1])
	_check(await _complete_shift(2, 2, -1), "campanha X permite jogar e concluir na rota S")
	_check(await _launch("day_3"), "replay inicia o Dia 3 diretamente")
	_history([1, 2])
	_check(_state.get_choice("lucas_d2") == 999 and not _state.has_choice("tiao_d3"),
		"Dia 3 restaura Lucas X do original e exclui o Tião posterior")
	_check(await _dismiss_during_report(), "terceira advertência prevalece sobre relatório em replay")
	_history([1, 2])
	_integrity("demissão antes de confirmar o Dia 3")
	_check(await _complete_shift(2, 3), "Dia 3 volta ao seletor após relatório e encerramento")

	for slot in [1, 2]:
		var saved: Dictionary = _store.load_slot(slot).data
		var original := -1 if slot == 1 else 999
		_check(saved.completed and saved.day_results[1].story.choices.lucas_d2 == original,
			"o slot %d preservou a conclusão e a escolha original" % slot)
	_check(await _launch("day_2"), "abre replay para abandono depois de escolher")
	_check(await _drive(func(): return current_scene.story._choices.has("lucas_d2"), -1),
		"Lucas registra escolha provisória antes do abandono")
	_check(await _abandon(2), "menu de pausa descarta a escolha provisória")
	_verify_exit_process()
	_integrity("fim dos replays")
	_print_hashes("after")
	_check(await _invalid_on_return(), "origem invalidada durante o replay é revalidada no retorno")
	_check(await _invalid_origins(), "saves inválidos e snapshots rejeitados")
	_key(KEY_ESCAPE)
	_open_elevators()
	await process_frame
	_card(3).primary.pressed.emit()
	_check(await _until(func(): return _run.slot == 3 and current_scene != null),
		"outro slot continua normalmente após replay")
	_check(not _run.is_replay() and _state.snapshots.is_empty(), "campanha normal sem contaminação")
	_check(_store.register_checkpoint(3, "day_1").error == OK, "proteção de escrita foi liberada")
	return true


func _day_four_replay(slot: int) -> bool:
	for code in [-1, 999]:
		_check(await _launch("day_4"), "replay abre a agenda real do Dia 4")
		_history([1, 2, 3])
		_check(not _state.has_choice("geraldo_d4"), "snapshot do Dia 4 exclui a decisão posterior")
		_check(await _complete_shift(slot, 4, code), "Dia 4 volta ao seletor após a escolha %d" % code)
	_check(await _launch("day_5"), "replay abre a cena oficial do Dia 5")
	_check(_state.get_choice("geraldo_d4") == 999, "replay do Dia 5 recupera o X do save original")
	_check(await _abandon(slot), "replay do Dia 5 volta ao seletor")

	return _selector_open(slot)


func _check_panel() -> void:
	var tutorial := _button("tutorial")
	var back: Button = _stages.get_node("Center/Panel/Content/Back")
	_check(root.gui_get_focus_owner() == tutorial, "foco inicial no Tutorial")
	for entry in ["prologue"]:
		var locked := _button(entry)
		_check(locked.disabled and locked.focus_mode == Control.FOCUS_NONE
			and not locked.get_node("Status").text.is_empty(), "etapa bloqueada visível: " + entry)
		_click(locked.get_global_rect().get_center())
		_check(not _run.is_active(), "etapa bloqueada não recebe clique")
	for entry in ["day_4", "day_5"]:
		_check(not _button(entry).disabled, "etapa disponível: " + entry)
	_key(KEY_UP)
	_check(root.gui_get_focus_owner() == back, "seta ignora Prólogo bloqueado")
	_key(KEY_UP)
	_check(root.gui_get_focus_owner() == _button("day_5"), "seta alcança o Dia 5")
	_key(KEY_DOWN)
	_key(KEY_TAB)
	_check(root.gui_get_focus_owner() == tutorial, "Tab envolve o foco no painel")
	await process_frame
	var distinct := {}
	for button in [tutorial, back]:
		distinct.clear()
		for style in ["normal", "hover", "pressed", "disabled"]:
			var box := button.get_theme_stylebox(style) as StyleBoxFlat
			if box:
				distinct[box.bg_color] = true
		var focus := button.get_theme_stylebox("focus") as StyleBoxFlat
		_check(distinct.size() == 4 and focus != null and focus.border_width_top > 0,
			"superfícies e foco nativos em " + button.text)
	var position := tutorial.get_global_rect().get_center()
	_motion(position)
	await process_frame
	_check(tutorial.get_draw_mode() == BaseButton.DRAW_HOVER, "mouse ativa hover")
	_mouse(position, true)
	_check(tutorial.get_draw_mode() in [BaseButton.DRAW_PRESSED, BaseButton.DRAW_HOVER_PRESSED],
		"mouse ativa pressed na superfície")
	_motion(Vector2(8, 8))
	_mouse(Vector2(8, 8), false)
	_check(not _run.is_active(), "soltar fora cancela a ação")


func _retry_shift() -> bool:
	var original := current_scene.get_instance_id()
	var first: Array = _queue()
	var first_ids: Array = current_scene.session.queue_data.map(func(entry: Dictionary):
		return entry.visit_id)
	seed(9703)
	var restarted := await _drive(func(): return current_scene.get_instance_id() != original, -1, true)
	if not restarted:
		return false
	_history([1])
	_check(current_scene.session.served_count == 0 and current_scene.story._choices.is_empty(),
		"reinício descarta atendimentos e decisões")
	_check(_queue() != first, "reinício sorteia visitantes novamente")
	_check(current_scene.session.queue_data.all(func(entry: Dictionary) -> bool:
		return not entry.visit_id.is_empty() and entry.visit_id not in first_ids),
		"recomeço do replay já atribui novos IDs à fila")
	_check(current_scene.session.queue_data[-1].get("evento") == "lucas_d2",
		"recomeço preserva o visitante obrigatório")
	_integrity("reinício do Dia 2")
	return true


func _dismiss_during_report() -> bool:
	if not await _drive(func(): return current_scene.hud._report.visible):
		return false
	var scene := current_scene
	var original := scene.get_instance_id()
	var generation: int = scene.session.generation
	var mistakes: int = scene.session.wrong_dispatches
	var warnings: int = scene.story.warnings
	# Recreate a ring that started before the report, then resolve its expiry in the report frame.
	scene.devices.alarm_clicked.emit()
	scene.devices.alarm_clicked.emit()
	scene.story._ring({"caller": "Godofredo", "kind": "guest"})
	scene.story._process(scene.story.RING_TIMEOUT)
	scene.devices.alarm_clicked.emit()
	await process_frame
	_check(scene.story.warnings == warnings + 3 and scene.session.wrong_dispatches == mistakes,
		"alarme e telefone somam três advertências sem alterar erros nem admitir uma quarta")
	_check(not scene.hud._report.visible and scene.session.generation != generation,
		"demissão invalida a publicação e retira o relatório")
	if scene.stage != scene.Stage.FAILING:
		return false
	var reprimand := func() -> bool:
		return scene.hud._call_box.visible and scene.hud._call_title.text == "TELEFONE · Marta"
	_check(await _drive(reprimand), "Dia 3 apresenta a repreensão por telefone")
	_check(not scene.devices.ringing, "a repreensão final não toca nem expira")
	if not await _drive(func(): return current_scene.get_instance_id() != original):
		return false
	_check(_run.is_replay() and _run.checkpoint == "day_3", "reabre o mesmo dia em replay")
	_check(current_scene.story.warnings == 0 and current_scene.story.missed == 0
		and current_scene.session.served_count == 0, "reinício descarta a tentativa interrompida")
	return true


func _complete_shift(slot: int, day: int, lucas := -1) -> bool:
	if not await _drive(func(): return current_scene.hud._report.visible, lucas):
		return false
	var game := current_scene
	var result: Dictionary = game.story.day_result()
	_check(result.day == day and result.report.errors == 0, "relatório real do Dia %d" % day)
	if day == 2:
		var disappeared := "Desaparecidos no elevador: %d%s\n" % [
			result.report.disappearances, " ?" if lucas == -1 else "",
		]
		_check(result.report.served == 10 and result.story.choices.lucas_d2 == lucas
			and result.story.uncertain_fate == (lucas == -1)
			and game.hud._report_text.text.contains(disappeared),
			"relatório real de Lucas corresponde à nova tentativa")
		_integrity("escolha temporária de Lucas %d" % lucas)
	if day == 4:
		_check(result.report.served == 12 and result.story.geraldo_d4 == ("S" if lucas == -1 else "X"),
			"relatório do Dia 4 preserva a nova escolha")
		_integrity("escolha temporária de Geraldo %d" % lucas)
	game.tree_exiting.connect(func() -> void:
		_check(_state.snapshots.has(day), "resultado consolidado temporariamente antes da saída")
		if day == 2:
			_check(_state.get_choice("lucas_d2") == lucas, "projeção temporária tem a nova escolha")
		if day == 4:
			_check(_state.get_choice("geraldo_d4") == lucas, "projeção temporária tem a escolha de Geraldo")
	)
	var returned := await _drive(func(): return _selector_open(slot), lucas)
	_check(_state.snapshots.is_empty() and _state.choices.is_empty(), "saída limpa CampaignState")
	_integrity("conclusão do Dia %d" % day)
	return returned


func _drive(done: Callable, lucas := -1, wrong := false) -> bool:
	for frame in 23000:
		if current_scene != null and done.call():
			return true
		if frame % 8 == 0 and current_scene and current_scene.get("hud"):
			_key(KEY_SPACE)
			var game = current_scene
			if game and game.get("story") and game.devices.ringing:
				game.devices.phone_clicked.emit()
			if game and game.session.state == Session.State.SERVING:
				var entry: Dictionary = game.visit_entry
				var floor := Validator.andar_esperado(
					entry.visitor, entry.dialogue, game.session.day_number, game.session.active_rules, entry
				)
				if entry.get("evento") in ["lucas_d2", "geraldo_d4"]:
					floor = lucas
				game.desk.select_floor((1 if floor != 1 else 2) if wrong else floor)
				game.desk.confirm_selection()
		await process_frame
	printerr("Tempo esgotado em ", _run.checkpoint, ", cena ", current_scene)
	if current_scene and current_scene.get("session"):
		printerr("Estágio ", current_scene.stage, ", estado ", current_scene.session.state,
			", atendidos ", current_scene.session.served_count, ", alertas ", current_scene.story.warnings)
	return false


func _invalid_origins() -> bool:
	# As alterações a seguir são intervenções da fixture, fora da comparação dos replays.
	var path := _dir.path_join("slot_1.json")
	var backup := path + ".bak"
	var data: Dictionary = _store.load_slot(1).data
	_write(backup, "{")
	_write(path, '{"version":2}')
	_key(KEY_ESCAPE)
	var incompatible: bool = _store.load_slot(1).status == CampaignSaveStore.Status.INCOMPATIBLE
	_check(_action(1).is_empty() and incompatible,
		"save incompatível está bloqueado")
	_write(path, "{")
	_key(KEY_ESCAPE)
	_open_elevators()
	_check(_action(1).is_empty() and _store.load_slot(1).status == CampaignSaveStore.Status.CORRUPT,
		"save corrompido está bloqueado")
	data.snapshots.pop_back()
	_write(path, JSON.stringify(data))
	_check(_run.replay_stages(1, _store).error != OK, "snapshot ausente invalida o JSON v1")
	data.snapshots.append({"checkpoint": "day_3", "entered_at": data.updated_at})
	_write(path, JSON.stringify(data))
	_check(_run.replay_stages(1, _store).error != OK, "snapshot incompatível invalida o JSON v1")
	_check(await _select_slot(2), "abre painel por um backup válido")
	_write(_dir.path_join("slot_2.json.bak"), "{")
	_stages.stage_requested.emit("day_1")
	_check(_saves.visible and not _stages.visible and _saves.selected_slot == 2,
		"invalidação durante a seleção volta aos elevadores")
	_check(_saves.get_node("Layout/Column/Footer/Feedback").text.contains("contexto"),
		"invalidação exibe mensagem de recuperação de contexto")
	await process_frame
	return true


func _invalid_on_return() -> bool:
	if not await _launch("day_1"):
		return false
	var name := "slot_2.json.bak"
	var path := _dir.path_join(name)
	_write(path, "{")
	_key(KEY_ESCAPE)
	current_scene.get_node("Pause").main_menu_button.pressed.emit()
	var returned := await _until(func(): return _bind_menu() and not _menu._loading)
	_check(returned and _saves.visible and not _stages.visible and _saves.selected_slot == 2,
		"retorno para origem inválida abre os elevadores com seu foco")
	_check(_saves.get_node("Layout/Column/Footer/Feedback").text.contains("contexto"),
		"retorno para origem inválida informa o problema")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(_initial[name])
	file.close()
	_integrity("retorno com alteração externa revertida pela fixture")
	_key(KEY_ESCAPE)
	_open_elevators()
	return await _select_slot(2)


func _verify_exit_process() -> void:
	_check(_run_replay_process("--quit-in-replay", "REPLAY_QUIT checks=6 failures=0"),
		"encerra processo real com a tentativa ativa")
	_integrity("encerramento do processo")
	_check(_run_replay_process("--reopen-after-replay", "CAMPAIGN_REPLAY_RESULT checks=3 failures=0"),
		"novo processo mostra o menu inicial e os três saves originais")
	_integrity("reabertura depois do processo que executou replay")


func _run_replay_process(mode: String, marker: String) -> bool:
	var output: Array = []
	var status := OS.execute(OS.get_executable_path(), [
		"--headless", "--fixed-fps", "60", "--path", ProjectSettings.globalize_path("res://"),
		"-s", SCRIPT, "--", mode,
	], output, true)
	var transcript := "\n".join(output)
	var passed := (
		status == 0 and transcript.contains(marker) and not transcript.contains("SCRIPT ERROR")
	)
	if not passed:
		printerr(transcript)
	return passed


func _history(days: Array) -> void:
	_check(_run.is_replay() and _run.slot == 0 and _state.snapshots.keys() == days,
		"replay usa apenas os relatórios prévios: %s" % str(days))
	_check(_state.facts_for_day(4).is_empty() and _state.facts_for_day(5).is_empty(),
		"fatos futuros não aparecem")
	if days == [1]:
		_check(not _state.has_choice("lucas_d2") and _state.facts_for_day(1).has("lucas"),
			"Dia 2 começa antes da escolha de Lucas")
		var copy: Array = _run.history()
		copy[0].story.lucas.outcome = "mutado"
		_check(_run.history()[0].story.lucas.outcome == "left_alive", "histórico é cópia profunda")


func _launch(entry: String, mouse := false) -> bool:
	if not is_instance_valid(_stages):
		return false
	if mouse:
		var position := _button(entry).get_global_rect().get_center()
		_click(position)
		_click(position, true)
	else:
		_button(entry).grab_focus()
		_key(KEY_ENTER)
	_stages.stage_requested.emit(entry)
	_saves.slot_requested.emit(3)
	_key(KEY_ENTER, true)
	_key(KEY_ESCAPE)
	var loaded := await _until(func():
		return current_scene != null and (current_scene.get("hud") != null
			or (entry == "day_5" and current_scene.scene_file_path.ends_with("/day5_reception.tscn")))
	)
	_check(loaded and _run.checkpoint == entry, "Enter repetido e Esc preservam uma transição")
	_check(_store.create_campaign(3).error == ERR_UNAUTHORIZED
		and _store.register_checkpoint(1, "day_1").error == ERR_UNAUTHORIZED
		and _store.complete_campaign(2, {}).error == ERR_UNAUTHORIZED
		and _store.delete_slot(2).error == ERR_UNAUTHORIZED,
		"store bloqueia as quatro APIs de gravação durante replay")
	_integrity("carregamento de " + entry)
	return loaded and _run.checkpoint == entry


func _abandon(slot: int) -> bool:
	_key(KEY_ESCAPE)
	_check(paused and current_scene.get_node("Pause/Overlay").visible, "Esc abre a pausa")
	current_scene.get_node("Pause").main_menu_button.pressed.emit()
	var returned := await _in_selector(slot)
	_check(not paused and _state.snapshots.is_empty() and _state.choices.is_empty(),
		"abandono libera a pausa e limpa a projeção")
	_integrity("abandono")
	return returned


func _open_urban() -> bool:
	change_scene_to_file(URBAN)
	return await _until(func(): return _bind_menu() and not _menu._loading)


func _bind_menu() -> bool:
	if current_scene == null or current_scene.scene_file_path != URBAN:
		return false
	_menu = current_scene.get_node("MainMenuInterface")
	_stages = _menu.get_node("StageSelection")
	_saves = _menu.get_node("SaveSelection")
	return true


func _selector_open(slot: int) -> bool:
	return _bind_menu() and _stages.visible and _menu._stage_slot == slot and not _run.is_active()


func _in_selector(slot: int) -> bool:
	return await _until(func(): return _selector_open(slot))


func _until(predicate: Callable) -> bool:
	for frame in 150:
		if predicate.call():
			return true
		await process_frame
	return false


func _open_elevators() -> void:
	_key(KEY_ENTER)


func _select_slot(slot: int) -> bool:
	await process_frame
	var position: Vector2 = _card(slot).primary.get_global_rect().get_center()
	_click(position)
	_click(position, true)
	_key(KEY_ENTER, true)
	var opened: bool = _stages.visible and not _saves.visible and _menu._stage_slot == slot
	await process_frame
	return opened


func _select_other(slot: int) -> bool:
	_key(KEY_ESCAPE)
	return await _select_slot(slot)


func _button(entry: String) -> Button:
	return _stages.get_node("Center/Panel/Content/Stages/" + entry)


func _card(slot: int) -> Control:
	return _saves.get_node("Layout/Column/Elevators").get_child(slot - 1)


func _action(slot: int) -> String:
	return _card(slot).primary.get_node("Action").text


func _queue() -> Array:
	return current_scene.session.queue_data.map(func(entry): return entry.nome)


func _key(code: Key, repeat := false) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		event.echo = repeat
		root.push_input(event, true)


func _motion(position: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = position
	root.push_input(event, true)


func _mouse(position: Vector2, down: bool, double := false) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = position
	event.pressed = down
	event.double_click = double
	root.push_input(event, true)


func _click(position: Vector2, double := false) -> void:
	_motion(position)
	for down in [true, false]:
		_mouse(position, down, double)


func _files() -> Dictionary:
	var files := {}
	for name in DirAccess.get_files_at(_dir):
		files[name] = FileAccess.get_file_as_bytes(_dir.path_join(name))
	for directory in DirAccess.get_directories_at(_dir):
		files[directory + "/"] = true
	return files


func _print_hashes(phase: String) -> void:
	for name in DirAccess.get_files_at(_dir):
		var path := _dir.path_join(name)
		print("REPLAY_SHA256 %s %s %s" % [phase, name, FileAccess.get_sha256(path)])


func _integrity(scenario: String) -> void:
	if not _initial.is_empty():
		_check(_files() == _initial, "bytes e inventário preservados após " + scenario)


func _write(path: String, content: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(content)
	file.close()


func _capture(directory: String) -> bool:
	if DisplayServer.get_name() == "headless" or not await _open_urban():
		return false
	var before := _files()
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	for resolution in [Vector2i(640, 360), Vector2i(960, 540),
			Vector2i(1280, 720), Vector2i(1920, 1080)]:
		if DisplayServer.screen_get_size(root.current_screen) == resolution:
			root.mode = Window.MODE_EXCLUSIVE_FULLSCREEN
		else:
			root.size = resolution
		await _draw_frames(12)
		var name := "%dx%d" % [resolution.x, resolution.y]
		_open_elevators()
		if not await _capture_elevators(directory, resolution, name):
			return false
		if not await _select_slot(1):
			return false
		await _capture_stages(directory, resolution, name)
		_key(KEY_ESCAPE)
		_check(_saves.visible and root.gui_get_focus_owner() == _card(1).primary,
			"Esc retorna ao elevador de origem em " + name)
		_key(KEY_ESCAPE)
		_check(_menu.get_node("Overlay").visible and not _saves.visible and not _stages.visible,
			"Esc retorna ao menu urbano em " + name)
		_check(_files() == before, "navegação renderizada preserva os arquivos em " + name)
	return true


func _capture_elevators(directory: String, resolution: Vector2i, name: String) -> bool:
	await process_frame
	var previous := Rect2()
	for slot in range(1, CampaignSaveStore.SLOT_COUNT + 1):
		var card := _card(slot)
		var rect := card.get_global_rect()
		_check(root.get_visible_rect().encloses(rect) and not previous.intersects(rect),
			"cabine %d alinhada e contida em %s" % [slot, name])
		previous = rect
	_key(KEY_RIGHT)
	_check(root.gui_get_focus_owner() == _card(2).primary, "seta seleciona outra cabine em " + name)
	_key(KEY_LEFT)
	_check(root.gui_get_focus_owner() == _card(1).primary, "seta volta à cabine em " + name)
	await _draw_frames(36)
	_capture_frame(directory, "elevadores-" + name, resolution)
	var first := _card(1)
	_click(first.trash.get_global_rect().get_center())
	_check(first.confirming and root.gui_get_focus_owner() == first.cancel
		and _card(2).trash.disabled, "confirmar protege o foco e o outro slot em " + name)
	if not first.confirming:
		return false
	await _draw_frames(32)
	await _check_rendered_button(first.cancel, name)
	await _check_rendered_button(first.confirm, name)
	first.cancel.grab_focus()
	await _draw_frames(2)
	_capture_frame(directory, "confirmacao-" + name, resolution)
	_key(KEY_ESCAPE)
	_check(not first.confirming and root.gui_get_focus_owner() == first.trash,
		"Esc cancela a exclusão em " + name)
	return true


func _capture_stages(directory: String, resolution: Vector2i, name: String) -> void:
	var panel: Control = _stages.get_node("Center/Panel")
	_check(root.get_visible_rect().encloses(panel.get_global_rect()), "painel inteiro em " + name)
	var previous := Rect2()
	for entry in CampaignSaveStore.CHECKPOINTS:
		var button := _button(entry)
		var rect := button.get_global_rect()
		_check(panel.get_global_rect().encloses(rect) and not previous.intersects(rect),
			"etapa %s alinhada e contida em %s" % [entry, name])
		previous = rect
	_check(_button("prologue").disabled and not _button("day_4").disabled and not _button("day_5").disabled,
		"disponibilidade das etapas acompanha os checkpoints em " + name)
	var back: Button = _stages.get_node("Center/Panel/Content/Back")
	_key(KEY_UP)
	_check(root.gui_get_focus_owner() == back, "seta ignora Prólogo bloqueado em " + name)
	_key(KEY_TAB)
	_check(root.gui_get_focus_owner() == _button("tutorial"), "Tab circula entre ações em " + name)
	await _check_rendered_button(_button("tutorial"), name)
	await _check_rendered_button(back, name)
	_button("tutorial").grab_focus()
	await _draw_frames(2)
	_capture_frame(directory, "selecao-" + name, resolution)


func _check_rendered_button(button: Button, resolution: String) -> void:
	var position := button.get_global_rect().get_center()
	var fill := Vector2(5.0, button.size.y * 0.5)
	# O contorno de 1 px pode cair entre pixels físicos na escala de 1,5×.
	var edge: Array[Vector2] = [Vector2(5, -0.5), Vector2(5, 0.5), Vector2(5, 1.5)]
	var outside := Vector2(4, 4)
	button.release_focus()
	_motion(outside)
	await _draw_frames(2)
	var normal := _button_pixel(button, fill)
	var border := _button_pixels(button, edge)
	button.grab_focus()
	await _draw_frames(2)
	_check(button.has_focus() and border != _button_pixels(button, edge),
		"contorno de foco em %s · %s" % [button.text, resolution])
	_motion(position)
	await _draw_frames(2)
	var hovered := _button_pixel(button, fill)
	_mouse(position, true)
	await _draw_frames(2)
	var pressed := _button_pixel(button, fill)
	_motion(outside)
	_mouse(outside, false)
	button.disabled = true
	await _draw_frames(2)
	var disabled := _button_pixel(button, fill)
	button.disabled = false
	var fills := [normal, hovered, pressed, disabled]
	_check(fills.all(func(color: Color): return fills.count(color) == 1),
		"preenchimento normal, hover, pressed e disabled de %s em %s" % [button.text, resolution])


func _button_pixel(button: Button, offset: Vector2) -> Color:
	return _button_pixels(button, [offset])[0]


func _button_pixels(button: Button, offsets: Array[Vector2]) -> PackedColorArray:
	var image := root.get_texture().get_image()
	var origin := button.get_global_rect().position
	var scale := Vector2(image.get_size()) / root.get_visible_rect().size
	var pixels := PackedColorArray()
	for offset in offsets:
		pixels.append(image.get_pixelv(Vector2i((origin + offset) * scale)))
	return pixels


func _capture_frame(directory: String, name: String, resolution: Vector2i) -> void:
	var image := root.get_texture().get_image()
	_check(image.get_size() == resolution, "resolução efetiva de " + name)
	_check(image.save_png(directory.path_join(name + ".png")) == OK, "captura gravada de " + name)


func _draw_frames(count: int) -> void:
	for frame in count:
		await RenderingServer.frame_post_draw


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error(message)


func _done(result: Variant, label: String) -> void:
	_check(result == true, "cenário terminou: " + label)


func _finish() -> void:
	print("CAMPAIGN_REPLAY_RESULT checks=%d failures=%d" % [_checks, _failures])
	quit(int(_failures > 0))
