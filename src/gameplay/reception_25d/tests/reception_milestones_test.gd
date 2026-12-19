extends SceneTree
## F0 (plano de finalização, roteiro v4.1) na recepção 3D: agenda por marcos jogada de ponta a ponta.
## Regra de abertura (marco 0) dita pela Marta na introdução, regra por telefone (chamada essencial) depois do
## 2º atendimento, visita roteirizada só com S/X (escolha livre guardada no CampaignState) e o relatório do dia
## registrado no CampaignState. Rodar SEMPRE com --fixed-fps 60:
## Godot --headless --fixed-fps 60 --path . -s res://src/gameplay/reception_25d/tests/reception_milestones_test.gd
## Passe -- --day3-only para executar apenas os cenários do Dia 3.

const SCENE = "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
const Validator = preload("res://src/shared/scripts/rule_validator.gd")
const MAX_FRAMES: int = 60 * 400

var checks: int = 0
var failures: int = 0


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


func _config() -> DayScheduleConfig:
	var base: DayScheduleConfig = load("res://src/gameplay/schedules/day1.tres")
	var day: DayScheduleConfig = base.duplicate()
	var random := DayInteraction.new()
	random.modo = DayInteraction.Modo.ALEATORIO
	random.repeticoes = 4
	var fixed: DayInteraction = base.interacoes.back().duplicate()
	fixed.botoes_permitidos = PackedInt32Array([-1, 999])
	fixed.escolha_livre = true
	fixed.alarme_bloqueado = true
	fixed.chave_escolha = "teste_escolha"
	var interactions: Array[DayInteraction] = [random, fixed]
	day.interacoes = interactions
	day.marcos_regras = PackedInt32Array([0, 2])
	day.marcos_telefone = PackedInt32Array([2])
	day.chance_complemento = 1.0
	return day


