extends SceneTree
## Exercises the real 3D campaign with isolated slots and scripted player input.

const Validator = preload("res://src/shared/scripts/rule_validator.gd")
const Session = preload("res://src/gameplay/scripts/reception_session.gd")
const LUCAS := "res://src/npcs/resources/birdTest.tres"
const DAY_ONE := "res://src/gameplay/schedules/campaign/campaign_day1.tres"
const DAY_TWO := "res://src/gameplay/schedules/campaign/campaign_day2.tres"
const DAY_THREE := "res://src/gameplay/schedules/day3.tres"
const DAY_FOUR := "res://src/gameplay/schedules/day4.tres"
const DAY_FIVE := "res://src/gameplay/day5/scenes/day5_reception.tscn"
const SCRIPT := "res://tests/campaign_saves/campaign_flow_test.gd"

var _checks := 0
var _failures := 0
var _store: CampaignSaveStore
var _dir: String
var _run: Node
var _state: Node
var _lucas_code := -1
var _ignore_marta_call := false
var _saw_return := false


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
	_state = root.get_node("CampaignState")
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "--resume-day-two":
		var receipt: Dictionary = _run.continue_slot(1, CampaignSaveStore.new(args[1]))
		_check(receipt.error == OK, "segundo processo abre o Dia 2")
		await scene_changed
		_check(current_scene.session.day_number == 2 and current_scene.session.served_count == 0,
			"segundo processo começa do início do expediente")
		_finish()
		return
	if args.size() == 3 and args[0] == "--resume-day-three":
		var receipt: Dictionary = _run.continue_slot(1, CampaignSaveStore.new(args[1]))
		_check(receipt.error == OK, "segundo processo abre o Dia 3")
		if receipt.error == OK:
			await scene_changed
			_check(_is_agenda(DAY_THREE), "segundo processo usa a agenda correta")
			_check(_state.get_choice("lucas_d2") == -1, "segundo processo restaura a escolha S")
			_check(_state.facts_for_day(2).uncertain_fate,
				"segundo processo restaura o destino incerto")
			_check(JSON.stringify(_state.totals()).sha256_text() == args[2],
				"outro processo reprojeta os mesmos totais")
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
	var prologue_bytes := _bytes(1)
	_check(_run.continue_slot(1, _store).error == OK, "continua um save no prólogo")
	await scene_changed
	_check(current_scene.scene_file_path == CampaignRun.PROLOGUE_SCENE and _run.slot == 1
		and _run.checkpoint == "prologue", "continuar reabre o Prólogo sem apagar a campanha")
	_check(_store.load_slot(1).data.checkpoint == "prologue", "prólogo não é pulado implicitamente")
	await _abandon(true)
	_check(_bytes(1) == prologue_bytes, "abandonar o Prólogo preserva o arquivo")
	_check(_run.start_development_tutorial(1, _store).error == OK, "abre tutorial de teste")
	await scene_changed
	_check(_store.load_slot(1).data.checkpoint == "tutorial", "tutorial já está salvo ao abrir")
	await _abandon(true)
	_check(await _resume(1, "tutorial"), "tutorial abandonado continua do início")
	var tutorial := current_scene
	var room := tutorial.get_node("RoomViewport")
	_check(tutorial.find_child("BadgeRest", true, false) == null, "tutorial funciona sem crachá no balcão")
	var block := _dir.path_join("slot_1.json.tmp")
	_check(DirAccess.make_dir_absolute(block) == OK, "bloqueia escrita na saída do tutorial")
	_check(await _drive_until(func(): return current_scene.has_node("CampaignSaveError")),
		"falha de tutorial oferece nova tentativa")
	_check(_run.checkpoint == "tutorial" and tutorial.tutorial_mode and not tutorial.get("story"),
		"falha de gravação mantém o tutorial sem iniciar o expediente")
	_check(not tutorial.get("returns") and _state.snapshots.is_empty(),
		"falha no tutorial não instala retornos nem publica resultados")
	_check(DirAccess.remove_absolute(block) == OK, "desbloqueia escrita do Dia 1")
	tutorial.get_node("CampaignSaveError").confirmed.emit()
	_check(await _drive_until(func(): return not current_scene.tutorial_mode), "tutorial concluído")
	_check(current_scene == tutorial and current_scene.get_node("RoomViewport") == room,
		"tutorial e Dia 1 compartilham cena e viewport")
	_check(not root.get_node("SceneTransition").is_busy(), "Dia 1 sem transição de tela")
	_check(_store.load_slot(1).data.checkpoint == "day_1", "Dia 1 salvo antes da introdução")
	_check(_is_agenda(DAY_ONE) and current_scene.returns.actor.cabin_name == "Elevator02",
		"tutorial monta agenda atualizada e um ator de retorno em E2")
	_check_no_badge(1)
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
	_check(_is_agenda(DAY_ONE), "reinício por erros usa a agenda da campanha")
	_check(current_scene.returns.is_idle() and current_scene.returns.pending.is_empty(),
		"reinício por erros começa sem retornos do expediente anterior")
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
	_check(_saw_return, "visitantes seguros voltam por E2 na campanha com slot")
	_check(first.day_results[0].report.served == 6
		and first.day_results[0].report.basement_dispatches == 1,
		"Dia 1 confirma seis atendimentos e o envio obrigatório de Lucas")
	_check(_is_agenda(DAY_TWO), "avanço escolhe a agenda atualizada do Dia 2")
	_check_no_badge(2)
	_verify_restart()
	var guest_announced := func(): return _book_shows_authorizations()
	_check(await _drive_until(guest_announced), "Dia 2 gera uma autorização telefônica")
	before = _bytes(1)
	await _abandon()
	_check(_bytes(1) == before, "abandono do Dia 2 preserva histórico")
	_check(await _resume(1, "day_2"), "retoma Dia 2")
	_check(current_scene.session.served_count == 0 and _run.history() == first.day_results,
		"retoma Dia 2 com histórico e contadores zerados")
	_check(not _book_shows_authorizations() and current_scene.story.guard.convidados.is_empty(),
		"autorização da tentativa anterior é descartada")
	var first_story: Dictionary = _state.facts_for_day(1)
	_check(first_story.lucas.outcome == "left_alive"
		and first.day_results[0].report.disappearances == 0 and _victim_names().is_empty(),
		"Dia 1 restaura saída viva de Lucas, sem vítimas nem vultos")
	_check(_state.snapshots[1].atendidos == 6 and not _state.has_choice("lucas_d2"),
		"Dia 2 começa só com relatório e fatos confirmados do Dia 1")
	await _verify_dismissal()
	_check(await _drive_until(guest_announced), "nova tentativa sorteia uma autorização")
	_check(DirAccess.make_dir_absolute(block) == OK, "bloqueia escrita após a decisão S")
	var prior_totals: Dictionary = _state.totals()
	var prior_day_1 := _bytes(1)
	_check(await _drive_until(func(): return current_scene.has_node("CampaignSaveError")),
		"falha ao publicar resultado de Lucas no Dia 2")
	var candidate: Dictionary = current_scene.story.day_result()
	_check(candidate.story.choices.lucas_d2 == -1 and candidate.story.uncertain_fate,
		"o resultado pendente contém decisão S e incerteza")
	_check(_state.totals() == prior_totals and not _state.has_choice("lucas_d2")
		and _run.checkpoint == "day_2" and _bytes(1) == prior_day_1,
		"falha não publica relatório, escolha, checkpoint nem altera o arquivo")
	_check(DirAccess.remove_absolute(block) == OK, "desbloqueia retry do Dia 2")
	current_scene.get_node("CampaignSaveError").confirmed.emit()
	var reached_day_3 := await _drive_until(func(): return current_scene.session.day_number == 3)
	_check(reached_day_3, "Dia 2 conclui")
	if not reached_day_3:
		_finish()
		return
	var second: Dictionary = _store.load_slot(1).data
	_check(second.day_results.size() == 2 and second.day_results[0] == first.day_results[0],
		"Dia 2 acrescenta resultado sem alterar Dia 1")
	_check(second.day_results[1].story.has("lucas"), "registra atendimento real de Lucas do Dia 2")
	var published: Variant = JSON.parse_string(JSON.stringify(second.day_results[1]))
	var expected: Variant = JSON.parse_string(JSON.stringify(candidate))
	_check(published == expected and _state.get_choice("lucas_d2") == -1,
		"retry publica o mesmo resultado uma única vez")
	_check(_state.snapshots[2].atendidos == 10 and _state.totals().atendidos == 16
		and _state.totals().incerto and _is_agenda(DAY_THREE),
		"relatórios acumulados e incerteza correspondem aos dois turnos")
	var totals: Dictionary = _state.totals()
	_check_no_badge(3)
	_verify_restart("--resume-day-three", [JSON.stringify(totals).sha256_text()], 5)
	_check(await _drive_until(func(): return current_scene.session.served_count > 0), "atende Dia 3")
	before = _bytes(1)
	await _abandon()
	_check(_bytes(1) == before, "abandono do Dia 3 preserva histórico")
	await _verify_lucas_refusal()
	_check(await _resume(1, "day_3"), "retoma Dia 3 após jogar outro slot")
	_check(_state.get_choice("lucas_d2") == -1 and _state.totals() == totals,
		"slot original recupera decisão, incerteza e totais")
	_check(_bytes(1) == before, "carregar e jogar outro slot preserva os bytes do primeiro")
	_check(current_scene.session.served_count == 0 and _run.history() == second.day_results,
		"Dia 3 reabre com os dois resultados anteriores")
	if not await _verify_day_three_save(block):
		_finish()
		return
	_check(await _drive_until(func(): return current_scene.get("session") and _is_agenda(DAY_FOUR)),
		"Dia 3 abre a agenda real do Dia 4")
	var saved: Dictionary = _store.load_slot(1).data
	_check(saved.checkpoint == "day_4" and not saved.completed, "Dia 3 avança sem concluir campanha")
	_check(saved.snapshots.size() == 6 and saved.day_results.size() == 3,
		"snapshot e relatório do Dia 3 aparecem uma vez")
	_check(saved.day_results[2].story.has("tiao"), "registra atendimento real de Tião")
	before = _bytes(1)
	await _abandon()
	_check(await _resume(1, "day_4"), "retomar salva reabre o Dia 4 real")
	_check(_is_agenda(DAY_FOUR) and _bytes(1) == before and _state.has_choice("tiao_d3"),
		"retomada preserva o save do Dia 4 e a escolha de Tião")
	_check(await _drive_until(func(): return current_scene.scene_file_path == DAY_FIVE),
		"relatório do Dia 4 abre a cena oficial do Dia 5")
	saved = _store.load_slot(1).data
	_check(saved.checkpoint == "day_5" and not saved.completed and saved.day_results.size() == 4,
		"Dia 4 grava o próximo checkpoint sem concluir a campanha")
	_check(saved.day_results[3].report.served == 12 and saved.day_results[3].story.geraldo_d4 == "X"
		and _state.get_choice("geraldo_d4") == 999, "o save e a cena do Dia 5 recebem a escolha X")
	before = _bytes(1)
	await _abandon()
	_check(await _resume(1, "day_5"), "retoma a cena do Dia 5 a partir do save")
	_check(current_scene.scene_file_path == DAY_FIVE and _state.get_choice("geraldo_d4") == 999
		and _bytes(1) == before, "retomar preserva a escolha X e os bytes do save")
	await _abandon()
	var other := CampaignSaveStore.new(_dir.path_join("geraldo-s"))
	_check(other.create_campaign(1, true).error == OK, "cria fixture separada para a rota S")
	_check(other.register_checkpoint(1, "day_1").error == OK, "fixture S entra no Dia 1")
	for i in range(1, 5):
		var story := {"geraldo_d4": "S"} if i == 4 else {}
		_check(other.register_checkpoint(1, "day_%d" % (i + 1), {"day": i, "story": story}).error == OK,
			"fixture S avança o Dia %d" % i)
	_check(_run.continue_slot(1, other).error == OK, "carrega o save com a rota S")
	await scene_changed
	_check(current_scene.scene_file_path == DAY_FIVE and _state.get_choice("geraldo_d4") == -1,
		"a abertura do Dia 5 recupera S do save")
	var day_five = load("res://src/gameplay/day5/scripts/day5_campaign.gd")
	day_five.retry_day5(self)
	await scene_changed
	_check(current_scene.scene_file_path == DAY_FIVE and _run.history().size() == 4
		and _state.get_choice("geraldo_d4") == -1, "retry do Dia 5 preserva o checkpoint e a escolha S")
	await _abandon()
	await _test_isolation()
	_finish()


