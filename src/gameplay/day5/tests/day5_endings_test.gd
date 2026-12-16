extends SceneTree
## Run with --headless --fixed-fps 60 --path <temporary project>
##   -s res://src/gameplay/day5/tests/day5_endings_test.gd
## Seletor, textos contra o roteiro, as três sequências e a cena de F6. Os casos inválidos
## imprimem de propósito linhas "ERROR: Dia 5, finais: ...".

const SCRIPT_DOC := "res://docs/game-design/Elevator_Protocol_Roteiro_v4_1.md"
const DIR := "res://src/gameplay/day5/endings/"
const FADE := 0.05

# Carregados em tempo de execução, como nos demais runners.
var selector: GDScript
var texts: GDScript
var sequence: GDScript

var failures: int = 0
var checks: int = 0
var _finished: bool = false
var _reports: Array[int] = []
var _ends: Array[int] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func _run() -> void:
	await _scenario()
	_check(_finished, "O cenário chegou ao fim")
	for frame in 5:
		await process_frame
	print("DAY5_ENDINGS_RESULT checks=", checks, " failures=", failures)
	quit(1 if failures else 0)


func _scenario() -> void:
	selector = load(DIR + "day5_ending_selector.gd")
	texts = load(DIR + "day5_ending_texts.gd")
	sequence = load(DIR + "day5_ending.gd")
	_test_selector()
	_test_texts()
	await _test_good()
	await _test_intermediate()
	for choice: String in ["X", "S"]:
		await _test_bad(choice)
	await _test_refused()
	# Um erro de runtime aborta só a função: sem o true, o cenário conta como inacabado.
	_finished = await _test_preview() == true


func _test_selector() -> void:
	var kinds: Dictionary = selector.Ending
	var valid: Array[Array] = [
		["escaped", "X", kinds.GOOD],
		["escaped", "S", kinds.INTERMEDIATE],
		["captured", "X", kinds.BAD],
		["captured", "S", kinds.BAD],
		[&"escaped", &"X", kinds.GOOD],
	]
	for case in valid:
		var result: Dictionary = selector.select(case[0], case[1])
		var tag := "%s + %s" % [case[0], case[1]]
		_check(result["ending"] == case[2], tag + ": final certo")
		_check(result["error"] == "", tag + ": sem erro")
	for outcome: String in ["escaped", "captured"]:
		for missing: Variant in [null, "", &""]:
			var result: Dictionary = selector.select(outcome, missing)
			var tag := "%s + %s" % [outcome, var_to_str(missing)]
			_check(result["ending"] == kinds.NONE, tag + ": nenhum final")
			_check(String(result["error"]).contains("ausente"), tag + ": erro de ausência")
		for invalid: Variant in ["Z", "x", "s", " X", "S ", "SX", 0, 1, true, false, ["X"]]:
			var result: Dictionary = selector.select(outcome, invalid)
			var tag := "%s + %s" % [outcome, var_to_str(invalid)]
			_check(result["ending"] == kinds.NONE, tag + ": nenhum final")
			_check(String(result["error"]).contains("Geraldo inválida"), tag + ": erro de inválida")
	for outcome: Variant in [null, "", "Escaped", "fled", 1]:
		var result: Dictionary = selector.select(outcome, "X")
		var tag := "desfecho %s" % var_to_str(outcome)
		_check(result["ending"] == kinds.NONE, tag + ": nenhum final")
		_check(String(result["error"]).contains("perseguição inválido"), tag + ": erro")


func _section(from: String, to: String) -> String:
	var text := FileAccess.get_file_as_string(SCRIPT_DOC).replace("\r\n", "\n")
	var start := text.find(from)
	return text.substr(start, text.find(to, start) - start)


func _quoted(text: String) -> String:
	return '> "%s"' % text.replace("\n\n", "\n>\n> ")


