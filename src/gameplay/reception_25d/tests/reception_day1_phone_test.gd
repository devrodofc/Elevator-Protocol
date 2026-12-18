extends SceneTree
## D1-T1: recepção 3D com a agenda oficial, a 60 FPS fixos e com XDG_DATA_HOME isolado.

const SCENE := "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
const SCHEDULE := "res://src/gameplay/schedules/campaign/campaign_day1.tres"
const Validator = preload("res://src/shared/scripts/rule_validator.gd")
const FIRST_LINE := "Recepção? Godofredo. Vou receber %s daqui a pouco. Pode mandar subir."
const SECOND_LINE := "Só %s. Mais ninguém."
const MISSED := "Chamada do Godofredo perdida · advertência"

var checks := 0
var failures := 0


func _initialize() -> void:
	root.get_node("Locale").call_deferred("apply_language", "pt_BR")
	call_deferred("_run")


func _check(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
	return ok


func _advance() -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_SPACE
		event.physical_keycode = KEY_SPACE
		event.pressed = down
		root.push_input(event, true)


func _run() -> void:
	for answer in [true, false]:
		seed(4201)
		var presenter = load("res://src/gameplay/reception_25d/scripts/reception_presentation.gd")
		presenter.dia_em_andamento = load(SCHEDULE)
		var scene = load(SCENE).instantiate()
		root.add_child(scene)
		current_scene = scene
		scene.story._rng.seed = 4201
		_check(await _scenario(scene, answer), "Cenário D1-T1 chegou ao fim (atender=%s)" % answer)
		scene.queue_free()
		await process_frame
	print("D1_TELEFONE_RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _scenario(scene: Node, answer: bool) -> bool:
	var session = scene.session
	var confirmed_at := -1
	var ring_at := -1
	for frame in 5400:
		await process_frame
		if scene.devices.ringing:
			ring_at = frame
			break
		if frame % 8 == 0:
			_advance()
		if confirmed_at < 0 and scene.stage == scene.Stage.AT_SERVICE and scene.desk._can_choose():
			_check(
				session.served_count == 0 and not scene.devices.ringing,
				"Sem toque antes da decisão"
			)
			var entry: Dictionary = scene.visit_entry
			var floor_code := Validator.andar_esperado(
				entry.visitor, entry.dialogue, 1, session.active_rules, entry
			)
			scene.desk.select_floor(floor_code)
			scene.desk.confirm_selection()
			confirmed_at = frame
	if not _check(ring_at >= 0 and confirmed_at >= 0, "O primeiro atendimento dispara D1-T1"):
		return false

	var story = scene.story
	var hud = scene.hud
	var picker = scene.desk.picker
	var phone = scene.devices.phone
	var center: Vector3 = phone.to_global(Vector3(0, 0.08, 0))
	var point: Vector2 = picker.main_position(picker.camera.unproject_position(center))
	# StoryDirector starts the ring after Reception3D updates the HUD for that frame.
	await process_frame
	var names_before: int = story.guard.convidados.size()
	var warnings_before: int = story.warnings
	var picked: bool = picker.pick(point) == phone
	print(
		(
			(
				"D1_TELEFONE_RING atender=%s frame=%d desde_confirmacao=%d servidos=%d saídas=%d fase=%s"
				+ " marta=%s audio=%s clicavel=%s pos=%s hud_pos=%s hud=%s"
			)
			% [
				answer,
				ring_at,
				ring_at - confirmed_at,
				session.served_count,
				scene.departed_count,
				scene.Stage.keys()[scene.stage],
				scene.desk._marta_present,
				scene.director.ambience.ringing,
				picked,
				point,
				hud._status_box.position,
				hud.status_label.text,
			]
		)
	)
	_check(
		(
			session.served_count == 1
			and story.call.get("at") == 1
			and story.call.get("kind") == "guest"
		),
		"D1-T1 autoriza o 6º após a primeira decisão"
	)
	_check(scene.director.ambience.ringing and picked, "Toque procedural ativo e telefone clicável")
	_check(
		not scene.desk._marta_present and not hud._call_box.visible,
		"Marta e caixa de diálogo inativas durante o toque"
	)
	_check(
		names_before == 0 and story.missed == 0 and warnings_before == 0,
		"Sem autorização ou advertência antes do clique"
	)
	_check(
		(
			hud._status_box.visible
			and hud.status_label.text == "O telefone está tocando  ·  clique nele para atender"
		),
		"O HUD ensina como atender"
	)
	_check(
		(
			hud._status_box.position == hud._call_box.position
			and hud.status_label.get_theme_font("font") == hud.FONT_BOLD
		),
		"O primeiro toque tem destaque no lugar do diálogo"
	)
	return await _answer(scene, point) if answer else await _miss(scene)


func _answer(scene: Node, point: Vector2) -> bool:
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	root.push_input(event, true)
	var story = scene.story
	var hud = scene.hud
	var lines: Array[String] = []
	var checked_off_hook := false
	var overlap := false
	for frame in 900:
		await process_frame
		if hud._call_box.visible:
			if hud._call_text.text not in lines:
				lines.append(hud._call_text.text)
			overlap = overlap or scene.marta.paper.visible
			if not checked_off_hook:
				checked_off_hook = true
				_check(
					scene.devices.off_hook and not scene.director.ambience.ringing,
					"Fone fora do gancho e toque silenciado"
				)
			if frame % 8 == 0:
				_advance()
		if not lines.is_empty() and not story.call_active:
			break
	var names: Array[String] = story.guard.convidados
	if not _check(names.size() == 1, "As falas concluídas registram uma autorização nominal"):
		print("D1_TELEFONE_ANSWER falas=%d autorizacoes=%d" % [lines.size(), names.size()])
		return false
	var guest: String = names[0]
	_check(
		lines == [FIRST_LINE % guest, SECOND_LINE % guest],
		"As duas falas trazem o mesmo nome registrado"
	)
	_check(
		not overlap and not hud._call_box.visible and not scene.devices.off_hook,
		"Sem sobreposição; fone volta ao gancho"
	)
	_check(story.missed == 0 and story.warnings == 0, "Atender evita a advertência")
	_check(
		hud.status_label.get_theme_font("font") == hud.FONT, "O destaque acaba depois de atender"
	)
	var expected := -99
	for entry in scene.session.queue_data:
		if entry.nome == guest:
			_check(entry.dialogue.andar_desejado == 6, "O visitante autorizado pede o 6º andar")
			expected = Validator.andar_esperado(
				entry.visitor, entry.dialogue, 1, scene.session.active_rules, entry
			)
			break
	_check(expected == 6, "A autorização permite enviar ao 6º")
	_check(
		guest in scene.desk.modal.right_page.get_parsed_text(), "O nome autorizado aparece no livro"
	)
	print(
		(
			"D1_TELEFONE_ANSWER falas=%d autorizacoes=%d nome=%s destino=%d perdidas=%d aviso=%s"
			% [
				lines.size(),
				names.size(),
				guest,
				expected,
				story.missed,
				hud._toast.text,
			]
		)
	)
	return true


func _miss(scene: Node) -> bool:
	var story = scene.story
	var ring_frames := 1  # O HUD atualiza um quadro depois do início do toque.
	var initial_ring_frames := 1
	var held_frames := 0
	var service_resumed := false
	var overlap_frames := 0
	for frame in 5400:
		if scene.devices.ringing:
			ring_frames += 1
			if held_frames == 0:
				initial_ring_frames += 1
			service_resumed = (
				service_resumed
				or (scene.stage == scene.Stage.AT_SERVICE and scene.desk._can_choose())
			)
			if scene.marta.paper.visible:
				overlap_frames += 1
		elif scene.desk._marta_present:
			held_frames += 1
		if frame % 8 == 0:
			_advance()
		await process_frame
		if story.missed > 0:
			await process_frame
			break
	_check(
		initial_ring_frames < ring_frames and held_frames > 0 and service_resumed,
		"Marta pausa o toque; fila continua depois"
	)
	_check(story.missed == 1 and story.warnings == 1, "Uma ligação perdida produz uma advertência")
	_check(absf(ring_frames / 60.0 - 22.0) <= 0.05, "Expira após 22 s de toque")
	_check(
		overlap_frames == 0 and not scene.devices.ringing and not scene.director.ambience.ringing,
		"Toque sem sobreposição e encerrado"
	)
	_check(
		scene.hud._toast_box.visible and scene.hud._toast.text == MISSED,
		"O HUD exibe o aviso de ligação perdida"
	)
	_check(
		scene.hud.status_label.get_theme_font("font") == scene.hud.FONT,
		"O destaque acaba depois de expirar"
	)
	_check(
		story.guard.convidados.is_empty() and not scene.hud._call_box.visible,
		"Sem diálogo ou autorização após expirar"
	)
	print(
		(
			(
				"D1_TELEFONE_MISS quadros_toque=%d quadros_antes_marta=%d quadros_pausa_marta=%d"
				+ " quadros_sobrepostos=%d perdidas=%d advertencias=%d aviso=%s"
			)
			% [
				ring_frames,
				initial_ring_frames,
				held_frames,
				overlap_frames,
				story.missed,
				story.warnings,
				scene.hud._toast.text,
			]
		)
	)
	return true
