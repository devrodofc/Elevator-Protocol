extends SceneTree
## Sprint 45.6: menu e diálogos. Botões: hover (F01) pelo mouse ou pela navegação, mas não pelo
## grab_focus de abrir um menu; clique F02, voltar/não/cancelar F03. Pause abre/fecha com F02 (sem o
## clique do Continuar junto). Título de dia F05. Blips (G01) acompanham a digitação sem mudar o
## tempo dela, com pitch por personagem; completar o texto não soa.
## godot --headless --fixed-fps 60 --path . -s res://tests/audio/sfx_ui_test.gd

const PAUSE := "res://src/ui/menus/scenes/pause.tscn"
const DIALOGUE := "res://autoload/dialogue/dialogue.tscn"

var checks := 0
var failures := 0
var audio: Node


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FALHA: ", label)


func _initialize() -> void:
	create_timer(120).timeout.connect(func() -> void: quit(1))
	call_deferred("_run")


func _run() -> void:
	audio = root.get_node("Audio")
	await _buttons()
	await _pause()
	await _transition()
	await _blips()
	print("SFX_UI_RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _count(id: StringName) -> int:
	return int(audio.sfx_count.get(id, 0))


func _buttons() -> void:
	var box := VBoxContainer.new()
	root.add_child(box)
	var play := Button.new()
	play.name = "Play"
	var back := Button.new()
	back.name = "Back"
	var off := Button.new()
	off.name = "Off"
	off.disabled = true
	for button in [play, back, off]:
		box.add_child(button)
	await _frames(2)
	var hovers := _count(&"F01")
	play.grab_focus()
	await _frames(1)
	check(_count(&"F01") == hovers, "grab_focus ao abrir um menu: sem hover")
	play.mouse_entered.emit()
	check(_count(&"F01") == hovers + 1, "mouse sobre o botão: F01")
	audio._hover_msec = -1000 # intervalo anti-repetição é de relógio real; aqui o tempo é fixo
	off.mouse_entered.emit()
	check(_count(&"F01") == hovers + 1, "botão desabilitado: sem hover")
	var down := InputEventAction.new()
	down.action = &"ui_down"
	down.pressed = true
	root.push_input(down) # a navegação leva o foco de Play para Back
	await _frames(2)
	check(_count(&"F01") == hovers + 2, "foco pela navegação: F01")
	var selects := _count(&"F02")
	var cancels := _count(&"F03")
	play.button_down.emit()
	back.button_down.emit()
	check(_count(&"F02") == selects + 1, "clique: F02")
	check(_count(&"F03") == cancels + 1, "Voltar: F03")
	check(audio.last_sfx[&"F03"]["player"].process_mode != Node.PROCESS_MODE_PAUSABLE,
		"sons da interface tocam com o jogo pausado")
	audio.ui_cancel()
	check(_count(&"F03") == cancels + 2, "Esc que volta: F03")
	check(play.pressed.get_connections().is_empty(), "o sinal pressed dos botões fica intocado")
	box.queue_free()
	await _frames(2)


func _pause() -> void:
	var pause: Node = load(PAUSE).instantiate()
	root.add_child(pause)
	await _frames(2)
	var selects := _count(&"F02")
	var legacy := _count(&"F04_ABRIR") + _count(&"F04_FECHAR")
	pause.pause_game()
	check(paused and _count(&"F02") == selects + 1, "pause abre: exatamente um F02")
	pause.continue_button.button_down.emit()
	pause.continue_button.pressed.emit()
	check(not paused and _count(&"F02") == selects + 2, "Continuar fecha: um único F02, sem duplicar")
	pause.resume_game()
	check(_count(&"F02") == selects + 2, "fechar o que já está fechado: sem som")
	# Esc/Start/B no pause fecham por resume_game: também um único F02.
	pause.pause_game()
	check(_count(&"F02") == selects + 3, "pause reabre: um F02")
	pause._escape()
	check(not paused and _count(&"F02") == selects + 4, "Esc fecha o pause: um único F02")
	# Pular cena: o clique do botão fica mudo e o fechar soa uma vez.
	pause.pause_game()
	selects = _count(&"F02")
	pause.skip_button.button_down.emit()
	pause.skip_button.pressed.emit()
	check(not paused and _count(&"F02") == selects + 1, "Pular cena fecha: um único F02")
	# Opções dentro da pausa: fechar (Voltar, Esc ou B) não soa; abrir a pausa continua soando.
	pause.pause_game()
	pause.open_options()
	var cancels := _count(&"F03")
	selects = _count(&"F02")
	pause.options_pause.back_button.button_down.emit()
	pause.options_pause.back_button.pressed.emit()
	check(pause.overlay.visible and not pause.options_pause.visible, "Voltar volta ao pause")
	check(_count(&"F03") == cancels and _count(&"F02") == selects, "fechar as opções: sem F02/F03")
	pause.open_options()
	pause.close_options()
	check(_count(&"F03") == cancels and _count(&"F02") == selects, "Esc nas opções: sem som")
	pause.resume_game()
	check(_count(&"F02") == selects + 1, "fechar o pause a partir do pause: um F02")
	check(_count(&"F04_ABRIR") + _count(&"F04_FECHAR") == legacy, "F04 não toca mais no pause")
	pause.queue_free()
	await _frames(2)


func _transition() -> void:
	var transition: Node = root.get_node("SceneTransition")
	var titles := _count(&"F05")
	check(transition.has_method("transition_to"), "SceneTransition presente")
	# Sem título, sem som; com título, uma vez (a troca de cena não importa aqui: cena vazia).
	var scene := Node.new()
	root.add_child(scene)
	current_scene = scene
	transition.fade_time = 0.01
	transition.title_time = 0.01
	transition.transition_to("res://tests/audio/sfx_ui_empty.tscn")
	await transition.finished
	check(_count(&"F05") == titles, "transição sem título: sem F05")
	transition.transition_to("res://tests/audio/sfx_ui_empty.tscn", "Dia 1")
	await transition.finished
	check(_count(&"F05") == titles + 1, "título do dia: F05 uma vez")


func _blips() -> void:
	var dialogue: Node = load(DIALOGUE).instantiate()
	dialogue.name = "BlipDialogue"
	root.add_child(dialogue)
	await _frames(2)
	var text := "Bom dia, você pode me dizer onde fica o andar sete?"
	var blips := _count(&"G01")
	var frames := [0]
	var tick := func() -> void: frames[0] += 1
	process_frame.connect(tick)
	dialogue.display_dialogue("Boris", text)
	await dialogue.finished
	process_frame.disconnect(tick)
	var elapsed: float = frames[0] / 60.0
	var expected: float = text.length() / dialogue.chars_per_second
	check(absf(elapsed - expected) < 0.1, "digitação no mesmo tempo (%.2f s)" % elapsed)
	var played := _count(&"G01") - blips
	check(played >= 5 and played <= ceili(text.length() / 3.0), "blips seguem as letras (%d)" % played)
	var blip: AudioStreamPlayer = dialogue.get_node("Blip")
	check(blip.bus == &"SFX", "blip no bus SFX")
	check(absf(blip.pitch_scale - 0.75) <= 0.75 * 0.031, "Boris: pitch 0,75 ±3%")
	# Completar o texto de uma vez (acelerar) não soa.
	dialogue.display_dialogue("Marta", text, true)
	await _frames(15)
	var before := _count(&"G01")
	dialogue._on_text_complete()
	check(_count(&"G01") == before, "completar o texto: sem blip")
	check(absf(blip.pitch_scale - 1.2) <= 1.2 * 0.031, "Marta: pitch 1,20 ±3%")
	dialogue.queue_free()
	await _frames(2)