func _verify_day_three_save(block: String) -> bool:
	var scene := current_scene
	var before := _bytes(1)
	var history: Array = _run.history()
	_check(DirAccess.make_dir_absolute(block) == OK, "bloqueia a escrita do Dia 3")
	var report_visible := await _drive_until(func(): return scene.hud._report.visible)
	_check(report_visible, "Dia 3 exibe o relatório antes de gravar")
	if not report_visible:
		return false
	var result: Dictionary = scene.story.day_result()
	_check(scene.hud._report_text.text.contains("RELATÓRIO DO TURNO · DIA 3")
		and scene.hud._report_text.text.contains("Atendidos: %d" % result.report.served),
		"relatório do Dia 3 mostra o total da tentativa")
	var save_error := await _drive_until(func(): return scene.has_node("CampaignSaveError"))
	_check(save_error, "falha do Dia 3 oferece nova tentativa")
	if not save_error:
		return false
	var first := scene.get_node("CampaignSaveError") as ConfirmationDialog
	first.confirmed.emit()
	first.confirmed.emit()
	await process_frame
	var retry := scene.get_node_or_null("CampaignSaveError") as ConfirmationDialog
	var dialogs := scene.get_children().filter(func(child): return child is ConfirmationDialog)
	_check(retry != null and retry.visible and dialogs.size() == 1,
		"falha persistente mantém um único diálogo de retry identificável")
	_check(_run.checkpoint == "day_3" and _run.history() == history
		and not _state.snapshots.has(3) and _bytes(1) == before,
		"tentativas com falha preservam histórico, bytes e checkpoint")
	_check(DirAccess.remove_absolute(block) == OK, "restaura a escrita do Dia 3")
	if retry == null:
		return false
	retry.confirmed.emit()
	retry.confirmed.emit()
	var stored: Dictionary = _store.load_slot(1).data
	var expected: Variant = JSON.parse_string(JSON.stringify(result))
	var results: Array = JSON.parse_string(JSON.stringify(stored.day_results))
	_check(stored.checkpoint == "day_4" and not stored.completed
		and results.size() == history.size() + 1 and results.back() == expected,
		"confirmação duplicada grava uma vez o resultado congelado do relatório")
	return true