func _run() -> void:
	if "--day3-only" not in OS.get_cmdline_user_args():
		_finished(await _scenario(), "F0_MILESTONES")
		var transition := root.get_node("SceneTransition")
		while transition.is_busy():
			await process_frame
	_finished(await _day_three(false), "DAY3_MILESTONES")
	_finished(await _day_three(false, "", Validator.DENY_ACTION), "DAY3_TIAO_X")
	_finished(await _day_three(false, "wrong_floor"), "DAY3_RODOLFO_WRONG_FLOOR")
	_finished(await _day_three(false, "refusal"), "DAY3_RODOLFO_REFUSAL")
	_finished(await _day_three(false, "third_error"), "DAY3_RODOLFO_THIRD_ERROR")
	_finished(await _day_three(true), "DAY3_PHONE_RETRY")
	print("F0_MILESTONES_RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _scenario() -> bool:
	# load() at run time: a preload would compile the scene scripts before the autoloads exist.
	var Presenter = load("res://src/gameplay/reception_25d/scripts/reception_presentation.gd")
	var campaign: Node = root.get_node("CampaignState")
	campaign.reset()
	Presenter.dia_em_andamento = _config()
	var scene = load(SCENE).instantiate()
	root.add_child(scene)
	current_scene = scene
	var effective_announcements := [0]
	scene.rule_announced.connect(func(rule):
		if rule.tem_efeito():
			effective_announcements[0] += 1
	)

	var intro_checked := false
	var essential_rings := 0
	var was_ringing := false
	var previous_missed := 0
	var rule_ready_at_phone := -1
	var missed_before := -1
	var warnings_before := -1
	var rules_before := -1
	var interrupted := false
	var fixed_seen := false
	for frame in MAX_FRAMES:
		await process_frame
		if not is_instance_valid(scene) or campaign.snapshots.has(1):
			break
		var session = scene.session
		if not intro_checked and session.state != session.State.INTRO and session.state != session.State.RULE:
			intro_checked = true
			check(session.active_rules.size() >= 1, "Opening rule active before the first visitor")
			check(session.served_count == 0, "Opening rule came before any visit")
		var ringing: bool = scene.devices.ringing
		var new_ring: bool = ringing and (not was_ringing or scene.story.missed != previous_missed)
		if new_ring and scene.story.call.get("kind") == "essential":
			essential_rings += 1
			rule_ready_at_phone = session.served_count
			check(session.state == session.State.RULE, "Next decision waits for the essential call")
			if essential_rings == 1:
				missed_before = scene.story.missed
				warnings_before = scene.story.warnings
				rules_before = session.active_rules.size()
			var expirations: int = scene.story.missed - missed_before
			check(scene.story.warnings == warnings_before + expirations,
				"Each expiration adds one warning, and an interrupted answer adds none")
			check(session.active_rules.size() == rules_before, "Pending rule stays off the clipboard")
			check(not scene.desk._can_choose(), "Desk stays locked while the phone rings")
		was_ringing = ringing
		previous_missed = scene.story.missed
		if ringing and frame % 30 == 0:
			if scene.story.call.get("kind") != "essential":
				scene.devices.phone_clicked.emit()
			elif scene.story.missed == missed_before + 2:
				check(session.wrong_dispatches == 0, "Missed calls are not wrong destinations")
				scene.devices.phone_clicked.emit()
				if not interrupted:
					interrupted = true
					scene.hud.hide_call()
		if scene.story.call_active and scene.story.call.get("kind") == "essential":
			if session.state != session.State.RULE or session.active_rules.size() != rules_before:
				check(false, "Answering alone must not publish the rule or unlock the desk")
				break
		if frame % 8 == 0:
			key(KEY_SPACE)
		var desk = scene.desk
		if scene.stage == scene.Stage.AT_SERVICE and desk._can_choose():
			var entry: Dictionary = scene.visit_entry
			var code: int
			if entry.get("escolha_livre", false):
				fixed_seen = true
				check(not session.is_choice_allowed(3), "Scripted visit only allows S/X")
				var previous_selection: int = desk.selected_floor
				desk.select_floor(3)
				check(desk.selected_floor == previous_selection, "Disallowed button leaves selection unchanged")
				code = 999
			else:
				code = Validator.andar_esperado(entry.visitor, entry.dialogue, session.day_number, session.active_rules, entry)
			desk.select_floor(code)
			desk.confirm_selection()
	check(intro_checked, "Intro finished")
	check(essential_rings == 4 and rule_ready_at_phone == 2,
		"Two expirations and an interrupted answer retry the same milestone (got %d at %d)"
		% [essential_rings, rule_ready_at_phone])
	check(effective_announcements[0] == 2,
		"The completed call adds exactly one effective rule")
	check(fixed_seen, "Scripted S/X visit reached the desk")
	check(campaign.get_choice("teste_escolha") == 999, "Free choice stored in CampaignState")
	check(campaign.snapshots.has(1), "Day report recorded in CampaignState")
	if campaign.snapshots.has(1):
		check(campaign.snapshots[1].get("atendidos", 0) == 5, "Report counts the 5 visits")
		check(campaign.snapshots[1].get("advertencias", 0) == 2, "Report counts two warnings")
	Presenter.dia_em_andamento = null
	return true


func _day_three(retry: bool, rodolfo_choice := "", tiao_choice := -1) -> bool:
	var previous := current_scene
	current_scene = null
	if is_instance_valid(previous):
		previous.queue_free()
		await process_frame
	var presenter = load("res://src/gameplay/reception_25d/scripts/reception_presentation.gd")
	seed(4203)
	var store: CampaignSaveStore
	if retry or tiao_choice == Validator.DENY_ACTION:
		var qa_path := ProjectSettings.globalize_path("user://elevator-day3-ending-%d" % Time.get_ticks_usec())
		store = CampaignSaveStore.new(qa_path)
		if store.create_campaign(1, true).error != OK \
				or store.register_checkpoint(1, "day_1").error != OK \
				or store.register_checkpoint(1, "day_2", {"day": 1}).error != OK \
				or store.register_checkpoint(1, "day_3", {"day": 2}).error != OK:
			return false
		if root.get_node("CampaignRun").continue_slot(1, store).error != OK:
			return false
	else:
		presenter.dia_em_andamento = load("res://src/gameplay/schedules/day3.tres")
		change_scene_to_file(SCENE)
	await scene_changed
	var scene := current_scene
	scene.story._rng.seed = 4203
	var boris = scene.story.boris
	var boris_ground: Node3D = boris.ground
	var saw_marta := false
	var saw_boris_in_e3 := false
	var saw_boris_speak := false
	var saw_boris_walk_back := false
	var rodolfo_results: Array[Dictionary] = []
	var tiao_results: Array[Dictionary] = []
	var boris_results: Array[Dictionary] = []
	var tiao_rings := 0
	var tiao_warnings := -1
	var tiao_basement_before := -1
	var tiao_refusals_before := -1
	var tiao_taken_before := -1
	var tiao_rescues_before := -1
	var saw_final_return := false
	var saw_tiao_e3 := false
	var saw_boris_ascent := false
	var saw_interception := false
	var saw_boris_exit := false
	scene.watch.ride_resolved.connect(func(result):
		if result.get("event") == "rodolfo_d3":
			rodolfo_results.append(result)
		elif result.get("event") == "tiao_d3":
			tiao_results.append(result)
		elif result.get("event") == "boris_d3":
			boris_results.append(result)
	)
	var forced_seen := false
	var solo_return_seen := false
	var godofredo_seen := false
	var confrontation_seen := false
	var warning_count := -1
	var takeovers_before := -1
	var taken_before := -1
	var basement_before := -1
	var saved_before := -1
	var essential_expirations: Array[int] = []
	scene.story.call_finished.connect(func(answered):
		if not answered and scene.session.state == scene.session.State.RULE:
			essential_expirations.append(scene.session.served_count)
	)
	var announcements: Array[int] = []
	scene.rule_announced.connect(func(rule):
		announcements.append(scene.session.served_count)
		check(rule in scene.session.active_rules, "Announcement publishes exactly the spoken rule")
	)
	var guest_calls: Array[int] = []
	var visits: Array[String] = []
	var initially_locked := false
	var allowed_to_miss := true
	var essential_lines: Dictionary = {}
	var fixed_sabotages := 0
	for frame in MAX_FRAMES:
		await process_frame
		if not is_instance_valid(scene):
			if rodolfo_choice == "third_error":
				if current_scene == null:
					await scene_changed
				check(visits.size() == 4 and rodolfo_results.is_empty(),
					"Invalid choice restarts before any forced ride or fifth visit")
				check(current_scene.session.day_number == 3 and current_scene.session.served_count == 0
					and current_scene.story.taken == 0 and current_scene.story.warnings == 0,
					"Existing failure restarts the turn with clean counters")
				presenter.dia_em_andamento = null
				return true
			if not retry:
				check(false, "Day 3 was unexpectedly interrupted")
				return true
			if current_scene == null:
				await scene_changed
			check(essential_expirations == [2, 2, 2], "Three expirations at the same essential milestone")
			check(current_scene.session.day_number == 3 and current_scene.session.served_count == 0,
				"Third essential-call expiration restarts day 3")
			check(current_scene.session.active_rules.size() == 1,
				"Retry restores only Godofredo's permanent rule")
			check(current_scene.story._calls.size() == 2, "Retry restores the two named authorizations")
			check(root.get_node("CampaignRun").checkpoint == "day_3",
				"Retry stays on the campaign checkpoint")
			for i in 120:
				if current_scene.story.boris.ground.visible:
					break
				await process_frame
			check(not is_instance_valid(boris_ground), "The previous Boris was freed")
			check(not current_scene.marta.ground.visible and not current_scene.story.boris.paper.visible,
				"Retry skips the opening conversations")
			_check_boris_post(current_scene)
			presenter.dia_em_andamento = null
			return true
		var session = scene.session
		var served: int = session.served_count
		if not saw_boris_speak and scene.marta.paper.visible:
			saw_marta = true
		if boris.passenger_id in boris.cabin.occupants:
			saw_boris_in_e3 = boris.cabin.name == "Elevator03"
		if boris.paper.visible and not saw_boris_speak:
			saw_boris_speak = true
			check(saw_marta and saw_boris_in_e3 and not scene.marta.ground.visible,
				"Boris disembarks from E3 and speaks after Marta has left")
			check(boris.character_id == "boris" and boris.paper.dialogue._name_label.text == "Boris",
				"Boris speaks under his own identity")
			check(" ".join(boris.paper.dialogue._pages) == "Humpf... Boris aqui... Vou ficar ali...",
				"Boris speaks the approved introduction")
			check(session.queue_data.size() == 12 and served == 0 and scene.waiting_line._actors.is_empty(),
				"Neither story actor counts as a visit and the queue waits until Boris reaches his post")
		if saw_boris_speak and boris.movement.is_processing() and boris.sprite._back:
			saw_boris_walk_back = true
		if served >= 11 and not scene.returns.is_idle():
			saw_final_return = true
		if scene.hud._report.visible:
			check(boris_results.size() == 1 and saw_boris_exit and boris_results[0].effective_floor == 6
				and scene.returns.is_idle() and scene.returns.pending.is_empty(),
				"The report waits for Boris to exit on six and for all pending returns")
			break
		if scene.watch.riding and scene.watch.active_ride.get("passenger") in ["Rodolfo", "Seu Tião"] \
				and scene.watch._ride_outcome == "taken" and scene.watch.active_ride.get("event") != "rodolfo_d3":
			fixed_sabotages += 1
		for queued in scene.waiting_line._actors:
			var entry: Dictionary = queued.get_meta("visit_entry")
			var waiting: Array = session.queue_data
			var next_block := waiting.slice(maxi(0, waiting.size() - 8))
			var early_common: bool = served < 4 and next_block.any(
				func(future): return future.visit_id == entry.visit_id
			)
			if early_common or (served < 8 and entry.nome == "Seu Tião"):
				check(false, "A visitor entered before the appropriate block")
				return true
		var story = scene.story
		if served == 4 and scene.stage == scene.Stage.MARTA:
			if not scene.waiting_line._actors.is_empty() or scene.desk._can_choose():
				check(false, "The second block must wait for the confrontation")
				return true
			var watch = scene.watch
			var e3 = boris.cabin
			if not forced_seen and watch.riding and watch.active_ride.get("event") == "rodolfo_d3" \
					and watch.title.text.begins_with("!!"):
				forced_seen = true
				# The prior common ride may resolve while Rodolfo waits for the monitor.
				taken_before = story.taken
				basement_before = story.basement
				saved_before = story.saved
				check(e3.occupants.size() == 2 and boris.passenger_id in e3.occupants
					and watch.active_ride.visit_id in e3.occupants and e3.state == e3.State.CLOSED,
					"Rodolfo and Boris board the closed E3 under one operation")
				check(watch.active_ride.cabin == "Elevator03" and watch._rider_holder.visible
					and watch._lurker_holder.visible and watch.feed.size == Vector2i(336, 200),
					"The E3 feed displays both occupants on the V-B viewport")
				check(rodolfo_results.is_empty() and not story._outcomes.has("rodolfo") and e3.floor == 0,
					"Rodolfo stays unrecorded before the cabin reaches S")
				check(not scene.devices.alarm.available and watch.alarm_locked and not watch.alarm_open,
					"Physical alarm is unavailable during the forced descent")
				scene.devices.alarm.activate()
				scene.devices.alarm_clicked.emit()
				watch.finish_now()
				check(watch.riding and not watch.press_alarm() and story.warnings == warning_count
					and story.saved == saved_before and rodolfo_results.is_empty(),
					"Alarm and skip cannot affect or complete the descent")
			if forced_seen and not watch.riding and e3.moving and e3.occupants == [boris.passenger_id]:
				solo_return_seen = true
			if not godofredo_seen and story.godofredo.paper.visible:
				godofredo_seen = true
				check(solo_return_seen and boris.ground.global_position.is_equal_approx(story._boris_post.global_position),
					"Godofredo speaks only after Boris returns alone to his post")
			if not confrontation_seen and boris.paper.visible:
				confrontation_seen = true
				var boris_facing: Vector3 = boris.sprite.global_basis.z.normalized()
				var godofredo_facing: Vector3 = story.godofredo.sprite.global_basis.z.normalized()
				check(boris.ground.position.x < 0.0 and story.godofredo.ground.position.x > 0.0
					and boris_facing.x > 0.2 and godofredo_facing.x < -0.2
					and boris_facing.z > 0.2 and godofredo_facing.z > 0.2,
					"Boris and Godofredo face diagonally from the correct sides")
		if served == 12:
			var watch = scene.watch
			var e3 = boris.cabin
			if not saw_interception and scene.actor.visible and boris.ground.visible \
					and scene.actor.position.z < -8.4 and boris.ground.position.x > 2.0:
				saw_interception = true
				check(scene._exit_door.state == scene._exit_door.State.CLOSED and not scene._exit_door.has_passage()
					and scene.returns.is_idle() and scene.returns.pending.is_empty() and not boris.paper.visible,
					"Silent interception happens inside after all right-door returns")
			if not saw_tiao_e3 and watch.active_ride.get("event") == "tiao_d3":
				saw_tiao_e3 = true
				tiao_basement_before = story.basement
				tiao_refusals_before = story._refusals
				tiao_taken_before = story.taken
				tiao_rescues_before = story.saved
				check(e3.occupants.size() == 2 and boris.passenger_id in e3.occupants
					and e3.state == e3.State.CLOSED and watch.alarm_locked and not watch.press_alarm(),
					"Both board E3 and its descent has no rescue window")
				check(watch._rider_holder.visible and watch._lurker_holder.visible
					and watch.feed.size == Vector2i(336, 200), "The existing V-B feed shows both occupants")
			if not saw_boris_ascent and watch.active_ride.get("event") == "boris_d3":
				saw_boris_ascent = true
				check(tiao_results.size() == 1 and tiao_rings == (2 if tiao_choice == 999 else 1)
					and e3.floor == -1 and e3.occupants == [boris.passenger_id] and watch.alarm_locked
					and (not root.get_node("Audio")._music.playing or root.get_node("Audio").is_music_stopping()),
					"Boris leaves S alone after the full reaction, with music stopped or fading out")
			if not saw_boris_exit and watch.active_ride.get("event") == "boris_d3" and e3.floor == 6 and watch._exit_tween:
				saw_boris_exit = true
				check(not scene.hud._report.visible, "The floor indicator alone cannot open the report")
		if scene.devices.ringing:
			var kind: String = story.call.get("kind", "")
			if kind == "tiao_reaction":
				tiao_rings += 1
				check(tiao_results.size() == 1 and story.call["lines"] == [
					"Boris me contou o que você fez. Amanhã vamos conversar." if tiao_choice == 999
					else "Como você é obediente, meu amor! Você até merece um aumento."
				], "Marta reacts by phone only after Tião reaches S")
				if tiao_choice == 999 and tiao_rings == 1:
					story._ring_time = story.RING_TIMEOUT
				else:
					scene.devices.phone_clicked.emit()
			elif kind == "guest":
				guest_calls.append(served)
				check(served in [1, 7] and not scene.desk._can_choose(),
					"Named call rings before the next visitor can be served")
				scene.devices.phone_clicked.emit()
			elif kind == "essential":
				if not essential_lines.has(served):
					essential_lines[served] = story.call["lines"]
					check(session.pending_rule not in session.active_rules, "Ringing alone does not publish the pending rule")
				if not initially_locked:
					initially_locked = true
					check(served == 2 and session.active_rules.size() == 2,
						"Only the permanent rule and the first guest authorization are active at 2")
				if not retry and (served == 6 or story.missed > 0):
					if allowed_to_miss:
						check(story.warnings == 1 and served == 2, "An expired essential call adds one warning")
						allowed_to_miss = false
					scene.devices.phone_clicked.emit()
				if scene.desk._can_choose():
					check(false, "Essential call must keep the panel locked")
					return true
			else:
				scene.devices.phone_clicked.emit()
		if frame % 8 == 0:
			key(KEY_SPACE)
		if scene.stage == scene.Stage.AT_SERVICE and scene.desk._can_choose() \
				and not scene.desk._waiting_closing_line and visits.size() == served:
			var entry: Dictionary = scene.visit_entry
			if served == 0:
				check(saw_boris_speak and saw_boris_walk_back, "Boris shows his back walking to the post")
				_check_boris_post(scene)
				check(session.active_rules.size() == 1 and story.guard != null,
					"Only the permanent sixth-floor guard is active at opening")
			visits.append(entry.nome)
			var code := Validator.andar_esperado(entry.visitor, entry.dialogue, 3, session.active_rules, entry)
			if story.guard_has(entry.nome):
				check(entry.dialogue.andar_desejado == 6 and code == 6,
					"The named guest requests and is authorized for the sixth floor")
			if served == 3:
				warning_count = story.warnings
				takeovers_before = story._takeovers_left
				if rodolfo_choice == "refusal":
					# D3-X-CONTAGEM: X is disabled for Rodolfo; pressing it is rejected without an error.
					check(not session.is_choice_allowed(Validator.DENY_ACTION)
						and not scene.desk.buttons[Validator.DENY_ACTION].available
						and session.submit_decision(scene.visit_id, Validator.DENY_ACTION).is_empty()
						and session.wrong_dispatches == 0, "X is rejected for Rodolfo without counting an error")
				elif rodolfo_choice in ["wrong_floor", "third_error"]:
					if rodolfo_choice == "third_error":
						session.wrong_dispatches = 2
					code = 2 if code == 1 else 1
			if served == 4:
				check(forced_seen and solo_return_seen and godofredo_seen and confrontation_seen,
					"The scripted sequence finishes before the fifth service")
				check(rodolfo_results.size() == 1 and rodolfo_results[0].effective_floor == -1
					and rodolfo_results[0].outcome == "taken" and story.taken == taken_before + 1,
					"Exactly one confirmed disappearance after the E3 reaches S")
				if not rodolfo_results.is_empty():
					story._on_ride_resolved(rodolfo_results[0])
				check(story.taken == taken_before + 1 and story.warnings == warning_count
					and story.saved == saved_before and story.basement == basement_before
					and story._takeovers_left == takeovers_before,
					"Duplicate delivery changes no counters; the scripted ride spends no common sabotage")
				check(session.wrong_dispatches == (1 if rodolfo_choice == "wrong_floor" else 0),
					"The normal judgment of the fourth dispatch is preserved")
				check(not story.godofredo.ground.visible and boris.cabin.floor == 6,
					"Service resumes after Godofredo goes back up")
				_check_boris_post(scene)
				if rodolfo_choice in ["wrong_floor", "refusal"]:
					presenter.dia_em_andamento = null
					return true
			if served == 11:
				tiao_warnings = story.warnings
				check(scene._is_tiao_interference_locked() and not scene._has_elevator_occupant()
					and session.is_choice_allowed(-1) and session.is_choice_allowed(999),
					"Tião locks interference and leaves S/X available")
				for floor_code in range(1, 7):
					check(not session.is_choice_allowed(floor_code)
						and session.submit_decision(scene.visit_id, floor_code).is_empty(),
						"Common floor is rejected by confirmation for Tião")
				code = tiao_choice
			scene.desk.select_floor(code)
			scene.desk.confirm_selection()
	if not rodolfo_choice.is_empty():
		check(false, "Rodolfo choice scenario did not finish")
		return true
	if retry:
		check(false, "Third expiration did not restart the shift")
		return true
	var result: Dictionary = scene.story.day_result()
	check(scene.hud._report.visible and saw_tiao_e3 and saw_boris_ascent and saw_boris_exit
		and saw_interception == (tiao_choice == 999), "Both endings reach the report through their designated path")
	check(saw_final_return, "The final sequence drains at least one queued safe return")
	check(result.report.served == 12 and result.report.basement_dispatches == tiao_basement_before + 1
		and result.report.refusals == tiao_refusals_before and result.report.errors == 0
		and result.report.disappearances == tiao_taken_before and result.report.rescues == tiao_rescues_before
		and result.report.warnings == tiao_warnings and result.story.choices.tiao_d3 == tiao_choice
		and result.story.tiao.destination == -1 and result.story.tiao.outcome == "arrived"
		and result.story.boris.outcome == "left_cabin", "Result keeps the choice, actual destination and confirmed totals: %s" % result.report)
	check(visits.size() == 12 and visits[3] == "Rodolfo" and visits[11] == "Seu Tião",
		"Reception serves all twelve visits in agenda order")
	check(guest_calls == [1, 7] and scene.story.guard.convidados.size() == 2,
		"Both Godofredo calls published one authorization at each milestone")
	for guest in scene.story.guard.convidados:
		check(visits.has(guest) and guest not in ["Rodolfo", "Seu Tião"], "Named guest was served")
	check(announcements == [2, 5, 6], "Marta publishes each rule or instruction once")
	var first_lines: Array = essential_lines.get(2, [])
	var second_lines: Array = essential_lines.get(6, [])
	check(first_lines.size() == 2 and str(first_lines.back()).begins_with("Ah, e não estranhe o Boris."),
		"First Marta call carries the Boris lore after the rule")
	check(second_lines.size() == 3 and second_lines.front() == "Esqueci de avisar..." \
		and str(second_lines.back()).begins_with("Encontrei algumas coisas da moça"),
		"Second Marta call carries the approved introduction and lore around the rule")
	check(fixed_sabotages == 0, "Rodolfo and Tião are outside the common sabotage draw")
	check(scene.story._takeovers_left in [0, 1, 2], "Common sabotages occurred within the three-sabotage budget")
	if store and scene.hud._report.visible:
		check(store.load_slot(1).data.checkpoint == "day_3", "The report waits for confirmation before committing")
		var starting_scene := scene.get_instance_id()
		key(KEY_SPACE)
		for i in 600:
			await process_frame
			if current_scene and current_scene.get_instance_id() != starting_scene:
				break
		check(current_scene != null and current_scene.scene_file_path == SCENE
			and current_scene.session.day_number == 4,
			"The campaign continues in the real Day 4 reception")
		var saved: Dictionary = store.load_slot(1)
		check(saved.error == OK and saved.data.checkpoint == "day_4",
			"The existing day_4 checkpoint is committed")
		if saved.error == OK and saved.data.day_results.size() == 3:
			# Story values retain JSON numeric types when a campaign is loaded.
			var expected_story: Dictionary = JSON.parse_string(JSON.stringify(result.story))
			check(saved.data.day_results[2].story == expected_story,
				"The saved final story retains the choices and actual outcomes")
		else:
			check(false, "The slot contains the three consolidated day results")
		var transition := root.get_node("SceneTransition")
		while transition.is_busy():
			await process_frame
		change_scene_to_file(CampaignRun.URBAN_MENU_SCENE)
		await scene_changed
	presenter.dia_em_andamento = null
	return true


func _check_boris_post(scene: Node2D) -> void:
	var boris = scene.story.boris
	var positions := scene.get_node("RoomViewport/Room/VisitorPositions")
	var post: Vector3 = boris.ground.global_position
	var left: Vector3 = positions.get_node("EntranceLeft").global_position
	var right: Vector3 = positions.get_node("EntranceRight").global_position
	var rear: Vector3 = positions.get_node("AmbientRoutes/RearTurn").global_position
	check(boris.ground.visible and not boris.movement.is_processing() \
		and post.is_equal_approx(scene.story._boris_post.global_position),
		"Boris stands at his post")
	check(left.x < post.x and post.x < right.x and rear.z - post.z >= 0.6,
		"Boris stays between the doors behind the rear crossing")
	check(boris.sprite.source_texture.resource_path.ends_with("/boris/front/idle.png")
		and boris.sprite.has_paper_animation() and boris.sprite.billboard == BaseMaterial3D.BILLBOARD_DISABLED,
		"Boris uses his own PAPER resource")
	check(not boris.sprite._back and boris.sprite.facing_camera(boris.orientation.camera) > 0.0,
		"Boris faces the protagonist at his post")
	check(boris.cabin.occupants.is_empty() and boris.cabin.state == boris.cabin.State.CLOSED
		and scene._rear_passenger != boris.ground and scene._corridor_passenger != boris.ground,
		"The post does not retain the E3, rear crossing or corridor reservations")


## godot-gdscript-headless-testing: a runtime error aborts only the scenario function, which then hands back
## its default (false/null). Counting that as a failure prevents a "failures=0" from a scenario cut halfway.
func _finished(result: Variant, label: String) -> void:
	if result != true:
		failures += 1
		push_error("Scenario did not finish (runtime error?): " + label)
