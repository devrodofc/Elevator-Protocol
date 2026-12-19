extends SceneTree
## F2 (plano de finalização, roteiro v4.1): Dia 1 da campanha jogado de ponta a ponta na recepção 3D.
## Marta abre e sai, Godofredo vem depois (regra do 6º), regras depois do 1º e do 3º atendimento (RH e Marketing),
## nenhum desvio de elevador, S errado de visitante comum não desce (erro + sai pela direita), Lucas só com S,
## Marta busca o Lucas pela E3, ele sai vivo pela direita, relatório no CampaignState.
## Rodar SEMPRE com --fixed-fps 60:
## Godot --headless --fixed-fps 60 --path . -s res://src/gameplay/reception_25d/tests/reception_day1_test.gd

const Validator = preload("res://src/shared/scripts/rule_validator.gd")
const MAX_FRAMES: int = 60 * 600

var checks: int = 0
var failures: int = 0
var takeovers: int = 0
var outcomes: Array[String] = []


func _initialize() -> void:
	# Os asserts comparam texto em português: pt_BR só nesta execução, sem gravar preferências.
	# Adiado: o _ready do Locale roda depois de _initialize e aplicaria o idioma salvo.
	root.get_node("Locale").call_deferred("apply_language", "pt_BR")
	call_deferred("_run")


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)


