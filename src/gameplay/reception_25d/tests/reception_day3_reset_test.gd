extends SceneTree
## D3-RESET: o Dia 3 só reinicia depois de falhas reais do jogador (roteiro v4.1, D3-R e G06/G08).
##  1. Jogada perfeita (decisão correta para o pedido e o livro de regras vigentes, sem consultar o validador)
##     em várias sementes: o contador de encaminhamentos incorretos e o de advertências nunca sobem e o dia
##     chega ao relatório, sem reinício.
##  2. Três encaminhamentos incorretos reais: o reinício só ocorre na terceira falha e depois da fala da Marta;
##     a nova tentativa (retry) vai até o fim, inclusive o atendimento do Rodolfo.
##  3. Ligações perdidas: cada expiração soma uma advertência, a decisão seguinte fica bloqueada enquanto a
##     ligação indispensável da Marta não for ouvida e o reinício só ocorre na terceira advertência, após a fala.
## Rodar com --fixed-fps 60:
## Godot --headless --fixed-fps 60 --path . -s res://src/gameplay/reception_25d/tests/reception_day3_reset_test.gd

const SCENE := "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
const DAY3 := "res://src/gameplay/schedules/day3.tres"
const Validator = preload("res://src/shared/scripts/rule_validator.gd")
const PhoneRuleScript = preload("res://src/gameplay/scripts/phone_rule.gd")
const MAX_FRAMES: int = 60 * 700
## Inclui sorteios com RH 2→1 junto de Refeitório 1→X (1, 5, 8) e com as outras combinações do banco.
const PERFECT_SEEDS := [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]
const WRONG_SEED := 5
const IGNORE_SEEDS := [1, 2]

