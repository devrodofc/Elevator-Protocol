extends SceneTree
## F1 (plano de finalização, roteiro v4.1: G04 + G06) jogada na recepção 3D:
## - visitantes entram pela porta esquerda; recusados saem pela direita;
## - a Marta usa a cabine mais distante (Elevator03);
## - cada visitante que subiu em segurança volta pela cabine 2 (E2) e sai pela direita, inclusive no fim do dia;
## - quem sumiu não volta.
## Rodar SEMPRE com --fixed-fps 60:
## Godot --headless --fixed-fps 60 --path . -s res://src/gameplay/reception_25d/tests/reception_circulation_test.gd

const SCENE = "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
const Validator = preload("res://src/shared/scripts/rule_validator.gd")
const MAX_FRAMES: int = 60 * 420

var checks: int = 0
## Member, not a local: GDScript lambdas capture locals by value.
var safe_rides: int = 0
var returns_seen: int = 0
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
	random.repeticoes = 5
	var fixed: DayInteraction = base.interacoes.back().duplicate()
	fixed.botoes_permitidos = PackedInt32Array([999])
	fixed.escolha_livre = true
	var interactions: Array[DayInteraction] = [random, fixed]
	day.interacoes = interactions
	day.marcos_regras = PackedInt32Array([1])
	day.marcos_telefone = PackedInt32Array()
	return day


func _run() -> void:
	_finished(await _scenario(), "F1_CIRCULATION")
	print("F1_CIRCULATION_RESULT checks=%d failures=%d safe=%d returns=%d" % [checks, failures, safe_rides, returns_seen])
	quit(1 if failures > 0 else 0)


func _scenario() -> bool:
	var Presenter = load("res://src/gameplay/reception_25d/scripts/reception_presentation.gd")
	var campaign: Node = root.get_node("CampaignState")
	campaign.reset()
	Presenter.dia_em_andamento = _config()
	var scene = load(SCENE).instantiate()
	root.add_child(scene)
	current_scene = scene
	check(scene.marta.cabin_name == "Elevator03", "Marta uses the farthest cabin (E3)")
	check(scene.returns != null and scene.returns.actor.cabin_name == "Elevator02", "Returns use cabin 2 (E2)")

	var returner_was_visible := false
	var entered_left := 0
	var entered_right := 0
	var exit_x: Array[float] = []
	var last_stage: int = -1
	var confirmed: Dictionary = {}
	var resolved: Dictionary = {}
	scene.watch.ride_resolved.connect(func(result: Dictionary):
		var id: String = result.visit_id
		check(confirmed.has(id) and not resolved.has(id), "Each ride resolves one confirmed occurrence")
		var identity := [result.character_id, result.passenger, result.requested_floor,
			result.dispatched_floor]
		check(confirmed.get(id) == identity, "The ride carries that visit's identity and floors")
		check(result.cabin == &"Elevator01" and result.effective_floor == result.dispatched_floor,
			"A normal arrival reaches the selected floor in cabin 1")
		resolved[id] = true
		var outcome: String = result.outcome
		if outcome in ["arrived", "saved", "saved_basement"]:
			safe_rides += 1)
	for frame in MAX_FRAMES:
		await process_frame
		if not is_instance_valid(scene) or campaign.snapshots.has(1):
			break
		var stage: int = scene.stage
		if stage != last_stage:
			if stage == scene.Stage.WALKING:
				if scene.actor.global_position.x < 0.0:
					entered_left += 1
				else:
					entered_right += 1
			last_stage = stage
		if stage == scene.Stage.EXITING:
			exit_x.append(scene.actor.global_position.x)
		var returner_visible: bool = scene.returns.actor.ground.visible
		if returner_visible and not returner_was_visible:
			returns_seen += 1
			var at: Vector3 = scene.returns.actor.ground.global_position
			check(at.x > 4.0, "Returning visitor appears at the cabin wall (x %.1f)" % at.x)
		returner_was_visible = returner_visible
		if scene.devices.ringing and frame % 30 == 0:
			scene.story._on_phone_clicked()
		if frame % 8 == 0:
			key(KEY_SPACE)
		var desk = scene.desk
		var session = scene.session
		if stage == scene.Stage.AT_SERVICE and desk._can_choose() and desk.badge.available:
			var entry: Dictionary = scene.visit_entry
			var code: int = 999 if entry.get("escolha_livre", false) \
				else Validator.andar_esperado(entry.visitor, entry.dialogue, session.day_number, session.active_rules, entry)
			if code != Validator.DENY_ACTION:
				confirmed[session.current_visit_id] = [
					entry.visitor.id, entry.nome, entry.dialogue.andar_desejado, code,
				]
			desk.select_floor(code)
			desk.confirm_selection()
	check(campaign.snapshots.has(1), "Day finished")
	check(confirmed.size() == resolved.size(), "Each boarding resolves once. Refusals create no ride.")
	check(entered_left == 6 and entered_right == 0, "All 6 visitors came in by the left door (L %d, R %d)" % [entered_left, entered_right])
	check(not exit_x.is_empty(), "A refused visitor walked out")
	if not exit_x.is_empty():
		check(exit_x.back() > 3.0, "Refused visitor left by the right door (x %.1f)" % exit_x.back())
	check(safe_rides >= 1, "At least one safe ride (%d)" % safe_rides)
	check(returns_seen == safe_rides, "One return through cabin 2 per safe ride (%d/%d)" % [returns_seen, safe_rides])
	if is_instance_valid(scene):
		check(scene.returns.is_idle() and scene.returns.pending.is_empty(), "Nobody left upstairs at the end of the day")
	Presenter.dia_em_andamento = null
	return true


## godot-gdscript-headless-testing: a runtime error aborts only the scenario function, which then hands back
## its default (false/null). Counting that as a failure prevents a "failures=0" from a scenario cut halfway.
func _finished(result: Variant, label: String) -> void:
	if result != true:
		failures += 1
		push_error("Scenario did not finish (runtime error?): " + label)