func _run() -> void:
	_finished(await _scenario(), "F2_DAY1")
	print("F2_DAY1_RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _wait_scene(path: String) -> bool:
	for frame in 1200:
		if is_instance_valid(current_scene) and current_scene.scene_file_path == path:
			return true
		await process_frame
	return false


func _scenario() -> bool:
	var Presenter = load("res://src/gameplay/reception_25d/scripts/reception_presentation.gd")
	load("res://src/gameplay/reception_25d/scripts/reception_3d.gd")._retry_day = 0
	var campaign: Node = root.get_node("CampaignState")
	var run: Node = root.get_node("CampaignRun")
	campaign.reset()
	Presenter.dia_em_andamento = null
	var store := CampaignSaveStore.new("user://qa_day1_%d" % Time.get_ticks_usec())
	var started: Dictionary = run.start_new_campaign(1, store)
	check(started.error == OK, "A new campaign starts")
	check(await _wait_scene(run.PROLOGUE_SCENE) and run.checkpoint == "prologue",
		"A new campaign opens the prologue")
	if run.checkpoint != "prologue":
		return false
	# PAUSA-2: Esc abre o menu de pausa; o pulo é o "Pular cena".
	key(KEY_ESCAPE)
	current_scene.get_node("Pause").skip_button.pressed.emit()
	check(await _wait_scene(run.TUTORIAL_SCENE) and run.checkpoint == "tutorial",
		"Skipping the prologue opens the tutorial")
	if run.checkpoint != "tutorial":
		return false
	var scene: Node = null
	var tutorial_instance := 0
	var tutorial_at_desk := false
	var initial_clipboard_text := ""
	for frame in 3600:
		await process_frame
		scene = current_scene
		if not is_instance_valid(scene):
			continue
		if scene.tutorial_mode:
			tutorial_instance = scene.get_instance_id()
			initial_clipboard_text = scene.desk.modal.floors.get_parsed_text()
			if scene.marta.paper.visible and not tutorial_at_desk:
				tutorial_at_desk = scene.marta.ground.global_position.is_equal_approx(
					scene.service_point.global_position
				)
				check(scene.marta.cabin.floor == 0, "E3 starts at T in the tutorial")
			if frame % 8 == 0:
				key(KEY_SPACE)
		elif scene.story:
			break
	check(tutorial_at_desk, "Marta starts teaching from the counter")
	if not is_instance_valid(scene) or scene.tutorial_mode:
		return false
	check(scene.get_instance_id() == tutorial_instance, "Tutorial starts Day 1 in the same room")
	check(scene.session.schedule_config.resource_path.ends_with("campaign_day1.tres"), "3D game starts on the campaign day 1")
	check(scene.session.queue_data.size() == 6, "Day 1 has 6 visits (got %d)" % scene.session.queue_data.size())
	scene.watch.anomaly_started.connect(func(): takeovers += 1)
	scene.watch.ride_ended.connect(func(outcome: String, _p: String, _f: int): outcomes.append(outcome))

	var marta_spoke_first := false
	var godofredo_after_marta := false
	var marta_seen := false
	var rules_at: Array[int] = []
	var last_rule_count := 0
	var answered_wrong_s := false
	var s_blocked_common := false
	var lucas_done := false
	var s_reopened := false
	var s_enabled_for_lucas := false
	var lucas_only_s := false
	var lucas_actor_seen := false
	var actors_overlapped := false
	var lucas_left_x := -99.0
	var lucas_parting_seen := false
	var lucas_balloon_moving := false
	var lucas_cabin := ""
	var marta_used_subsolo := false
	var calls: Array[int] = []
	var phone_overlap := false
	var basement_warning_after_exit := false
	var lucas_monitor_interference := false
	var lucas_arrival_shake := false
	var rescue_heartbeat := false
	var effects_cleared := false
	for frame in MAX_FRAMES:
		await process_frame
		if not is_instance_valid(scene) or campaign.snapshots.has(1):
			break
		var session = scene.session
		# Roteiro v4.1 D1-00A: Marta says goodbye in the tutorial, so Godofredo opens the day.
		if scene.story.godofredo.paper.visible and not godofredo_after_marta:
			godofredo_after_marta = not marta_seen
			marta_spoke_first = not marta_seen
		if scene.marta.paper.visible:
			marta_seen = true
		var marta_rules := 0
		for rule in session.active_rules:
			if rule.tem_efeito():
				marta_rules += 1
		if marta_rules > last_rule_count:
			rules_at.append(session.served_count)
			last_rule_count = marta_rules
		if not marta_used_subsolo and scene.marta.cabin.floor == -1:
			marta_used_subsolo = true
			check(lucas_done and scene.cabin.floor == -1, "E3 reaches S only after Lucas arrives in E1")
		var moving: bool = scene.stage in [scene.Stage.TO_CABIN, scene.Stage.WAITING_FOR_CABIN, scene.Stage.ENTERING_CABIN]
		if str(scene.visit_entry.get("evento", "")) == "lucas_d1":
			if scene.stage == scene.Stage.AT_SERVICE and not scene.desk.result.is_empty() and scene.desk.paper.visible:
				lucas_parting_seen = true
			if moving and scene.desk.paper.visible:
				lucas_balloon_moving = true
			if moving:
				lucas_done = true
			if scene.watch.riding:
				lucas_cabin = scene.watch.active_ride.get("cabin", "")
				if scene.cabin.floor == -1 and scene.watch._static_time > 0.0:
					lucas_monitor_interference = scene.watch.alarm_locked and not scene.watch.alarm_open
			elif lucas_monitor_interference and scene.cabin.floor == -1:
				lucas_arrival_shake = lucas_arrival_shake or scene.director._shake_time > 0.0
				rescue_heartbeat = rescue_heartbeat or scene.director.marta_heart > 0.0
		if lucas_done and scene.desk.buttons[-1].available and str(scene.visit_entry.get("evento", "")) != "lucas_d1":
			s_reopened = true
		var lucas = scene.get_node_or_null("Lucas")
		if lucas and lucas.ground.visible:
			lucas_actor_seen = true
			lucas_left_x = lucas.ground.global_position.x
			if scene.marta.ground.visible:
				actors_overlapped = actors_overlapped or lucas.ground.global_position.distance_to(
					scene.marta.ground.global_position
				) < 0.1
		if scene.marta.paper.visible and "área restrita" in " ".join(scene.marta.paper.dialogue._pages):
			basement_warning_after_exit = lucas != null and lucas_left_x > 3.0 and not lucas.ground.visible
			effects_cleared = scene.watch._static_time <= 0.0 and scene.director._shake_time <= 0.0 \
				and scene.director.marta_heart == 0.0 and scene.director._monitor_override <= 0.0
		phone_overlap = phone_overlap or (
			scene.marta.paper.visible and (scene.devices.ringing or scene.story.call_active)
		)
		if scene.devices.ringing and frame % 30 == 0:
			if scene.story.call.get("kind") == "guest":
				calls.append(scene.story.call.at)
			scene.story._on_phone_clicked()
		if frame % 8 == 0:
			key(KEY_SPACE)
		var desk = scene.desk
		if scene.stage == scene.Stage.AT_SERVICE and desk._can_choose():
			var entry: Dictionary = scene.visit_entry
			var code: int
			if entry.get("evento", "") == "lucas_d1":
				lucas_only_s = session.is_choice_allowed(-1) and not session.is_choice_allowed(999) \
					and not session.is_choice_allowed(3)
				s_enabled_for_lucas = desk.buttons[-1].available and not desk.buttons[999].available \
					and not desk.buttons[3].available
				if not await _confirm_lucas_after_review(desk):
					break
				continue
			elif not answered_wrong_s:
				answered_wrong_s = true
				# Day 1: S is disabled outside Lucas; clicking it selects nothing and is not an error.
				desk.select_floor(-1)
				s_blocked_common = desk.selected_floor == 0 and not desk.buttons[-1].available \
					and not session.is_choice_allowed(-1) and session.wrong_dispatches == 0
				code = Validator.andar_esperado(entry.visitor, entry.dialogue, session.day_number, session.active_rules, entry)
			else:
				code = Validator.andar_esperado(entry.visitor, entry.dialogue, session.day_number, session.active_rules, entry)
			desk.select_floor(code)
			desk.confirm_selection()

	check(marta_spoke_first and godofredo_after_marta, "Godofredo opens the day (D1-00A); Marta has not spoken yet")
	check(rules_at == [1, 3], "Marta's rules after the 1st and 3rd visits (got %s)" % [rules_at])
	if is_instance_valid(scene):
		var origins: Array = []
		for rule in scene.session.active_rules:
			if rule.tem_efeito():
				origins.append(rule.andar_pedido)
		origins.sort()
		check(origins.size() == 2 and origins[0] != origins[1],
			"Day 1 rules use distinct origins (got %s)" % [origins])
		var book_text: String = scene.desk.modal.left_page.get_parsed_text()
		check(scene.story.guard != null and scene.story.guard.texto_prancheta in book_text,
			"Godofredo's 6th-floor rule is in the book")
		var clipboard_text: String = scene.desk.modal.floors.get_parsed_text()
		for rule in scene.session.active_rules:
			if rule.tem_efeito():
				check(rule.texto_prancheta in book_text, "Marta's rules appear in the book")
		check(not initial_clipboard_text.is_empty() and clipboard_text == initial_clipboard_text,
			"The clipboard keeps the same floor directory after both announcements")
		check(scene.story.guard.texto_prancheta not in clipboard_text,
			"The sixth-floor rule stays in the book")
	check(calls == [1, 4] and not phone_overlap, "Both booked calls ring outside Marta's speeches")
	check(takeovers == 0, "No elevator takeover on day 1 (%d)" % takeovers)
	check(s_blocked_common, "Day 1 common visit: S is disabled, selects nothing and is not an error")
	check(s_enabled_for_lucas, "Lucas: S enabled while X and the other destinations stay disabled")
	check(lucas_done and not s_reopened, "After Lucas, S stays disabled again")
	check(not outcomes.has("taken"), "Nobody disappears on day 1")
	check(outcomes.count("basement") == 1, "Only Lucas goes down (basement rides: %d)" % outcomes.count("basement"))
	check(lucas_only_s, "Lucas: only S is allowed")
	check(lucas_parting_seen, "Lucas says his parting line at the desk after the dispatch")
	check(not lucas_balloon_moving, "No balloon stays on Lucas while he walks to or boards E1")
	check(lucas_actor_seen and not actors_overlapped, "Marta leaves Lucas's exit clear")
	check(lucas_cabin == "Elevator01" and marta_used_subsolo, "Lucas uses E1 and Marta uses E3")
	check(lucas_left_x > 3.0, "Lucas leaves alive by the right door (last x %.1f)" % lucas_left_x)
	check(basement_warning_after_exit, "Marta reveals the restriction after Lucas's exit")
	check(lucas_monitor_interference, "The monitor loses signal at S while Lucas's alarm stays locked")
	check(lucas_arrival_shake and rescue_heartbeat, "Lucas's arrival and Marta's search have tension cues")
	check(effects_cleared, "The tension cues have ended by the basement warning")
	check(campaign.snapshots.has(1), "Day 1 report recorded")
	if campaign.snapshots.has(1):
		var report: Dictionary = campaign.snapshots[1]
		check(report.atendidos == 6 and report.subsolo == 1 and report.desaparecidos == 0 and report.erros == 0,
			"Report: 6 served, 1 sent down (Lucas), 0 missing, 0 errors (got %s)" % [report])
		check(campaign.facts_for_day(1).get("lucas", {}).get("outcome") == "left_alive",
			"Day 2 continuity records Lucas leaving alive")
		check(run.get_checkpoint_day() == 2, "The report advances the campaign to Day 2")
	if is_instance_valid(scene):
		scene.queue_free()
	for i in 5:
		await process_frame
	return true


func _confirm_lucas_after_review(desk: Node) -> bool:
	var dialogue: CanvasLayer = desk.paper.dialogue
	desk.select_floor(-1)
	check(desk.selected_floor == -1 and not desk.confirm.available, "S can be selected before the speech finishes")
	check(dialogue._pages.size() > 1, "Lucas's authored request spans multiple pages")
	for page in dialogue._pages.size():
		while dialogue._is_typing():
			await process_frame
		if page < dialogue._pages.size() - 1:
			check(not desk.confirm.available, "Confirm stays locked before the final page")
			dialogue.browse(1)
	check(desk.confirm.available, "Reading the last page via arrows enables Confirm without reselecting S")
	dialogue.browse(-1)
	check(desk.confirm.available, "Reviewing a previous page keeps Confirm available")
	if not desk.confirm.available:
		return false
	desk.confirm_selection()
	return true


## godot-gdscript-headless-testing: a runtime error aborts only the scenario function, which then hands back
## its default (false/null). Counting that as a failure prevents a "failures=0" from a scenario cut halfway.
func _finished(result: Variant, label: String) -> void:
	if result != true:
		failures += 1
		push_error("Scenario did not finish (runtime error?): " + label)
