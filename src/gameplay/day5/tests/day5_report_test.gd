extends SceneTree
## Rodar com --headless --fixed-fps 60 e XDG_* isolados.

const Campaign := preload("res://src/gameplay/day5/scripts/day5_campaign.gd")
const Selector := preload("res://src/gameplay/day5/endings/day5_ending_selector.gd")
const Texts := preload("res://src/gameplay/day5/endings/day5_ending_texts.gd")

var _checks := 0
var _failures := 0
var _state: Node


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, hint: String) -> bool:
	_checks += 1
	if not ok:
		_failures += 1
		push_error(hint)
	return ok


func _run() -> void:
	_state = root.get_node(^"CampaignState")
	_check(await _escape(false), "Final bom percorreu a sequência inteira")
	_check(await _escape(true), "Final intermediário percorreu a sequência inteira")
	_check(await _captured(), "Final ruim percorreu a sequência inteira")
	_check(await _empty(), "Relatório vazio percorreu a sequência inteira")
	if is_instance_valid(current_scene):
		current_scene.queue_free()
	await process_frame
	print("DAY5_REPORT_RESULT checks=%d failures=%d" % [_checks, _failures])
	quit(int(_failures > 0))


func _open(scene: Node) -> void:
	if is_instance_valid(current_scene):
		current_scene.free()
	root.add_child(scene)
	current_scene = scene


func _wait_scene(path: String) -> bool:
	for frame in 900:
		if is_instance_valid(current_scene) and current_scene.scene_file_path == path:
			if not root.get_node(^"SceneTransition").is_busy():
				return true
		await process_frame
	return false


func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)


func _click(target: Control) -> void:
	var point := target.get_global_rect().get_center()
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event, true)


func _history(intermediate: bool) -> void:
	(
		_state
		. restore_history(
			[
				{
					"day": 1,
					"report":
					{
						"served": 6,
						"errors": 2,
						"warnings": 1,
						"basement_dispatches": 1,
						"rescues": 0,
						"disappearances": 0,
						"refusals": 1,
						"missed_calls": 1,
					}
				},
				{
					"day": 2,
					"report":
					{
						"served": 10,
						"errors": 0,
						"warnings": 0,
						"basement_dispatches": 2,
						"rescues": 1,
						"disappearances": 0,
						"refusals": 1,
						"missed_calls": 0,
					},
					"story": {"uncertain_fate": intermediate}
				},
				{
					"day": 3,
					"report":
					{
						"served": 12,
						"errors": 1,
						"warnings": 2,
						"basement_dispatches": 2,
						"rescues": 1,
						"disappearances": 1,
						"refusals": 0,
						"missed_calls": 1,
					}
				},
				{
					"day": 4,
					"report":
					{
						"served": 12,
						"errors": 0,
						"warnings": 0,
						"basement_dispatches": int(intermediate),
						"rescues": 0,
						"disappearances": 0,
						"refusals": int(not intermediate),
						"missed_calls": 0,
					},
					"story": {"geraldo_d4": "S" if intermediate else "X"}
				},
			]
		)
	)