func _check_no_badge(day: int) -> void:
	var entries: Array = current_scene.session.queue_data
	_check(current_scene.find_child("BadgeRest", true, false) == null
		and not entries.any(func(entry: Dictionary): return entry.has("cracha")),
		"Dia %d sem objeto de crachá e sem dados de crachá na fila" % day)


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
	_check(not _run.is_active() and current_scene.scene_file_path == CampaignRun.URBAN_MENU_SCENE,
		"retorno ao menu libera a campanha em execução")
	var presenter = load("res://src/gameplay/reception_25d/scripts/reception_3d.gd")
	var story = load("res://src/gameplay/reception_25d/scripts/story_director.gd")
	_check(_state.snapshots.is_empty() and _state.choices.is_empty()
		and _state.facts_for_day(1).is_empty() and _state.facts_for_day(2).is_empty(),
		"retorno ao menu limpa a projeção do slot")
	_check(story.heard.is_empty() and _victim_names().is_empty()
		and presenter.dia_em_andamento == null and presenter._retry_day == 0,
		"retorno ao menu limpa os estados estáticos de recepção e história")


func _verify_new_draw(seed_value: int) -> void:
	var config := load(DAY_ONE) as DayScheduleConfig
	seed(seed_value)
	var expected: Dictionary = config.montar_dia()
	seed(seed_value)
	_check(await _resume(1, "day_1"), "carrega uma nova tentativa do Dia 1")
	_check(_is_agenda(DAY_ONE), "retomada usa o recurso atualizado do Dia 1")
	_check(_fingerprint(current_scene.session.queue_data) == _fingerprint(expected.fila),
		"nova tentativa refaz o sorteio com o estado RNG controlado")
	_check(current_scene.session.rules_today == expected.regras, "nova tentativa refaz as regras")
	var queue: Array = current_scene.session.queue_data
	var fixed := queue.filter(func(entry): return entry.get("fixo", false))
	_check(fixed.any(func(entry): return entry.visitor.resource_path == LUCAS),
		"mantém atendimento obrigatório de Lucas")


