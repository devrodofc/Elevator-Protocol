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


func _day_three(retry: bool) -> bool:
	var previous := current_scene
	current_scene = null
	if is_instance_valid(previous):
		previous.queue_free()
		await process_frame
	var presenter = load("res://src/gameplay/reception_25d/scripts/reception_presentation.gd")
	seed(4203)
	if retry:
		var save_dir := DirAccess.create_temp("elevator-day3-boris")
		if save_dir == null:
			return false
		var store := CampaignSaveStore.new(save_dir.get_current_dir())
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
		if scene.stage == scene.Stage.CONCLUDING:
			break
		if scene.watch.riding and scene.watch.active_ride.get("passenger") in ["Rodolfo", "Seu Tião"] \
				and scene.watch._ride_outcome == "taken":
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
		if scene.devices.ringing:
			var kind: String = story.call.get("kind", "")
			if kind == "guest":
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
			scene.desk.select_floor(code)
			scene.desk.confirm_selection()
	if retry:
		check(false, "Third expiration did not restart the shift")
		return true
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