func _escape(intermediate: bool) -> bool:
	root.get_node(^"Locale").apply_language("en" if intermediate else "pt_BR")
	_history(intermediate)
	var epilogue = load(Campaign.EPILOGUE_SCENE).instantiate()
	epilogue.walk_speed = 5.0
	epilogue.turn_time = 0.1
	epilogue.door_wait = 0.1
	epilogue.outside_fade = 0.1
	_open(epilogue)
	var final_message := Texts.INTERMEDIATE_MESSAGE if intermediate else Texts.GOOD_MESSAGE
	var shown := false
	for frame in 1800:
		if epilogue.screen and epilogue.screen._body.text == final_message:
			if not epilogue.screen.is_fading():
				shown = true
				break
		elif frame % 8 == 0:
			_key(KEY_SPACE)
		await process_frame
	if not _check(shown and current_scene == epilogue, "Mensagem final veio antes do relatório"):
		return false
	_key(KEY_SPACE)
	if not _check(await _wait_scene(Campaign.REPORT_SCENE), "Mensagem final levou ao relatório"):
		return false

	var report := current_scene
	var grid: GridContainer = report.get_node(^"%Counters")
	var served: Array[String] = []
	for column in range(1, 6):
		served.append(grid.get_child(6 + column).text)
	_check(served == ["40", "6", "10", "12", "12"], "Somente os quatro turnos somam 40")
	_check(grid.get_child(13).text == "3", "Erros acumulados")
	_check(grid.get_child(19).text == "3", "Advertências acumuladas")
	_check(grid.get_child(25).text == ("6" if intermediate else "5"), "Envios a S acumulados")
	_check(grid.get_child(31).text == "2", "Resgates pelo alarme acumulados")
	_check(
		grid.get_child(37).text == ("1 ?" if intermediate else "1"), "Desaparecimentos históricos"
	)
	_check(grid.get_child(40).text == "1", "Resgate no final preserva o desaparecimento do Dia 3")
	_check(grid.get_child(43).text == ("2" if intermediate else "3"), "Recusas acumuladas")
	_check(grid.get_child(49).text == "2", "Ligações perdidas acumuladas")
	_check(
		report.get_node(^"%Uncertain").visible == intermediate, "Incerteza sinalizada se registrada"
	)
	_check(not report.get_node(^"%Incomplete").visible, "Dados completos sem aviso de lacuna")
	_check(
		(
			report.get_node(^"%Heading").text
			== ("FINAL REPORT" if intermediate else "RELATÓRIO FINAL")
		),
		"Título no locale selecionado"
	)
	_check(
		(
			report.get_node(^"%Ending").text
			== ("Intermediate ending" if intermediate else "Final bom")
		),
		"Desfecho apresentado no locale selecionado"
	)
	_check(
		(
			grid.get_child(24).text
			== ("Sent to the Basement" if intermediate else "Enviados ao Subsolo")
		),
		"Campo de Subsolo segue a terminologia"
	)
	_check(
		report.get_node(^"%Next").text == ("Credits" if intermediate else "Créditos"), "Ação PT/EN"
	)
	_check(_state.snapshots.is_empty(), "Relatório preserva os dados após sair da campanha")
	if intermediate:
		_click(report.get_node(^"%Next"))
	else:
		_key(KEY_SPACE)
	if not _check(await _wait_scene(Campaign.CREDITS_SCENE), "Relatório levou aos créditos"):
		return false
	_key(KEY_ESCAPE)
	return _check(
		await _wait_scene(root.get_node(^"CampaignRun").URBAN_MENU_SCENE),
		"Esc nos créditos voltou ao menu"
	)


func _captured() -> bool:
	root.get_node(^"Locale").apply_language("pt_BR")
	_history(true)
	var before: Dictionary = _state.snapshots.duplicate(true)
	var subsolo = load(Campaign.SUBSOLO_SCENE).instantiate()
	_open(subsolo)
	subsolo.start_in_subsolo()
	var finale = subsolo.get_node("Finale")
	finale.turn_time = 0.1
	finale.hold_time = 0.1
	finale.fade_time = 0.1
	subsolo.chaser.captured.emit()
	for frame in 600:
		if finale.screen and not finale.screen.is_fading():
			break
		await process_frame
	if not _check(
		is_instance_valid(finale.screen) and finale.screen.visible, "Game Over da captura"
	):
		return false
	_check(finale.screen._body.text == Texts.BAD_MESSAGE, "Texto de captura aparece na cena")
	var visited: Array[String] = []
	var on_change := func() -> void: visited.append(current_scene.scene_file_path)
	scene_changed.connect(on_change)
	finale.screen._retry.pressed.emit()
	var retried := await _wait_scene(Campaign.RECEPTION_SCENE)
	scene_changed.disconnect(on_change)
	_check(retried and visited == [Campaign.RECEPTION_SCENE], "Captura reinicia direto no Dia 5")
	_check(_state.snapshots == before, "Retry preserva os quatro snapshots")
	return retried


func _empty() -> bool:
	_state.reset()
	_open(load(Campaign.REPORT_SCENE).instantiate())
	await process_frame
	var grid: GridContainer = current_scene.get_node(^"%Counters")
	for row in range(1, 9):
		for column in range(1, 6):
			_check(grid.get_child(row * 6 + column).text == "—", "Dado ausente vira travessão")
	_check(current_scene.get_node(^"%Incomplete").visible, "Aviso de dados ausentes")
	_check(not current_scene.get_node(^"%Ending").visible, "Sem desfecho fictício")
	_check(not current_scene.get_node(^"%Uncertain").visible, "Sem incerteza inventada")
	_key(KEY_ESCAPE)
	return _check(await _wait_scene(Campaign.CREDITS_SCENE), "Esc no relatório abre os créditos")