func _test_texts() -> void:
	var bad := _section("### D5-FR", "### D5-FB")
	var good := _section("### D5-FB", "### D5-FI")
	var middle := _section("### D5-FI", "## 16.")
	_check(bad.contains(_quoted(texts.BAD_MESSAGE)), "D5-FR: texto do Game Over")
	_check(bad.contains(texts.BAD_TITLE), "D5-FR: Game Over")
	var good_order: Array[String] = []
	good_order.append_array(texts.GOOD_POLICE)
	good_order.append_array(texts.GOOD_EPILOGUE)
	good_order.append(texts.GOOD_MESSAGE)
	var last: int = -1
	for text in good_order:
		var at: int = good.find(_quoted(text).trim_prefix("> ").trim_prefix('"'))
		_check(at > last, "D5-FB: texto exato e na ordem: " + text.left(40))
		last = at
	_check(
		good.contains(_quoted("\n\n".join(texts.GOOD_POLICE).replace("\n\n", '"\n\n"'))),
		"D5-FB: bloco de Geraldo inteiro"
	)
	_check(
		good.contains(_quoted("\n\n".join(texts.GOOD_EPILOGUE).replace("\n\n", '"\n\n"'))),
		"D5-FB: bloco de Godofredo inteiro"
	)
	_check(good.contains(_quoted(texts.GOOD_MESSAGE)), "D5-FB: mensagem inteira")
	_check(middle.contains(_quoted(texts.INTERMEDIATE_LINE)), "D5-FI: fala de Godofredo")
	_check(middle.contains(_quoted(texts.INTERMEDIATE_MESSAGE)), "D5-FI: mensagem inteira")


func _open() -> CanvasLayer:
	var node: CanvasLayer = sequence.new()
	node.fade_time = FADE
	root.add_child(node)
	_reports = []
	_ends = []
	node.report_requested.connect(func(which: int) -> void: _reports.append(which))
	node.finished.connect(func(which: int) -> void: _ends.append(which))
	return node


func _settle(node: CanvasLayer) -> void:
	for frame in 300:
		if not node.is_fading():
			break
		await process_frame
	_check(not node.is_fading(), "O fade termina")
	await process_frame


func _advance(node: CanvasLayer) -> void:
	node.advance()
	# Um fade de saída e, se houver página seguinte, o de entrada.
	await _settle(node)


func _page_is(node: CanvasLayer, title: String, body: String, tag: String) -> void:
	_check(node.visible, tag + ": visível")
	_check(node._title.text == title, tag + ": título")
	_check(node._body.text == body, tag + ": texto")
	_check(is_equal_approx(node._content.modulate.a, 1.0), tag + ": fade de entrada completo")


func _close(node: CanvasLayer) -> void:
	node.queue_free()
	for frame in 3:
		await process_frame


func _test_good() -> void:
	var node := _open()
	_check(not node.visible, "Bom: oculto antes do play")
	_check(node.play("escaped", "X") == OK, "Bom: play")
	_check(node.ending == selector.Ending.GOOD, "Bom: selecionado")
	_check(node.is_fading(), "Bom: entra em fade")
	node.advance()
	await _settle(node)
	_page_is(node, "GERALDO", texts.GOOD_POLICE[0], "Bom: avançar durante o fade não pula")
	_check(not node._retry.visible, "Bom: sem botão de tentar novamente")
	await _advance(node)
	_page_is(node, "GERALDO", texts.GOOD_POLICE[1], "Bom: segunda fala de Geraldo")
	await _advance(node)
	_page_is(node, "", "", "Bom: tela preta")
	await _advance(node)
	_page_is(node, "GODOFREDO", texts.GOOD_EPILOGUE[0], "Bom: epílogo 1")
	await _advance(node)
	_page_is(node, "GODOFREDO", texts.GOOD_EPILOGUE[1], "Bom: epílogo 2")
	_check(_reports.is_empty(), "Bom: relatório não é pedido antes do fim do epílogo")
	await _advance(node)
	_check(_reports == [selector.Ending.GOOD], "Bom: pede o relatório uma vez")
	_check(not node.visible, "Bom: oculto durante o relatório")
	node.advance()
	for frame in 30:
		await process_frame
	_check(not node.visible and _ends.is_empty(), "Bom: espera o relatório, sem andar sozinho")
	node.continue_after_report()
	await _settle(node)
	_page_is(node, "", texts.GOOD_MESSAGE, "Bom: mensagem depois do relatório")
	_check(_ends.is_empty(), "Bom: não termina antes de a mensagem ser dispensada")
	await _advance(node)
	_check(_ends == [selector.Ending.GOOD], "Bom: finished uma vez")
	node.advance()
	for frame in 30:
		await process_frame
	_check(_ends.size() == 1 and _reports.size() == 1, "Bom: nada se repete depois do fim")
	await _close(node)


