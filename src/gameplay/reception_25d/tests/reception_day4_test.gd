extends SceneTree

const SCENE = "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
const SCHEDULE = preload("res://src/gameplay/schedules/day4.tres")
const Lines = preload("res://src/gameplay/reception_25d/scripts/story_lines.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	TranslationServer.set_locale("pt_BR")
	var first_requests := {}
	for seed_value in range(4100, 4132):
		first_requests[_check_agenda(seed_value)] = true
	_check(first_requests.size() >= 3, "The first request varies with the draw (%s)" % [first_requests.keys()])
	_check(await _play(-1, 999), "Shift with Tião S and Geraldo X reaches the report")
	_check(await _play(999, -1), "Shift with Tião X and Geraldo S reaches the report")
	print("DAY4_RESULT checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func _check_agenda(seed_value: int) -> int:
	seed(seed_value)
	var plan: Dictionary = SCHEDULE.montar_dia()
	_check(plan.agenda_error.is_empty(), "Agenda can place all the common rules")
	var queue: Array = plan.fila
	_check(queue.size() == 12 and queue[7].visitor.id == "geraldo", "Twelve visits with Geraldo eighth")
	_check(plan.marcos == [0, 0, 4, 8], "Two opening rules and two phone rules")
	var routes := {}
	for rule: MartaRule in plan.regras:
		routes[rule.andar_pedido] = rule.andar_destino
	_check(routes.size() == 4 and routes.values().all(func(destination: int) -> bool:
		return not routes.has(destination)
	), "Four different original requests without chaining")
	var names := {}
	for i in queue.size():
		var entry: Dictionary = queue[i]
		names[entry.nome] = true
		_check(entry.get("questionamento", false) == Lines.DAY4_QUESTIONS.has(i), "Question in its authored position")
		if Lines.DAY4_QUESTIONS.has(i):
			_check(entry.dialogue.texto.begins_with(Lines.DAY4_QUESTIONS[i] + "\n\n") and entry.dialogue.andar_desejado > 0,
				"Question is followed by an ordinary request")
		if i in [2, 5, 10]:
			_check(entry.dialogue.andar_desejado == 6, "Named schedule slot requests the sixth floor")
		elif i == 0:
			_check(entry.dialogue.andar_desejado in [1, 2, 3, 4, 5], "First visit draws an ordinary request")
	_check(names.size() == queue.size(), "Each authorization has an unambiguous name")
	for j in plan.regras.size():
		var rule: MartaRule = plan.regras[j]
		var case_found := false
		for i in range(plan.marcos[j], queue.size()):
			var entry: Dictionary = queue[i]
			if entry.get("caso_regra", false) and entry.dialogue.andar_desejado == rule.andar_pedido:
				case_found = RuleValidator.andar_esperado(entry.visitor, entry.dialogue, 4, plan.regras, entry) == rule.andar_destino
		_check(case_found, "Each announced common rule has a real later case without chaining")
	return queue[0].dialogue.andar_desejado


func _play(tiao: int, geraldo: int) -> bool:
	var state := root.get_node("CampaignState")
	state.reset()
	state.set_choice("tiao_d3", tiao)
	var scene: Node = load(SCENE).instantiate()
	scene.dia_em_andamento = SCHEDULE
	root.add_child(scene)
	current_scene = scene
	var story: Node = scene.story
	var session: Node = scene.session
	var desk: Node = scene.desk
	story._takeovers_left = 0
	_check(story.marta_intro_after() == [Lines.DAY4_TIAO[tiao]], "Marta reacts to the selected Day 3 choice")
	_check(story.guard.convidados.is_empty(), "No old authorization at opening")
	var calls: Array[String] = []
	var approved: Array[String] = []
	var last_call := ""
	var served := 0
	var expired_first_call := false
	var tested_geraldo_alarm := false
	var last_checked_visit := ""
	var watched_sweeping := false
	var watched_walking := false
	var press := InputEventAction.new()
	press.action = &"ui_accept"
	press.pressed = true
	for frame in 27000:
		if scene.hud._report.visible:
			break
		if story.tiao and story.tiao.ground.visible:
			watched_walking = watched_walking or story.tiao.movement.is_processing()
			watched_sweeping = watched_sweeping or (
				story.tiao.sprite._special_frame != null and not story.tiao.movement.is_processing()
			)
		if scene.marta.paper.visible:
			scene.marta.paper.forward_input(press)
		if scene.devices.ringing and session.served_count == 1 and geraldo == 999 and not expired_first_call:
			expired_first_call = true
			story._missed_call()
			_check(story.warnings == 1 and story.guard.convidados.is_empty()
				and session.served_count == 1, "Missing an essential call warns and leaves the restriction active")
			await process_frame
			continue
		if scene.devices.ringing:
			var caller: String = (story.get("call") as Dictionary).get("caller", "")
			calls.append("%d %s" % [session.served_count, caller])
			last_call = caller
			_check(story.guard.convidados == approved, "Authorization is not active when the phone rings")
			story._on_phone_clicked()
		if story.call_active:
			if last_call == "Godofredo":
				_check_once_godofredo(story)
			scene.hud._call_skip = true
		if not tested_geraldo_alarm and scene.watch.active_ride.get("event") == "geraldo_d4":
			tested_geraldo_alarm = true
			var warnings: int = story.warnings
			scene.devices.alarm_clicked.emit()
			_check(scene.watch.riding and scene.watch.alarm_locked and story.warnings == warnings,
				"Geraldo's solo descent cannot be stopped and does not add an alarm warning")
		if scene.stage == scene.Stage.AT_SERVICE and session.served_count == served \
				and session.state == session.State.SERVING:
			var entry: Dictionary = session.current_entry
			var expected := RuleValidator.andar_esperado(entry.visitor, entry.dialogue, 4, session.active_rules, entry)
			if last_checked_visit != entry.visit_id:
				last_checked_visit = entry.visit_id
				approved.assign(story.guard.convidados)
				if served == 0:
					_check(entry.dialogue.andar_desejado != 6 and scene.story.boris.ground.visible,
						"First request is an ordinary draw with Boris at the post")
				elif served in [2, 5, 10]:
					_check(expected == -1 and entry.nome in story.guard.convidados, "Marta's nominated visitor is routed to the basement")
				if served == 7:
					_check(not session.is_choice_allowed(6) and session.is_choice_allowed(-1) and session.is_choice_allowed(999),
						"Geraldo only offers S and X")
			if served == 7:
				expected = geraldo
			if desk.paper.visible and desk._waiting_closing_line:
				desk.paper.forward_input(press)
			elif not desk._confirming:
				if desk.selected_floor != expected:
					desk.select_floor(expected)
				desk.confirm_selection()
				if desk._confirming:
					served += 1
		await process_frame
	_check(watched_sweeping and watched_walking, "Tião stays alive and alternates sweeping and walking")
	_check(scene.find_children("TiaoCleanerGround", "Node3D", true, false).size() == 1
		and not story.tiao.paper.visible, "There is one non-interactive cleaner")
	var result: Dictionary = story.day_result()
	_check(calls == ["1 Marta", "4 Marta", "8 Godofredo", "8 Marta"], "Calls happen once at the four approved milestones")
	_check(result.report.served == 12 and result.report.errors == 0, "Report counts twelve successful visits")
	_check(result.story.geraldo_d4 == ("S" if geraldo == -1 else "X"), "Original S/X choice is retained")
	_check(result.story.get("geraldo", {}).get("outcome") == ("taken" if geraldo == -1 else "left_alive"), "Geraldo resolves by the approved branch")
	_check(tested_geraldo_alarm == (geraldo == -1), "Only S starts Geraldo's elevator ride")
	_check(result.report.warnings == int(geraldo == 999), "The report counts the expired essential call once")
	_check(result.report.disappearances == int(geraldo == -1), "Only Geraldo S is counted as a disappearance")
	var reached: bool = scene.hud._report.visible
	scene.cancel_preview()
	scene.queue_free()
	await process_frame
	return reached


func _check_once_godofredo(story: Node) -> void:
	var conversation: Dictionary = story.get("call")
	if conversation.has("tested"):
		return
	conversation["tested"] = true
	_check(conversation.lines == Lines.DAY4_GODOFREDO_CALL and conversation.guest_name.is_empty(),
		"Godofredo delivers the exact interrupted conversation without authorization")