func _fingerprint(queue: Array) -> Array:
	return queue.map(func(entry): return [entry.nome, entry.dialogue.andar_desejado])


func _verify_restart(mode := "--resume-day-two", extra := [], checks := 2) -> void:
	var args := PackedStringArray([
		"--headless", "--fixed-fps", "60", "--path", ProjectSettings.globalize_path("res://"),
		"-s", SCRIPT, "--", mode, _dir,
	])
	args.append_array(PackedStringArray(extra))
	var output: Array = []
	var exit := OS.execute(OS.get_executable_path(), args, output, true)
	var summary := "CAMPAIGN_FLOW_RESULT checks=%d failures=0" % checks
	_check(exit == 0 and "\n".join(output).contains(summary),
		"reinício em outro processo: " + str(output))


func _is_agenda(path: String) -> bool:
	return current_scene.session.schedule_config.resource_path == path


func _book_shows_authorizations() -> bool:
	current_scene.desk._refresh_book()
	var page: String = current_scene.desk.modal.right_page.get_parsed_text()
	return "\n• " in page


func _verify_dismissal() -> void:
	var original := current_scene.get_instance_id()
	var before := _bytes(1)
	var totals: Dictionary = _state.totals()
	_ignore_marta_call = true
	var restarted := await _drive_until(func(): return current_scene.get_instance_id() != original)
	_ignore_marta_call = false
	_check(restarted and _is_agenda(DAY_TWO),
		"expiração repetida da chamada obrigatória causa demissão e reinicia Dia 2")
	_check(_bytes(1) == before and _state.totals() == totals
		and current_scene.session.served_count == 0 and current_scene.story.warnings == 0,
		"demissão descarta contadores e preserva checkpoint e histórico")
	_check(not _book_shows_authorizations() and current_scene.story.guard.convidados.is_empty()
		and current_scene.returns.is_idle() and current_scene.returns.pending.is_empty(),
		"demissão descarta autorizações e fila de retorno")