func _test_intermediate() -> void:
	var node := _open()
	_check(node.play("escaped", "S") == OK, "Intermediário: play")
	await _settle(node)
	_page_is(node, "GODOFREDO", texts.INTERMEDIATE_LINE, "Intermediário: fala")
	# Pelo teclado, pela entrada real.
	var key := InputEventKey.new()
	key.physical_keycode = KEY_SPACE
	key.pressed = true
	root.push_input(key)
	await _settle(node)
	_check(_reports == [selector.Ending.INTERMEDIATE], "Intermediário: Espaço leva ao relatório")
	node.continue_after_report()
	await _settle(node)
	_page_is(node, "", texts.INTERMEDIATE_MESSAGE, "Intermediário: mensagem")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	node._background.gui_input.emit(click)
	await _settle(node)
	_check(
		_ends == [selector.Ending.INTERMEDIATE], "Intermediário: clique termina, finished uma vez"
	)
	await _close(node)


func _test_bad(choice: String) -> void:
	var tag := "Ruim (%s)" % choice
	var node := _open()
	_check(node.play("captured", choice) == OK, tag + ": play")
	node._retry.pressed.emit()
	_check(_ends.is_empty(), tag + ": botão não vale durante o fade")
	await _settle(node)
	_page_is(node, "Game Over", texts.BAD_MESSAGE, tag + ": Game Over")
	_check(node._retry.visible, tag + ": botão de tentar novamente")
	node.advance()
	for frame in 30:
		await process_frame
	_check(_ends.is_empty(), tag + ": só sai pelo botão")
	node._retry.pressed.emit()
	node._retry.pressed.emit()
	_check(_ends == [selector.Ending.BAD], tag + ": finished uma vez, mesmo com clique duplo")
	_check(_reports.is_empty(), tag + ": sem relatório")
	await _close(node)


func _test_refused() -> void:
	var cases: Array[Array] = [
		["escaped", null],
		["escaped", ""],
		["escaped", "Z"],
		["captured", null],
		["captured", "x"],
		["fled", "X"],
	]
	for case in cases:
		var tag := "Recusa %s" % var_to_str(case)
		var node := _open()
		_check(node.play(case[0], case[1]) == ERR_INVALID_DATA, tag + ": ERR_INVALID_DATA")
		_check(not node.error_message.is_empty(), tag + ": mensagem de erro")
		_check(node.ending == selector.Ending.NONE and not node.visible, tag + ": nada na tela")
		for frame in 10:
			await process_frame
		_check(_ends.is_empty() and _reports.is_empty(), tag + ": nenhum sinal")
		await _close(node)
	var busy := _open()
	_check(busy.play("escaped", "X") == OK, "Primeiro play")
	_check(busy.play("captured", "S") == ERR_BUSY, "Segundo play é recusado")
	_check(busy.ending == selector.Ending.GOOD, "Segundo play não troca o final")
	await _close(busy)


func _test_preview() -> Variant:
	var scene: Control = load(DIR + "day5_endings_preview.tscn").instantiate()
	scene.fade_time = FADE
	root.add_child(scene)
	current_scene = scene
	await process_frame
	var expected: Array[String] = ["GOOD", "INTERMEDIATE", "BAD", "BAD"]
	for index in expected.size():
		var tag: String = "F6 " + scene.buttons[index].text
		scene.buttons[index].pressed.emit()
		var requested := false
		for guard in 20:
			if not is_instance_valid(scene.ending):
				break
			while is_instance_valid(scene.ending) and scene.ending.is_fading():
				await process_frame
			await process_frame
			if not is_instance_valid(scene.ending):
				break
			var node: CanvasLayer = scene.ending
			if scene.report.visible:
				requested = true
				scene.report_button.pressed.emit()
			elif node.ending == selector.Ending.BAD:
				node._retry.pressed.emit()
			else:
				node.advance()
		_check(scene.status.text == "finished: " + expected[index], tag + ": chega ao fim")
		_check(requested == (expected[index] != "BAD"), tag + ": relatório só nas fugas")
		_check(scene.menu.visible, tag + ": volta ao menu")
		await process_frame
	for index in [4, 5]:
		scene.buttons[index].pressed.emit()
		_check(
			scene.status.text.contains("Geraldo"),
			"F6 %s: mostra o erro" % scene.buttons[index].text
		)
		_check(scene.menu.visible and scene.ending == null, "F6: erro não inicia final")
	scene.queue_free()
	for frame in 5:
		await process_frame
	return true
