extends SceneTree
## F3 (plano de finalização, roteiro v4.1): Dia 2 da campanha jogado duas vezes na recepção 3D.
## A: Lucas mandado ao subsolo (S), sem apertar o alarme. B: Lucas mandado embora (X), alarme apertado na sabotagem.
## Confere: 10 visitas; duas regras antes do 1º visitante; a 3ª por telefone depois do 6º; origens distintas;
## sabotagem antes da discussão, que vem depois do 4º; instrução do Lucas na prancheta; Lucas só S/X; relatório
## com "?" só quando ele desceu; escolha guardada no CampaignState.
## Rodar SEMPRE com --fixed-fps 60:
## Godot --headless --fixed-fps 60 --path . -s res://src/gameplay/reception_25d/tests/reception_day2_test.gd

const SCENE = "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
const Validator = preload("res://src/shared/scripts/rule_validator.gd")
const MAX_FRAMES: int = 60 * 900

var checks: int = 0
var failures: int = 0
var sabotages: int = 0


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
	_finished(await _play("A", -1, false), "A")
	_finished(await _play("B", 999, true), "B")
	seed(56)
	_finished(await _play("BUG-D2-001", 999, false, true), "BUG-D2-001")
	print("F3_DAY2_RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _effective(session) -> Array:
	var rules: Array = []
	for rule in session.active_rules:
		if rule.tem_efeito():
			rules.append(rule)
	return rules


func _play(label: String, lucas_code: int, press_alarm: bool, miss_guest := false) -> bool:
	var Presenter = load("res://src/gameplay/reception_25d/scripts/reception_presentation.gd")
	load("res://src/gameplay/reception_25d/scripts/reception_3d.gd")._retry_day = 0
	var campaign: Node = root.get_node("CampaignState")
	campaign.reset()
	Presenter.dia_em_andamento = load("res://src/gameplay/schedules/campaign/campaign_day2.tres")
	var scene = load(SCENE).instantiate()
	root.add_child(scene)
	current_scene = scene
	sabotages = 0
	scene.watch.anomaly_started.connect(func(): sabotages += 1)
	check(scene.session.day_number == 2 and scene.session.queue_data.size() == 10, "%s: day 2 with 10 visits" % label)

	var rules_before_first := -1
	var opening_call_before_visit := false
	var rules_after_phone := -1
	var phone_rang_at := -1
	var beat_at := -1
	var sabotage_before_beat := false
	var note_on_board := false
	var lucas_only_sx := false
	var lucas_confirmed_after_line := false
	var alarm_pressed := false
	var lucas_alarm_blocked := false
	var confrontation_positions := false
	for frame in MAX_FRAMES:
		await process_frame
		if not is_instance_valid(scene) or campaign.snapshots.has(2):
			break
		var session = scene.session
		var story = scene.story
		if story.call_active and story.call.get("at", -1) == 0:
			opening_call_before_visit = session.state == session.State.INTRO
		if rules_before_first == -1 and session.state == session.State.ARRIVING and session.served_count == 0:
			rules_before_first = _effective(session).size()
		if scene.devices.ringing and story.call.get("kind") == "essential" and phone_rang_at == -1:
			phone_rang_at = session.served_count
		if phone_rang_at != -1 and rules_after_phone == -1 and _effective(session).size() == 3:
			rules_after_phone = session.served_count
		if story.godofredo.paper.visible and beat_at == -1 and session.served_count >= 1 and story._beat_done:
			beat_at = session.served_count
			sabotage_before_beat = sabotages >= 1
		if story.godofredo.ground.visible and scene.marta.paper.visible and session.served_count == 4:
			var desk_x: float = scene.service_point.global_position.x
			confrontation_positions = (
				story.godofredo.ground.global_position.x < desk_x
				and scene.marta.ground.global_position.x > desk_x
				and scene.marta.cabin.name == "Elevator03"
				and not story.godofredo.paper.visible
			)
		if scene.watch.active_ride.get("event") == "lucas_d2" and not lucas_alarm_blocked:
			var warnings: int = story.warnings
			scene.devices.alarm_clicked.emit()
			lucas_alarm_blocked = scene.watch.alarm_locked and not scene.watch.alarm_open \
				and not scene._has_elevator_occupant() and story.warnings == warnings
		for rule in session.active_rules:
			if rule.texto_prancheta == "Entrega para Marta? Encaminhar ao Subsolo.":
				note_on_board = true
		if press_alarm and scene.watch.alarm_open and not alarm_pressed and scene.watch.title.text.begins_with("!!"):
			alarm_pressed = true
			scene.devices.alarm_clicked.emit()
		if scene.devices.ringing and frame % 30 == 0 \
				and not (miss_guest and story.call.get("kind") == "guest"):
			story._on_phone_clicked()
		if frame % 8 == 0:
			key(KEY_SPACE)
		var desk = scene.desk
		if scene.stage == scene.Stage.AT_SERVICE and desk._can_choose():
			var entry: Dictionary = scene.visit_entry
			var code: int
			if entry.get("evento", "") == "lucas_d2":
				lucas_only_sx = session.is_choice_allowed(-1) and session.is_choice_allowed(999) \
					and not session.is_choice_allowed(1) and not session.is_choice_allowed(6)
				code = lucas_code
			else:
				code = Validator.andar_esperado(entry.visitor, entry.dialogue, session.day_number, session.active_rules, entry)
			if desk.selected_floor != code:
				desk.select_floor(code)
			if desk.confirm.available:
				if entry.get("evento", "") == "lucas_d2":
					var dialogue: CanvasLayer = desk.paper.dialogue
					lucas_confirmed_after_line = dialogue._page == dialogue._pages.size() - 1 \
						and dialogue._live_ratio >= 1.0 and not dialogue._skip_hint.visible
				desk.confirm_selection()

	check(rules_before_first == 2, "%s: two rules active before the first visitor (got %d)" % [label, rules_before_first])
	check(opening_call_before_visit, "%s: Godofredo's first call precedes the first visit" % label)
	check(phone_rang_at == 6, "%s: Marta's essential call after the 6th visit (got %d)" % [label, phone_rang_at])
	check(rules_after_phone == 6, "%s: third rule active after the call (got %d)" % [label, rules_after_phone])
	check(beat_at == 4, "%s: confrontation after the 4th visit (got %d)" % [label, beat_at])
	check(sabotage_before_beat, "%s: a sabotage happened before the confrontation" % label)
	check(confrontation_positions, "%s: Godofredo left, Marta right from E3, one balloon" % label)
	check(sabotages <= 2, "%s: at most 2 sabotages (%d)" % [label, sabotages])
	check(note_on_board, "%s: Lucas instruction on the clipboard" % label)
	check(lucas_only_sx, "%s: Lucas only S or X" % label)
	if lucas_code == -1:
		check(lucas_alarm_blocked, "%s: Lucas's ride cannot be interrupted or penalized" % label)
	check(lucas_confirmed_after_line, "%s: Lucas can confirm the chosen destination after his last page" % label)
	if is_instance_valid(scene):
		if miss_guest:
			check(scene.story.missed == 1 and scene.story.guard.convidados.is_empty(),
				"%s: the missed authorization grants no access" % label)
		var origins: Dictionary = {}
		for rule in _effective(scene.session):
			check(not origins.has(rule.andar_pedido), "%s: distinct rule origins" % label)
			origins[rule.andar_pedido] = true
		if press_alarm and alarm_pressed:
			check(scene.story._sabotage_alarmed, "%s: Godofredo's 'alarm' variant was used" % label)
	check(campaign.get_choice("lucas_d2") == lucas_code, "%s: Lucas choice stored" % label)
	check(campaign.snapshots.has(2), "%s: day 2 report recorded" % label)
	if campaign.snapshots.has(2):
		var report: Dictionary = campaign.snapshots[2]
		check(report.atendidos == 10, "%s: 10 served (got %d)" % [label, report.atendidos])
		check(report.incerto == (lucas_code == -1), "%s: '?' only when Lucas went down" % label)
		check(report.erros == 0, "%s: no errors (Lucas's choice is never an error)" % label)
	# O relatório confirmado também inicia a transição. O próximo cenário precisa começar sem fade.
	var transition := root.get_node("SceneTransition")
	if transition.is_busy():
		await transition.finished
	Presenter.dia_em_andamento = null
	if is_instance_valid(current_scene):
		current_scene.queue_free()
	for i in 5:
		await process_frame
	return true


## godot-gdscript-headless-testing: a runtime error aborts only the scenario function, which then hands back
## its default (false/null). Counting that as a failure prevents a "failures=0" from a scenario cut halfway.
func _finished(result: Variant, label: String) -> void:
	if result != true:
		failures += 1
		push_error("Scenario did not finish (runtime error?): " + label)