var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	root.get_node("Locale").call_deferred("apply_language", "pt_BR")
	call_deferred("_run")


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func _run() -> void:
	for s in PERFECT_SEEDS:
		var run: Dictionary = await _play(s, {})
		check(run.finished and run.restarts.is_empty(),
			"Seed %d: perfect play reaches the report without a restart (visits %d, restarts %d)" % [
				s, run.visits, run.restarts.size()])
		check(run.visits == 12, "Seed %d: twelve visits served (got %d)" % [s, run.visits])
		check(run.max_wrong == 0, "Seed %d: perfect play never raises the routing-error counter (got %d)" % [s, run.max_wrong])
		check(run.max_warn == 0, "Seed %d: perfect play with every call answered adds no warning (got %d)" % [s, run.max_warn])
		check(run.mismatches == 0, "Seed %d: the validator accepts every decision made from the visible request and book" % s)

	var wrong: Dictionary = await _play(WRONG_SEED, {"wrong_floors": 3, "retry": true})
	check(wrong.restarts.size() == 1, "Three wrong destinations restart the day exactly once (got %d)" % wrong.restarts.size())
	if wrong.restarts.size() == 1:
		var restart: Dictionary = wrong.restarts[0]
		check(restart.wrong == 3 and restart.warn == 0, "The restart happens at the third routing error, no warning involved")
		check(restart.served == 2 and restart.wrong_when_failing_began == 3, "No restart before the third wrong decision")
		check(restart.frames_failing > 120, "Marta's complaint plays before the restart (%d frames)" % restart.frames_failing)
	check(wrong.max_wrong_before_restart == 3, "The counter reached 3 only through three confirmed wrong decisions")
	check(wrong.finished and wrong.visits == 12 and wrong.max_wrong == 0 and wrong.max_warn == 0,
		"The retried day starts clean and reaches the report, past Rodolfo (visits %d)" % wrong.visits)

	for s in IGNORE_SEEDS:
		var ignored: Dictionary = await _play(s, {"answer_phone": false})
		check(ignored.restarts.size() == 1, "Seed %d: ignoring the phone ends in one restart (got %d)" % [s, ignored.restarts.size()])
		if ignored.restarts.size() == 1:
			var fired: Dictionary = ignored.restarts[0]
			check(fired.warn == 3 and fired.fired and fired.wrong == 0,
				"Seed %d: the restart comes at the third warning and without routing errors (warn %d, wrong %d)" % [s, fired.warn, fired.wrong])
			check(fired.frames_failing > 30, "Seed %d: Marta's phone complaint plays before the restart (%d frames)" % [s, fired.frames_failing])
			check(fired.served == 2 and ignored.visits == 2,
				"Seed %d: no decision is possible while Marta's essential call is pending (served %d)" % [s, fired.served])
			check(ignored.warn_steps == [1, 2, 3],
				"Seed %d: each missed call adds exactly one warning (steps %s)" % [s, str(ignored.warn_steps)])
	print("DAY3_RESET_RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)


## Oráculo independente do validador: só usa o pedido que o jogador ouve e as regras do livro.
func _expected_from_book(entry: Dictionary, rules: Array) -> int:
	var visitor: VisitorData = entry["visitor"]
	if visitor.has_tag("intruder") or visitor.has_tag("deny_access"):
		return Validator.DENY_ACTION
	if visitor.has_tag("send_to_basement"):
		return -1
	var request: int = entry["dialogue"].andar_desejado if entry.get("dialogue") != null else 1
	var target := request
	for rule in rules:
		if not rule is PhoneRuleScript and rule.tem_efeito() and rule.andar_pedido == request:
			target = rule.andar_destino
	for rule in rules:
		if rule is PhoneRuleScript and rule.modo == PhoneRuleScript.Modo.GUARDA and request == rule.andar:
			target = Validator.DENY_ACTION
	for rule in rules:
		if rule is PhoneRuleScript and rule.modo == PhoneRuleScript.Modo.CONVIDADO \
				and request == rule.andar and str(entry.get("nome", "")) == rule.nome:
			target = rule.destino_convidado
	return target


## opts: answer_phone (true), wrong_floors (0), retry (false).
func _play(seed_value: int, opts: Dictionary) -> Dictionary:
	var answer_phone: bool = opts.get("answer_phone", true)
	var wrong_floors: int = opts.get("wrong_floors", 0)
	var retry: bool = opts.get("retry", false)
	var presenter = load("res://src/gameplay/reception_25d/scripts/reception_presentation.gd")
	load("res://src/gameplay/reception_25d/scripts/story_director.gd").heard = {}
	root.get_node("CampaignState").reset()
	seed(seed_value)
	presenter.dia_em_andamento = load(DAY3)
	change_scene_to_file(SCENE)
	await scene_changed
	var scene := current_scene
	scene.story._rng.seed = seed_value
	var out := {
		"visits": 0, "finished": false, "restarts": [], "max_wrong": 0, "max_warn": 0,
		"mismatches": 0, "warn_steps": [], "max_wrong_before_restart": 0,
	}
	var decided_for := ""
	var fail_start := -1
	var failing_wrong := 0
	var last := {"stage": "", "served": 0, "wrong": 0, "warn": 0, "fired": false}
	var last_warn := 0
	for frame in MAX_FRAMES:
		await process_frame
		if current_scene != scene or not is_instance_valid(scene):
			out.restarts.append({
				"served": last.served, "wrong": last.wrong, "warn": last.warn, "fired": last.fired,
				"frames_failing": frame - fail_start if fail_start >= 0 else -1,
				"wrong_when_failing_began": failing_wrong,
			})
			out.max_wrong_before_restart = maxi(out.max_wrong_before_restart, last.wrong)
			if not retry:
				break
			while current_scene == null or current_scene == scene:
				await process_frame
			await process_frame
			scene = current_scene
			scene.story._rng.seed = seed_value + 1000
			wrong_floors = 0
			decided_for = ""
			fail_start = -1
			out.visits = 0
			out.max_wrong = 0
			out.max_warn = 0
			last_warn = 0
			continue
		var session = scene.session
		var story = scene.story
		out.max_wrong = maxi(out.max_wrong, session.wrong_dispatches)
		out.max_warn = maxi(out.max_warn, story.warnings)
		last = {"stage": scene.stage, "served": session.served_count, "wrong": session.wrong_dispatches,
			"warn": story.warnings, "fired": story._fired}
		if story.warnings != last_warn:
			out.warn_steps.append(story.warnings)
			last_warn = story.warnings
		if scene.hud._report.visible:
			out.finished = true
			break
		if scene.stage == scene.Stage.FAILING and fail_start < 0:
			fail_start = frame
			failing_wrong = session.wrong_dispatches
		if scene.devices.ringing and answer_phone:
			scene.devices.phone_clicked.emit()
		if frame % 8 == 0:
			_key(KEY_SPACE)
		if scene.stage != scene.Stage.AT_SERVICE or not scene.desk._can_choose() or scene.desk._waiting_closing_line:
			continue
		var id: String = scene.visit_id
		if id == decided_for:
			continue
		decided_for = id
		var entry: Dictionary = scene.visit_entry
		var rules: Array = session.active_rules
		var free: bool = entry.get("escolha_livre", false)
		var expected := _expected_from_book(entry, rules)
		var code := -1 if free else expected
		if not free:
			out.mismatches += int(expected != Validator.andar_esperado(entry.visitor, entry.dialogue, 3, rules, entry))
		if not free and wrong_floors > 0 and expected != Validator.DENY_ACTION:
			wrong_floors -= 1
			code = 1 if expected != 1 else 2
		out.visits += 1
		scene.desk.select_floor(code)
		scene.desk.confirm_selection()
	presenter.dia_em_andamento = null
	return out


func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)
