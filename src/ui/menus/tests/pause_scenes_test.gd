extends SceneTree
## PAUSA-2: o mesmo menu de pausa (pause.tscn) nas cenas jogáveis do Dia 5 e no Prólogo.
## Dia 5: Esc abre e fecha no Subsolo, na recepção e no epílogo; a pausa congela perseguição,
## estamina, falas e esperas, e continuar retoma do mesmo ponto; não abre sobre a tela final nem
## sobre o Game Over. Prólogo: Esc abre o menu (não pula mais); "Pular cena" faz o pulo antigo.
## Exige user:// isolado:
##   qa="$(mktemp -d)"
##   ELEVATOR_QA_DIR="$qa" ELEVATOR_REPLAY_QA_DIR="$qa" XDG_DATA_HOME="$qa/data" \
##     XDG_CONFIG_HOME="$qa/config" XDG_CACHE_HOME="$qa/cache" \
##     godot --headless --fixed-fps 60 --path . -s res://src/ui/menus/tests/pause_scenes_test.gd

const DAY5 := "res://src/gameplay/day5/scenes/day5.tscn"
const DAY5_RECEPTION := "res://src/gameplay/day5/scenes/day5_reception.tscn"
const DAY5_EPILOGUE := "res://src/gameplay/day5/scenes/day5_epilogue.tscn"
const PROLOGUE := "res://src/gameplay/prologue/prologue.tscn"
const EndingScreen := preload("res://src/gameplay/day5/endings/day5_ending.gd")
const Selector := preload("res://src/gameplay/day5/endings/day5_ending_selector.gd")

var failures: int = 0
var checks: int = 0
var scene: Node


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


func _key(code: Key, pressed: bool = true) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	root.push_input(event, true)


func _esc() -> void:
	_key(KEY_ESCAPE)
	_key(KEY_ESCAPE, false)
	await _frames(2)


func _run() -> void:
	var isolated := OS.get_environment("ELEVATOR_QA_DIR").simplify_path()
	var data := ProjectSettings.globalize_path("user://")
	if (
		not isolated.is_absolute_path()
		or isolated == "/"
		or not data.begins_with(isolated.path_join("data") + "/")
	):
		printerr("Use ELEVATOR_QA_DIR e XDG_DATA_HOME isolados. user:// = ", data)
		quit(2)
		return
	TranslationServer.set_locale("pt_BR")
	await _subsolo()
	await _close()
	await _reception()
	await _close()
	await _epilogue()
	await _close()
	await _prologue()
	await _close()
	paused = false
	print("PAUSE_SCENES_RESULT checks=", checks, " failures=", failures)
	quit(1 if failures else 0)


func _open(path: String) -> Node:
	scene = load(path).instantiate()
	return scene


func _enter() -> void:
	root.add_child(scene)
	current_scene = scene
	await _frames(10)


func _close() -> void:
	paused = false
	if is_instance_valid(scene):
		scene.queue_free()
	await _frames(5)


## Abre com Esc, confere a pausa e o menu, e fecha com Esc.
func _toggle(pause: CanvasLayer, tag: String) -> void:
	await _esc()
	_check(paused and pause.overlay.visible, "Esc abre o menu de pausa (%s)" % tag)
	_check(not pause.skip_button.visible, 'Sem "Pular cena" fora do Prólogo (%s)' % tag)
	await _esc()
	_check(not paused and not pause.overlay.visible, "Esc fecha e retoma (%s)" % tag)


func _subsolo() -> void:
	_open(DAY5)
	await _enter()
	scene.stage = scene.Stage.SUBSOLO
	scene._arrive()
	await _frames(10)
	var pause: CanvasLayer = scene.get_node_or_null("Pause")
	_check(pause != null, "Dia 5 (Subsolo) instancia o mesmo pause.tscn")
	if pause == null:
		return
	_check(
		pause.scene_file_path == "res://src/ui/menus/scenes/pause.tscn",
		"Menu do Subsolo é o pause.tscn"
	)
	await _toggle(pause, "Subsolo")

	# Discussão em andamento: o tempo da fala para durante a pausa.
	var room: Node3D = scene.room
	room.line_base_time = 2.0
	scene.player.global_position = scene.subsolo.to_global(Vector3(16.0, 0.02, 12.75))
	await _frames(30)
	var line_left: float = room._line_left
	var step_before: int = room.step
	await _esc()
	await _frames(120)
	_check(
		room._line_left == line_left and room.step == step_before,
		"Fala da sala congelada na pausa (%.2f → %.2f)" % [line_left, room._line_left]
	)
	await _esc()

	# Perseguição: Boris, cronômetro e estamina param; continuar retoma do mesmo ponto.
	var chaser: Node = scene.chaser
	var player: CharacterBody3D = scene.player
	chaser.start()
	await _frames(30)
	_key(KEY_W)
	_key(KEY_SHIFT)
	await _frames(20)
	var elapsed: float = chaser.elapsed
	var boris: Vector3 = room.boris.global_position
	var stamina: float = player.stamina.value
	var at: Vector3 = player.global_position
	await _esc()
	_check(paused and pause.overlay.visible, "Esc pausa no meio da perseguição")
	await _frames(180)
	_check(chaser.elapsed == elapsed, "Cronômetro da perseguição parado (%.2f)" % chaser.elapsed)
	_check(room.boris.global_position == boris, "Boris parado na pausa")
	_check(player.stamina.value == stamina, "Estamina parada (%.3f)" % player.stamina.value)
	_check(player.global_position == at, "Jogadora parada na pausa")
	_check(chaser.is_active(), "Perseguição segue ativa (não foi cancelada)")
	_check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "Mouse livre no menu")
	await _esc()
	_key(KEY_W)
	_key(KEY_SHIFT)
	await _frames(30)
	_check(not paused and chaser.elapsed > elapsed, "Continuar retoma o cronômetro do mesmo ponto")
	_check(chaser.is_active(), "Perseguição continua depois da pausa")
	_key(KEY_W, false)
	_key(KEY_SHIFT, false)

	# Game Over (tela final com botão próprio): Esc não abre a pausa por cima.
	var screen: CanvasLayer = EndingScreen.new()
	scene.add_child(screen)
	screen.play(Selector.CAPTURED, "S")
	await _frames(5)
	_check(screen.visible, "Game Over visível")
	await _esc()
	_check(not paused and not pause.overlay.visible, "Esc não pausa sobre o Game Over")
	screen.queue_free()
	await _frames(3)
	await _toggle(pause, "Subsolo depois da tela final")


