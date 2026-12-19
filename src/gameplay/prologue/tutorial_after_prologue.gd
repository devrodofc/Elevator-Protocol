extends "res://src/gameplay/reception_25d/scripts/reception_3d.gd"
## Tutorial aberto pelo corte do Prólogo. A sala chega iluminada e com a Marta no balcão, como no
## último quadro do Prólogo, e sem o que ele acabou de dizer: a narração provisória
## (Lines.INTRO_NARRATION) e as duas primeiras falas de Lines.TUTORIAL (apresentação da Marta e
## "Bom, vamos começar?"). O resto repete reception_3d.gd:_run_tutorial.
## Continuar um save no tutorial também abre esta variante (campaign_run.gd:continue_slot).
## O replay e o F6 seguem usando tutorial_3d.tscn, com tudo.

const REPEATED_STEPS := 2
## No primeiro desenho as páginas da prancheta (SubViewports) ainda não renderizaram:
## ela sairia preta.
const HELD_FRAMES := 2

## Falso quando a entrada vem do menu (continuar save): o último quadro seria o do menu.
var hold_last_frame := true


func _run_tutorial() -> void:
	if hold_last_frame:
		_hold_last_frame()
	var generation: int = session.generation
	desk.set_marta_present(true)
	hud.skip_label.hide()
	$Pause.set_process_unhandled_key_input(true)
	# Antes do primeiro quadro desenhado: luz, pós-processamento, monitor e Marta já no estado final.
	director.lights_now()
	# A câmera chega parada, como no último quadro do Prólogo: sem a respiração da recepção.
	director.stop_breathing()
	director._update_lights()
	director._update_post(0.0)
	director._update_monitor(0.0)
	marta.ground.show()
	marta.orientation.face_when_idle(marta.orientation.camera)
	hud.set_status("Clique no livro ou na prancheta para consultar")
	# O Prólogo já ensinou a avançar a fala: sem a dica de controles do HUD nem a do primeiro
	# balão da Marta ([Espaço/clique] continuar), que fica dada como vista.
	hud._hint_time = 0.0
	hud.hint.hide()
	claim_speech_hint("marta")
	await get_tree().process_frame
	for step in Lines.TUTORIAL.slice(REPEATED_STEPS):
		if not _still(generation):
			return
		_tutorial_highlight(step[2])
		if not await marta.speak(step[0], step[1]):
			return
	dressing.highlight("")
	for line in Lines.DAY1_FAREWELL:
		if not _still(generation) or not await marta.speak("Marta", line):
			return
	if not _still(generation) or not await marta.leave_into_cabin():
		return
	director.marta_gone()
	_finish_tutorial()


## O Dia 1 segue nesta cena: com o tutorial encerrado, a respiração da câmera volta (suave) só se
## o jogo a mantiver ligada (horror_director.gd: BREATHING_ENABLED, hoje desligada em toda a gameplay).
func _enter_first_day() -> void:
	super()
	if not tutorial_mode:
		director.breathing = director.BREATHING_ENABLED


## Mantém o último quadro apresentado (o do Prólogo) por cima enquanto a sala termina de desenhar.
func _hold_last_frame() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var image := get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		return
	var layer := CanvasLayer.new()
	layer.name = "PrologueLastFrame"
	layer.layer = 128
	var frame := TextureRect.new()
	frame.texture = ImageTexture.create_from_image(image)
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(frame)
	add_child(layer)
	for i in HELD_FRAMES:
		await RenderingServer.frame_post_draw
	layer.queue_free()
