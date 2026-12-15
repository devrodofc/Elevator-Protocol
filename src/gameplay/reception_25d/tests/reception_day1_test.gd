extends SceneTree
## F2 (plano de finalização, roteiro v4.1): Dia 1 da campanha jogado de ponta a ponta na recepção 3D.
## Marta abre e sai, Godofredo vem depois (regra do 6º), regras depois do 1º e do 3º atendimento (RH e Marketing),
## nenhum desvio de elevador, S errado de visitante comum não desce (erro + sai pela direita), Lucas só com S,
## Marta busca o Lucas pela E3, ele sai vivo pela direita, relatório no CampaignState.
## Rodar SEMPRE com --fixed-fps 60:
## Godot --headless --fixed-fps 60 --path . -s res://src/gameplay/reception_25d/tests/reception_day1_test.gd

const SCENE = "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
const Validator = preload("res://src/shared/scripts/rule_validator.gd")
const MAX_FRAMES: int = 60 * 600

var checks: int = 0
var failures: int = 0
var takeovers: int = 0
var outcomes: Array[String] = []


func _initialize() -> void:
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


func _scenario() -> bool:
	var Presenter = load("res://src/gameplay/reception_25d/scripts/reception_presentation.gd")
	load("res://src/gameplay/reception_25d/scripts/reception_3d.gd")._retry_day = 0
	var campaign: Node = root.get_node("CampaignState")
	campaign.reset()
	Presenter.dia_em_andamento = null
	var scene = load(SCENE).instantiate()
	root.add_child(scene)
	current_scene = scene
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
	var wrong_left_right := false
	var lucas_only_s := false
	var lucas_actor_seen := false
	var lucas_left_x := -99.0
	var lucas_parting_seen := false
	var lucas_balloon_moving := false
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
		if answered_wrong_s and not wrong_left_right and scene.stage == scene.Stage.EXITING:
			wrong_left_right = scene.actor.global_position.x > 3.0
		var moving: bool = scene.stage in [scene.Stage.TO_CABIN, scene.Stage.WAITING_FOR_CABIN, scene.Stage.ENTERING_CABIN]
		if str(scene.visit_entry.get("evento", "")) == "lucas_d1":
			if scene.stage == scene.Stage.AT_SERVICE and not scene.desk.result.is_empty() and scene.desk.paper.visible:
				lucas_parting_seen = true
			if moving and scene.desk.paper.visible:
				lucas_balloon_moving = true
			if moving:
				lucas_done = true
		if lucas_done and scene.desk.buttons[-1].available and str(scene.visit_entry.get("evento", "")) != "lucas_d1":
			s_reopened = true
		var lucas = scene.get_node_or_null("Lucas")
		if lucas and lucas.ground.visible:
			lucas_actor_seen = true
			lucas_left_x = lucas.ground.global_position.x
		if scene.devices.ringing and frame % 30 == 0:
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
		check(origins == [2, 4], "Day 1 rules are RH (2) and Marketing (4) (got %s)" % [origins])
		var book_text: String = scene.desk.modal.left_page.get_parsed_text()
		check(scene.story.guard != null and scene.story.guard.texto_prancheta in book_text,
			"Godofredo's 6th-floor rule is in the book")
	check(takeovers == 0, "No elevator takeover on day 1 (%d)" % takeovers)
	check(s_blocked_common, "Day 1 common visit: S is disabled, selects nothing and is not an error")
	check(s_enabled_for_lucas, "Lucas: S enabled while X and the other destinations stay disabled")
	check(lucas_done and not s_reopened, "After Lucas, S stays disabled again")
	check(not outcomes.has("taken"), "Nobody disappears on day 1")
	check(outcomes.count("basement") == 1, "Only Lucas goes down (basement rides: %d)" % outcomes.count("basement"))
	check(lucas_only_s, "Lucas: only S is allowed")
	check(lucas_parting_seen, "Lucas says his parting line at the desk after the dispatch")
	check(not lucas_balloon_moving, "No balloon stays on Lucas while he walks to or boards E1")
	check(lucas_actor_seen, "Marta comes back with Lucas")
	check(lucas_left_x > 3.0, "Lucas leaves alive by the right door (last x %.1f)" % lucas_left_x)
	check(campaign.snapshots.has(1), "Day 1 report recorded")
	if campaign.snapshots.has(1):
		var report: Dictionary = campaign.snapshots[1]
		check(report.atendidos == 6 and report.subsolo == 1 and report.desaparecidos == 0 and report.erros == 0,
			"Report: 6 served, 1 sent down (Lucas), 0 missing, 0 errors (got %s)" % [report])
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
