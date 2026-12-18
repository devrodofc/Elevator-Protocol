extends SceneTree
## D3-X-CONTAGEM: uma recusa errada (X quando o certo não era negar) conta como erro de encaminhamento normal.
##  1. Uma recusa errada isolada soma 1/3, mostra a mesma reação e NÃO reinicia o dia.
##  2. Duas recusas erradas + um destino errado: o reinício vem só no 3º erro, depois da fala da Marta.
##  3. Tipos misturados somam no mesmo contador (andar errado, recusa errada, andar errado).
##  4. No atendimento do Rodolfo (4º) o X fica bloqueado, sem contar erro, e a cena obrigatória (descida com
##     o Boris, desaparecimento, Boris volta) sempre acontece. O destino errado dele continua contando.
## Rodar com --fixed-fps 60:
## Godot --headless --fixed-fps 60 --path . -s res://src/gameplay/reception_25d/tests/reception_day3_error_count_test.gd

const SCENE := "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
const DAY3 := "res://src/gameplay/schedules/day3.tres"
const Validator = preload("res://src/shared/scripts/rule_validator.gd")
const MAX_FRAMES: int = 60 * 700
const RODOLFO_SEEDS := [1, 2, 3, 4, 5, 6, 7, 8]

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
	# 1. Uma recusa errada isolada.
	var one: Dictionary = await _play(5, ["x"], {})
	check(one.restarts.is_empty() and one.finished, "A single wrong refusal does not restart the day")
	check(one.max_wrong == 1 and one.warn == 0, "A single wrong refusal counts one routing error, no warning (got %d)" % one.max_wrong)
	check(not one.labels.is_empty() and one.labels[0].contains("1/3"), "The HUD shows 1/3 after the wrong refusal")
	check(one.applied == ["x"], "The wrong refusal was actually applied (%s)" % str(one.applied))
	check(one.served_after_error == one.served_before_error + 1, "The wrongly refused visitor counts as served once")
	check(one.refusals == one.valid_refusals, "A wrong refusal is not recorded as a valid refusal (%d vs %d)" % [one.refusals, one.valid_refusals])

	# 2. Duas recusas erradas + destino errado.
	var three: Dictionary = await _play(5, ["x", "x", "floor"], {})
	check(three.restarts.size() == 1, "Two wrong refusals and one wrong floor restart exactly once")
	if three.restarts.size() == 1:
		var r: Dictionary = three.restarts[0]
		check(r.wrong == 3 and r.warn == 0 and r.wrong_when_failing_began == 3, "The restart comes at the third error")
		check(r.frames_failing > 120, "Marta's complaint plays before the restart (%d frames)" % r.frames_failing)
	check(three.wrong_steps == [1, 2, 3], "No restart before the third error (steps %s)" % str(three.wrong_steps))
	check(three.applied == ["x", "x", "floor"], "All three errors were applied (%s)" % str(three.applied))

	# 3. Tipos misturados somam no mesmo contador, em qualquer ordem.
	for plan in [["floor", "x", "floor"], ["x", "floor", "x"]]:
		var mix: Dictionary = await _play(2, plan, {})
		check(mix.wrong_steps == [1, 2, 3] and mix.restarts.size() == 1,
			"Mixed errors %s share one counter (steps %s, restarts %d)" % [str(plan), str(mix.wrong_steps), mix.restarts.size()])

	# 4. Rodolfo: X bloqueado e cena obrigatória garantida.
	for s in RODOLFO_SEEDS:
		var run: Dictionary = await _play(s, [], {"rodolfo_x": true})
		check(run.rodolfo_seen and not run.rodolfo_x_allowed and not run.rodolfo_x_button,
			"Seed %d: X is disabled for Rodolfo" % s)
		check(run.rodolfo_x_result.is_empty() and run.rodolfo_wrong_after_x == 0,
			"Seed %d: pressing X on Rodolfo is rejected without counting an error" % s)
		check(run.rodolfo_outcome == "taken" and run.rodolfo_boris_returned,
			"Seed %d: Rodolfo descends with Boris and Boris returns (outcome %s)" % [s, run.rodolfo_outcome])
		check(run.finished and run.restarts.is_empty() and run.max_wrong == 0 and run.visits == 12,
			"Seed %d: the day completes after Rodolfo (visits %d)" % [s, run.visits])
	# O destino errado do Rodolfo continua contando um erro, e a cena obrigatória continua acontecendo.
	var wrong_floor: Dictionary = await _play(3, [], {"rodolfo_wrong_floor": true})
	check(wrong_floor.max_wrong == 1 and wrong_floor.rodolfo_outcome == "taken" and wrong_floor.finished,
		"A wrong floor for Rodolfo counts one error and the scene still happens (wrong %d)" % wrong_floor.max_wrong)

	print("DAY3_ERROR_COUNT_RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)


## Oráculo independente do validador (pedido visível + livro de regras).
func _expected_from_book(entry: Dictionary, rules: Array) -> int:
	return Validator.andar_esperado(entry["visitor"], entry["dialogue"], 3, rules, entry)


## plan: erros deliberados em ordem ("x" = recusa errada, "floor" = andar errado), aplicados às próximas
## visitas comuns elegíveis (nem Rodolfo, nem Tião, nem visitas cuja resposta certa seja negar).
func _play(seed_value: int, plan: Array, opts: Dictionary) -> Dictionary:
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
		"visits": 0, "finished": false, "restarts": [], "max_wrong": 0, "warn": 0, "labels": [],
		"applied": [], "wrong_steps": [], "served_before_error": -1, "served_after_error": -1, "refusals": -1,
		"rodolfo_seen": false, "rodolfo_x_allowed": true, "rodolfo_x_button": true, "rodolfo_x_result": {"x": 1},
		"rodolfo_wrong_after_x": -1, "valid_refusals": 0, "rodolfo_outcome": "", "rodolfo_boris_returned": false,
	}
	var pending: Array = plan.duplicate()
	var decided_for := ""
	var fail_start := -1
	var failing_wrong := 0
	var last := {"served": 0, "wrong": 0, "warn": 0, "fired": false}
	var last_wrong := 0
	var rodolfo_wrong_floor: bool = opts.get("rodolfo_wrong_floor", false)
	for frame in MAX_FRAMES:
		await process_frame
		if current_scene != scene or not is_instance_valid(scene):
			out.restarts.append({
				"served": last.served, "wrong": last.wrong, "warn": last.warn,
				"frames_failing": frame - fail_start if fail_start >= 0 else -1,
				"wrong_when_failing_began": failing_wrong,
			})
			break
		var session = scene.session
		var story = scene.story
		out.max_wrong = maxi(out.max_wrong, session.wrong_dispatches)
		out.warn = maxi(out.warn, story.warnings)
		last = {"served": session.served_count, "wrong": session.wrong_dispatches, "warn": story.warnings}
		if session.wrong_dispatches != last_wrong:
			out.wrong_steps.append(session.wrong_dispatches)
			out.labels.append(scene.hud.wrong_dispatches_label.text)
			last_wrong = session.wrong_dispatches
		if out.rodolfo_seen and session.served_count == 4 and scene.stage == scene.Stage.AT_SERVICE \
				and out.rodolfo_outcome.is_empty():
			out.rodolfo_outcome = str(story._outcomes.get("rodolfo", {}).get("outcome", ""))
			out.rodolfo_boris_returned = story.boris.ground.is_visible_in_tree() \
				and not story.boris.busy
		if scene.hud._report.visible:
			out.finished = true
			out.refusals = story.day_result().report.refusals
			break
		if scene.stage == scene.Stage.FAILING and fail_start < 0:
			fail_start = frame
			failing_wrong = session.wrong_dispatches
		if scene.devices.ringing:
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
		var is_rodolfo: bool = session.served_count == 3 and entry.get("nome", "") == "Rodolfo"
		if is_rodolfo:
			out.rodolfo_seen = true
			out.rodolfo_x_allowed = session.is_choice_allowed(Validator.DENY_ACTION)
			out.rodolfo_x_button = scene.desk.buttons[Validator.DENY_ACTION].available
			if opts.get("rodolfo_x", false):
				var before: int = session.wrong_dispatches
				scene.desk.select_floor(Validator.DENY_ACTION)
				scene.desk.confirm_selection()
				await process_frame
				out.rodolfo_x_result = session.submit_decision(session.current_visit_id, Validator.DENY_ACTION)
				out.rodolfo_wrong_after_x = session.wrong_dispatches - before
			if rodolfo_wrong_floor:
				code = 1 if expected != 1 else 2
		elif not free and not pending.is_empty() and expected != Validator.DENY_ACTION:
			var kind: String = pending.pop_front()
			out.applied.append(kind)
			out.served_before_error = session.served_count
			code = Validator.DENY_ACTION if kind == "x" else (1 if expected != 1 else 2)
		out.visits += 1
		if not free and code == Validator.DENY_ACTION and expected == Validator.DENY_ACTION:
			out.valid_refusals += 1
		scene.desk.select_floor(code)
		scene.desk.confirm_selection()
		if out.served_before_error >= 0 and out.served_after_error < 0 and out.applied.size() == 1 and plan.size() == 1:
			for i in 120:
				await process_frame
				if session.served_count > out.served_before_error:
					break
			out.served_after_error = session.served_count
	presenter.dia_em_andamento = null
	return out


func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)
