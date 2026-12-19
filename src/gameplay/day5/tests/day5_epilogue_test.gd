extends SceneTree
## Run with --headless --fixed-fps 60 --path <project>
##   -s res://src/gameplay/day5/tests/day5_epilogue_test.gd
## D5-CENA item 4: epílogo dos finais de fuga na recepção oficial do Dia 5 (day5_epilogue.tscn).
## A cabine do E3 abre, a jogadora sai sem controle, Godofredo fala no balão preso a ele (câmera
## virada para ele), os dois saem pela porta da frente, que abre, a tela escurece na rua e seguem
## as telas finais existentes, sem "Tentar novamente". Intermediário com o final definido pelo
## Subsolo; bom lido do CampaignState (F6, sem o Subsolo).

const Selector = preload("res://src/gameplay/day5/endings/day5_ending_selector.gd")
const Texts = preload("res://src/gameplay/day5/endings/day5_ending_texts.gd")
const EPILOGUE := "res://src/gameplay/day5/scenes/day5_epilogue.tscn"
const DOOR_OPEN := 2
const DOOR_OPENING := 1

var failures: int = 0
var checks: int = 0
var scene: Node
var state: Node
var beats: Array[int] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func _frames(count: int) -> void:
	for frame in count:
		await process_frame


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	root.push_input(event)


func _space() -> void:
	_key(KEY_SPACE, true)
	_key(KEY_SPACE, false)
	await _frames(2)


func _until(condition: Callable, frames: int = 1200) -> bool:
	for frame in frames:
		if condition.call():
			return true
		await process_frame
	return condition.call()


func _run() -> void:
	TranslationServer.set_locale("pt_BR")
	state = root.get_node("CampaignState")
	state.reset()
	await _epilogue(
		Selector.Ending.INTERMEDIATE, [Texts.INTERMEDIATE_LINE], Texts.INTERMEDIATE_MESSAGE
	)
	state.reset()
	state.set_choice("geraldo_d4", 999)
	await _epilogue(Selector.Ending.NONE, Texts.GOOD_EPILOGUE, Texts.GOOD_MESSAGE)
	state.reset()
	if is_instance_valid(scene):
		scene.queue_free()
	await _frames(5)
	print("DAY5_EPILOGUE_RESULT checks=", checks, " failures=", failures)
	quit(1 if failures else 0)


func _open(ending: int) -> void:
	if is_instance_valid(scene):
		scene.free()
	beats.clear()
	scene = load(EPILOGUE).instantiate()
	if ending != Selector.Ending.NONE:
		scene.ending = ending
		scene.geraldo_choice = "S"
	scene.navigate = false
	scene.walk_speed = 5.0
	scene.line_time = 30.0
	scene.door_wait = 0.3
	scene.outside_fade = 0.4
	scene.beat_changed.connect(func(b: int) -> void: beats.append(b))
	root.add_child(scene)
	current_scene = scene


## Onde a cabeça de Godofredo aparece na interface (o RoomView mapeia o SubViewport).
func _godofredo_on_screen() -> Vector2:
	var sprite: Sprite3D = scene.godofredo.get_node("Sprite")
	var box: AABB = sprite.global_transform * sprite.get_aabb()
	var head: Vector3 = box.get_center()
	head.y = box.end.y
	var view: Vector2 = scene.player.camera.unproject_position(head)
	return scene.room_view.get_global_transform_with_canvas() * view


## Quadro (textura) que o sprite de Godofredo mostra agora.
func _godofredo_texture() -> Texture2D:
	return (scene.godofredo.get_node("Sprite") as Sprite3D).texture


