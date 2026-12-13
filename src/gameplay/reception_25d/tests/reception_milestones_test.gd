extends SceneTree
## F0 (plano de finalização, roteiro v4.1) na recepção 3D: agenda por marcos jogada de ponta a ponta.
## Regra de abertura (marco 0) dita pela Marta na introdução, regra por telefone (chamada essencial) depois do
## 2º atendimento, visita roteirizada só com S/X (escolha livre guardada no CampaignState) e o relatório do dia
## registrado no CampaignState. Rodar SEMPRE com --fixed-fps 60:
## Godot --headless --fixed-fps 60 --path . -s res://src/gameplay/reception_25d/tests/reception_milestones_test.gd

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
	_finished(await _scenario(), "F0_MILESTONES")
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
		if scene.stage == scene.Stage.AT_SERVICE and desk._can_choose() and desk.badge.available:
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


## godot-gdscript-headless-testing: a runtime error aborts only the scenario function, which then hands back
## its default (false/null). Counting that as a failure prevents a "failures=0" from a scenario cut halfway.
func _finished(result: Variant, label: String) -> void:
	if result != true:
		failures += 1
		push_error("Scenario did not finish (runtime error?): " + label)
