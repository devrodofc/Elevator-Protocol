extends SceneTree
## Run with --headless --fixed-fps 60 --path <project>
##   -s res://src/gameplay/day5/tests/day5_dialogue_test.gd
## D5-FINAL, Parte B: cada fala de personagem do Dia 5 aparece no balão oficial (autoload
## Dialogue) com o nome certo e avança por clique, Espaço e →; ← volta a página. A dica
## "[Espaço/clique] continuar" só no primeiro balão. Pensamentos ficam fora do balão.
## Os tempos de leitura são longos: só a entrada da jogadora avança as falas.

const Lines = preload("res://src/gameplay/day5/scripts/day5_lines.gd")
const HINT := "[Espaço/clique] continuar"
const DOORSIDE := Vector2(15, 9.3)
const AT_GODOFREDO := Vector2(19, 17.6)

var failures: int = 0
var checks: int = 0
var scene: Node3D
var player: CharacterBody3D
var room: Node3D
var balloon: CanvasLayer
var _finished: bool = false


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame


func _place(point: Vector2) -> void:
	player.global_position = scene.subsolo.to_global(Vector3(point.x, 0.02, point.y))
	player.velocity = Vector3.ZERO
	await _frames(4)


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event)
	await _frames(2)


func _click() -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = Vector2(320, 180)
		event.pressed = pressed
		root.push_input(event)
	await _frames(2)


## Aperta `how` até o balão mudar de fala (ou fechar). Devolve quantas vezes apertou.
func _advance(how: String) -> int:
	var text: String = scene.hud.speech.text
	for press in 12:
		if how == "click":
			await _click()
		elif how == "space":
			await _key(KEY_SPACE)
		else:
			await _key(KEY_RIGHT)
		await _frames(2)
		if scene.hud.speech.text != text or not scene.hud.speech.is_speaking():
			return press + 1
	return -1


func _run() -> void:
	TranslationServer.set_locale("pt_BR")
	balloon = root.get_node("Dialogue")
	var saved_navigation: bool = balloon.page_navigation
	var saved_hint: bool = balloon.show_continue_hint
	await _scenario()
	_check(_finished, "O cenário chegou ao fim")
	if is_instance_valid(scene):
		scene.free()
	await process_frame
	_check(not balloon.is_open(), "Balão fechado ao sair da cena")
	_check(balloon.page_navigation == saved_navigation, "Estado global do balão restaurado")
	_check(balloon.show_continue_hint == saved_hint, "Dica global restaurada")
	print("DAY5_DIALOGUE_RESULT checks=", checks, " failures=", failures)
	quit(1 if failures else 0)


func _scenario() -> void:
	scene = load("res://src/gameplay/day5/scenes/day5.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	player = scene.player
	room = scene.room
	var constants: Dictionary = room.get_script().get_script_constant_map()
	var steps: Dictionary = constants["Step"]
	var tiao_route: Array = constants["TIAO_ROUTE"]
	# Só a jogadora avança: a fala ficaria 100 s; as pausas do roteiro passam rápido.
	room.line_base_time = 100.0
	room.pause_scale = 0.05
	await _frames(10)
	scene.start_in_subsolo()
	await _place(DOORSIDE)
	_check(room.step == steps.DISCUSSION, "A discussão começa")

	var ways: Array[String] = ["click", "space", "right"]
	var spoken: int = 0
	var hint_lines: Array[int] = []
	for index in Lines.DISCUSSION.size():
		var entry: Dictionary = Lines.DISCUSSION[index]
		if not entry.has("text"):
			continue
		var guard := 0
		while scene.hud.speech.text != entry["text"] and guard < 600:
			guard += 1
			await physics_frame
		var who: String = Lines.speaker_name(entry["speaker"])
		_check(scene.hud.speech.is_speaking(), "Fala %d no balão" % index)
		_check(balloon.get_node("%NameLabel").text == tr(who), "Nome %s na fala %d" % [who, index])
		_check("".join(balloon._pages) == tr(entry["text"]), "Texto da fala %d" % index)
		_check(not scene.hud.thought.visible, "Fala %d fora da legenda de pensamento" % index)
		# Completa a digitação para ver a dica final do balão.
		balloon._advance_live_page(false)
		await _frames(1)
		var skip_hint: Label = balloon.get_node("%SkipHint")
		if skip_hint.visible and skip_hint.text == HINT:
			hint_lines.append(index)
		if index == 0:
			# ← volta e → retorna, sem trocar de fala (só há páginas na fala longa).
			await _key(KEY_LEFT)
			_check(scene.hud.speech.text == entry["text"], "← não pula a fala")
		var how: String = ways[spoken % ways.size()]
		var presses := await _advance(how)
		_check(presses > 0, "Fala %d avança por %s" % [index, how])
		spoken += 1
	_check(
		spoken == Lines.DISCUSSION.filter(func(e: Dictionary) -> bool: return e.has("text")).size(),
		"Todas as falas da discussão"
	)
	_check(hint_lines == [0], "Dica só no primeiro balão (%s)" % str(hint_lines))
	_check(not scene.hud.speech.is_speaking(), "Balão fecha depois da última fala")

	# Resgate: a fala de Godofredo também é de balão.
	room.tiao.position = tiao_route[tiao_route.size() - 1]
	var guard := 0
	while room.step != steps.RESCUE and guard < 600:
		guard += 1
		await physics_frame
	await _place(AT_GODOFREDO)
	_check(room.interact(), "Solta Godofredo")
	await _frames(2)
	_check(scene.hud.speech.text == Lines.RESCUE["text"], "Fala do resgate no balão")
	_check(balloon.get_node("%NameLabel").text == tr("Godofredo"), "Nome Godofredo")
	_check(not balloon.get_node("%SkipHint").visible, "Sem dica no resgate")
	_check(await _advance("space") > 0, "Espaço fecha a fala do resgate")
	_check(not scene.hud.speech.is_speaking(), "Balão fechado")
	_check(
		scene.hud.thought.get_theme_font("font").resource_path.ends_with("pixeloid_sans.ttf"),
		"Pensamento na fonte da legenda do Prólogo"
	)
	_finished = true