func _verify_lucas_refusal() -> void:
	_check(_store.create_campaign(3).error == OK, "cria slot independente para a rota X")
	_check(_store.register_checkpoint(3, "tutorial").error == OK
		and _store.register_checkpoint(3, "day_1").error == OK, "prepara fixture inicial")
	var legacy := {"day": 1, "report": {"served": 6},
		"story": {"lucas": {"destination": -1}}}
	_check(_store.register_checkpoint(3, "day_2", legacy).error == OK,
		"fixture registra um resultado v1 sem escolha ou desfecho")
	_check(await _resume(3, "day_2"), "segundo slot jogável abre o Dia 2 atualizado")
	_check(_is_agenda(DAY_TWO) and _state.snapshots[1].size() == 1
		and _state.totals().atendidos == 6 and not _state.has_choice("lucas_d2")
		and not _state.facts_for_day(1).lucas.has("outcome"),
		"projeção do segundo slot preserva campos ausentes e descarta dados do primeiro")
	var before := _bytes(3)
	_lucas_code = 999
	_check(await _drive_until(func(): return current_scene.story._choices.has("lucas_d2")),
		"rota X tem escolha provisória no atendimento real")
	_check(_state.choices.is_empty(), "decisão provisória ainda não está confirmada")
	await _abandon()
	_check(_bytes(3) == before, "abandono após escolher X não grava o resultado")
	_check(await _resume(3, "day_2"), "retoma a tentativa da rota X")
	_check(current_scene.story._choices.is_empty() and current_scene.session.served_count == 0,
		"nova tentativa descarta até a escolha provisória")
	_check(await _drive_until(func(): return current_scene.session.day_number == 3),
		"rota X conclui e chega ao Dia 3")
	var saved: Dictionary = _store.load_slot(3).data.day_results[1]
	_check(saved.story.lucas.outcome == "left_alive" and not saved.story.uncertain_fate
		and _state.get_choice("lucas_d2") == 999 and not _state.totals().incerto,
		"rota X confirma saída viva e nenhum marcador de incerteza")
	_check(saved.report.served == 10 and saved.report.errors == 0 and saved.report.refusals > 0,
		"rota X contabiliza recusa válida sem erro e atende dez visitantes")
	_lucas_code = -1
	await _abandon()
	_check(await _resume(3, "day_3"), "retoma Dia 3 no slot da rota X")
	_check(_state.get_choice("lucas_d2") == 999 and not _state.totals().incerto,
		"restauro da rota X mantém escolha e relatório")
	var scene := current_scene
	_check(_run.continue_slot(2, _store).error != OK and _run.slot == 3 and current_scene == scene
		and _state.get_choice("lucas_d2") == 999, "carregamento inválido preserva a campanha ativa")
	await _abandon()
	change_scene_to_file(CampaignRun.TUTORIAL_SCENE)
	await scene_changed
	_check(await _drive_until(func(): return not current_scene.tutorial_mode),
		"tutorial aberto diretamente inicia sessão sem slot após abandonar uma campanha salva")
	_check(not _run.is_active() and _is_agenda(DAY_ONE)
		and _state.snapshots.is_empty() and _state.choices.is_empty(),
		"campanha sem slot usa agenda atualizada e começa sem histórico residual")
	await _abandon()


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
	var diagnostics := _dir.path_join("diagnostics")
	_check(DirAccess.make_dir_absolute(diagnostics) == OK, "diretório sem backup para diagnósticos")
	var diagnostic_store := CampaignSaveStore.new(diagnostics)
	var bad_path := diagnostics.path_join("slot_3.json")
	_write_fixture(bad_path, "{")
	var bad: Dictionary = _run.continue_slot(3, diagnostic_store)
	_check(bad.status == CampaignSaveStore.Status.CORRUPT, "slot corrompido preserva diagnóstico")
	_write_fixture(bad_path, '{"version":2}')
	var future: Dictionary = _run.continue_slot(3, diagnostic_store)
	_check(future.status == CampaignSaveStore.Status.INCOMPATIBLE, "versão incompatível preservada")
	var second_path := _dir.path_join("slot_2.json")
	_check(_store.register_checkpoint(2, "day_1").error == OK, "prepara backup")
	_write_fixture(second_path, "{")
	var recovery_backup := FileAccess.get_file_as_bytes(second_path + ".bak")
	var other_primary := _bytes(1)
	var other_backup := FileAccess.get_file_as_bytes(_dir.path_join("slot_1.json.bak"))
	var recovery: Dictionary = _run.continue_slot(2, _store)
	_check(recovery.status == CampaignSaveStore.Status.RECOVERED, "comunica recuperação do backup")
	await scene_changed
	_check(current_scene.tutorial_mode, "backup abre seu checkpoint original")
	_check(_bytes(2) == "{" and FileAccess.get_file_as_bytes(second_path + ".bak") == recovery_backup,
		"retomar pelo backup preserva as duas cópias antes de confirmar um checkpoint")
	_check(await _drive_until(func(): return not current_scene.tutorial_mode),
		"tutorial recuperado avança pela gameplay")
	var resumed: Dictionary = _store.load_slot(2)
	_check(resumed.status == CampaignSaveStore.Status.READY and resumed.data.checkpoint == "day_1",
		"checkpoint após recuperação publica um principal válido")
	_check(_store.get_snapshot(2, "day_1").snapshot.day_results.is_empty(),
		"snapshot publicado pelo tutorial recuperado corresponde ao início do Dia 1")
	_check(FileAccess.get_file_as_bytes(second_path + ".bak") == recovery_backup,
		"gravação após recuperação preserva a cópia válida anterior")
	_check(_bytes(1) == other_primary
		and FileAccess.get_file_as_bytes(_dir.path_join("slot_1.json.bak")) == other_backup,
		"recuperar e avançar o segundo slot preserva principal e backup do primeiro")
	await _abandon(true)
	_check(_store.load_slot(1).data.checkpoint == "day_5", "os dados reais estão no checkpoint do Dia 5")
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
		if step % 8 == 0 and current_scene.scene_file_path != CampaignRun.URBAN_MENU_SCENE:
			_press_key(KEY_SPACE)
			var game = current_scene
			if game.get("story") and game.devices.ringing:
				if not _ignore_marta_call or game.story.call.get("kind") != "essential":
					game.devices.phone_clicked.emit()
			if game.get("returns") and game.returns.actor.ground.visible:
				_saw_return = true
			if game.get("desk") and game.session.state == Session.State.SERVING:
				var entry: Dictionary = game.visit_entry
				var floor := Validator.andar_esperado(
					entry.visitor, entry.dialogue, game.session.day_number,
					game.session.active_rules, entry
				)
				if entry.get("evento") == "lucas_d2":
					floor = _lucas_code
				elif entry.get("evento") == "geraldo_d4":
					floor = 999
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


func _press_key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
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