func _epilogue(ending: int, lines: Array[String], message: String) -> void:
	await _open(ending)
	var expected: int = ending
	if ending == Selector.Ending.NONE:
		expected = Selector.Ending.GOOD
	var label := "bom" if expected == Selector.Ending.GOOD else "intermediário"
	_check(scene.fade.color.a >= 0.99, "Começa no escuro (%s)" % label)
	await _frames(2)
	_check(scene.ending == expected, "Final %s no epílogo" % label)
	var player: CharacterBody3D = scene.player
	_check(player.position.x > 8.3, "Jogadora dentro da cabine do E3 (%s)" % label)
	_check(player.process_mode == Node.PROCESS_MODE_DISABLED and player.locked, "Sem controle")
	_check(player.camera.current, "Câmera da protagonista")
	var e3: Node3D = scene.room.get_node("Elevators/Elevator03")
	_check(
		await _until(func() -> bool: return e3.state == DOOR_OPEN or e3.state == DOOR_OPENING),
		"A porta do E3 abre na recepção"
	)
	_check(await _until(func() -> bool: return scene.fade.color.a <= 0.01), "Cena iluminada")

	# Conversa: a jogadora saiu da cabine, a câmera vira para Godofredo e ele fala no balão.
	_check(
		await _until(func() -> bool: return scene.speech.text == lines[0]),
		"Godofredo começa a falar (%s)" % label
	)
	_check(scene.beat == scene.Beat.TALKING, "Etapa da conversa")
	_check(player.position.x < 7.0, "Jogadora fora da cabine")
	var to_him: Vector3 = scene.godofredo.global_position - player.global_position
	to_him.y = 0.0
	var look: Vector3 = -player.camera.global_basis.z
	look.y = 0.0
	_check(look.normalized().dot(to_him.normalized()) > 0.95, "Câmera virada para quem fala")
	_check(to_him.length() < 3.5, "Godofredo perto, no saguão (%.1f m)" % to_him.length())
	_check(scene.speech.actor == scene.godofredo, "Balão preso a Godofredo")
	await _frames(3)
	var tip: Vector2 = scene.speech.tail_tip
	var head := _godofredo_on_screen()
	_check(tip != Vector2.INF, "Balão com ponta (ancorado)")
	_check(
		tip.distance_to(head) < 24.0,
		"Ponta na cabeça de Godofredo (%.1f px)" % tip.distance_to(head)
	)
	# D5-CENA-2: de frente e bem iluminado na conversa (luz à frente dele, do lado da jogadora).
	var frames: Resource = scene.godofredo.get_node("Sprite").paper_animations[0]
	_check(
		_godofredo_texture() == frames.frame(false, 0).texture, "Godofredo de frente na conversa"
	)
	var fill := scene.godofredo.get_node_or_null("Luz") as OmniLight3D
	var lit := fill != null and fill.visible and fill.light_energy >= 1.0
	if lit:
		var to_light: Vector3 = fill.global_position - scene.godofredo.global_position
		lit = to_light.dot(-to_him) > 0.0 and fill.omni_range > to_light.length()
	_check(lit, "Godofredo iluminado pela frente, do lado da jogadora")

	# Sem controle: WASD, Shift e o mouse não movem a jogadora durante a fala.
	var before: Transform3D = player.global_transform
	for code: Key in [KEY_W, KEY_A, KEY_SHIFT]:
		_key(code, true)
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(120, 40)
	root.push_input(motion)
	await _frames(20)
	for code: Key in [KEY_W, KEY_A, KEY_SHIFT]:
		_key(code, false)
	_check(player.global_transform.is_equal_approx(before), "Teclas e mouse não movem a jogadora")

	for line in lines:
		_check(
			await _until(func() -> bool: return scene.speech.text == line), "Fala: " + line.left(24)
		)
		_check(scene.speech.speaker == tr("Godofredo"), "Falante Godofredo")
		for press in 8:
			if scene.speech.text != line:
				break
			await _space()
			await _frames(2)
		_check(scene.speech.text != line, "Espaço avança")

	# Saída encenada pela porta da frente, que abre; escurece na rua.
	var door: Node3D = scene.room.get_node("Entrances/EntranceRight")
	_check(await _until(func() -> bool: return scene.beat == scene.Beat.WALKING_OUT), "Saem juntos")
	_check(door.state == DOOR_OPEN or door.state == DOOR_OPENING, "A porta da frente abre")
	var back_frames: Array = []
	for step in 4:
		back_frames.append(frames.frame(true, step).texture)
	_check(
		await _until(func() -> bool: return _godofredo_texture() in back_frames),
		"Godofredo de costas só ao sair"
	)
	_check(
		await _until(func() -> bool: return scene.beat == scene.Beat.OUTSIDE), "Passam pela porta"
	)
	_check(player.position.z < scene.DOOR.z, "A jogadora saiu pela porta da frente")
	_check(scene.godofredo.position.z < scene.DOOR.z, "Godofredo saiu antes/junto")
	_check(scene.fade.color.a < 0.99, "A rua aparece antes do preto (cena de fuga)")
	_check(await _until(func() -> bool: return scene.screen != null), "Telas finais existentes")
	_check(scene.fade.color.a >= 0.99, "Corte para o preto")
	_check(
		await _until(func() -> bool: return scene.screen._body.text == message),
		"Texto final " + label
	)
	_check(not scene.screen._retry.visible, "Sem Tentar novamente na fuga")
	var done: Array[int] = []
	scene.completed.connect(func(e: int) -> void: done.append(e))
	await _until(func() -> bool: return not scene.screen.is_fading())
	await _space()
	_check(await _until(func() -> bool: return done == [expected]), "Conclui o final " + label)
	_check(
		(
			beats
			== [
				scene.Beat.LEAVING_CABIN,
				scene.Beat.TALKING,
				scene.Beat.WALKING_OUT,
				scene.Beat.OUTSIDE,
				scene.Beat.SCREEN,
				scene.Beat.DONE
			]
		),
		"Ordem da encenação %s" % str(beats)
	)