func _reception() -> void:
	_open(DAY5_RECEPTION)
	await _enter()
	var pause: CanvasLayer = scene.get_node_or_null("Pause")
	_check(pause != null, "Recepção do Dia 5 tem o menu de pausa")
	if pause == null:
		return
	await _toggle(pause, "recepção do Dia 5")
	# O pensamento de abertura não some durante a pausa.
	var thought: Label = scene.thought
	await _frames(30)
	var shown: bool = thought.visible
	var elapsed: float = scene._elapsed
	await _esc()
	await _frames(int(scene.thought_time * 60.0) + 60)
	_check(
		thought.visible == shown and scene._elapsed == elapsed,
		"Recepção do Dia 5 congelada na pausa"
	)
	await _esc()


func _epilogue() -> void:
	_open(DAY5_EPILOGUE)
	scene.navigate = false
	scene.ending = Selector.Ending.GOOD
	scene.line_time = 2.0
	await _enter()
	var pause: CanvasLayer = scene.get_node_or_null("Pause")
	_check(pause != null, "Epílogo do Dia 5 tem o menu de pausa")
	if pause == null:
		return
	var waited := 0
	while scene.beat != scene.Beat.TALKING and waited < 1800:
		await _frames(1)
		waited += 1
	while scene.speech.text.is_empty() and waited < 1800:
		await _frames(1)
		waited += 1
	_check(scene.beat == scene.Beat.TALKING, "Epílogo chega à conversa")
	var text: String = scene.speech.text
	_check(not text.is_empty(), "Godofredo já está falando quando o Esc chega")
	await _esc()
	_check(paused and pause.overlay.visible, "Esc pausa o epílogo na conversa")
	# Mais que o tempo máximo da fala: a espera (_until) não corre com a árvore pausada.
	await _frames(int((scene.line_time + text.length() / 16.0) * 60.0) + 120)
	_check(
		scene.speech.text == text and scene.beat == scene.Beat.TALKING,
		"Fala do epílogo não avança na pausa"
	)
	await _esc()
	_check(not paused, "Continuar retoma o epílogo")
	waited = 0
	while scene.speech.text == text and waited < 900:
		await _frames(1)
		waited += 1
	_check(scene.speech.text != text, "Depois de continuar, a fala segue sozinha")
	# Tela final (EndingScreen visível): Esc não abre a pausa.
	var screen: CanvasLayer = EndingScreen.new()
	scene.add_child(screen)
	screen.play(Selector.ESCAPED, "S")
	await _frames(5)
	await _esc()
	_check(not paused and not pause.overlay.visible, "Esc não pausa sobre a tela final")
	screen.queue_free()
	await _frames(3)


func _prologue() -> void:
	_open(PROLOGUE)
	# Acelerado: os timers das falas (_wait) venceriam várias vezes durante a pausa.
	scene.time_scale = 10.0
	await _enter()
	var pause: CanvasLayer = scene.get_node_or_null("Pause")
	_check(pause != null, "Prólogo instancia o mesmo pause.tscn")
	if pause == null:
		return
	await _frames(60)
	var finished := [0]
	scene.prologue_finished.connect(func() -> void: finished[0] += 1)
	await _esc()
	_check(paused and pause.overlay.visible, "Esc abre o menu no Prólogo")
	_check(not scene._skipping and not scene.finished, "Esc não pula mais o Prólogo")
	_check(pause.skip_button.visible, '"Pular cena" no menu do Prólogo')
	_check(pause.skip_button.text == "Pular cena", "Texto-chave em português")
	TranslationServer.set_locale("en")
	await _frames(1)
	_check(pause.skip_button.get_text() != "" and tr("Pular cena") == "Skip scene", "Tradução en")
	TranslationServer.set_locale("pt_BR")
	var walk_time: float = scene.walk_time
	var said: int = scene._lines.size()
	await _frames(120)
	_check(scene.walk_time == walk_time, "Caminhada do Prólogo congelada na pausa")
	_check(
		scene._lines.size() == said,
		"Falas do Prólogo não avançam na pausa (%d → %d)" % [said, scene._lines.size()]
	)
	await _esc()
	_check(not paused and not scene._skipping, "Esc fecha o menu e retoma o Prólogo")
	await _frames(30)
	_check(scene.walk_time > walk_time, "Prólogo continua depois de retomar")
	await _esc()
	pause.skip_button.pressed.emit()
	await _frames(2)
	_check(not paused and not pause.overlay.visible, '"Pular cena" fecha o menu')
	_check(scene._skipping or scene.finished, '"Pular cena" pula como o Esc antigo')
	var waited := 0
	while finished[0] == 0 and waited < 600:
		await _frames(1)
		waited += 1
	_check(finished[0] == 1 and scene.finished, "Pulo termina com prologue_finished (uma vez)")
