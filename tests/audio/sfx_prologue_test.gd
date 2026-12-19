extends SceneTree
## Sprint 45.5: prólogo (E01, E02, E04 e a porta de vidro D06). Passos só com a câmera andando:
## calçada/escada E01, saguão E02; parada, pulo de cena e fim = silêncio. Sentar e a porta pelos
## ganchos existentes (nenhum gancho novo).
## godot --headless --fixed-fps 60 --path . -s res://tests/audio/sfx_prologue_test.gd

const PROLOGUE := "res://src/gameplay/prologue/prologue.tscn"

var checks := 0
var failures := 0
var audio: Node


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FALHA: ", label)


func _initialize() -> void:
	create_timer(300).timeout.connect(func() -> void: quit(1))
	call_deferred("_run")


func _run() -> void:
	audio = root.get_node("Audio")
	await _walk()
	await _skip()
	audio.stop_music()
	print("SFX_PROLOGUE_RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _count(id: StringName) -> int:
	return int(audio.sfx_count.get(id, 0))


func _press(action: StringName) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		root.push_input(event)


func _spawn(scale: float) -> Node:
	var node: Node = load(PROLOGUE).instantiate()
	node.time_scale = scale
	root.add_child(node)
	return node


func _loop_on(id: StringName) -> bool:
	return audio.is_sfx_loop_playing(StringName("prologue_steps_%s" % id))


func _walk() -> void:
	var node: Node = _spawn(6.0)
	var counts := {
		&"E04": _count(&"E04"), &"D06_VIDRO_ABRIR": _count(&"D06_VIDRO_ABRIR"),
		&"D06_VIDRO_FECHAR": _count(&"D06_VIDRO_FECHAR"),
	}
	var street_frames := 0
	var lobby_frames := 0
	var steps_while_still := 0
	var both := 0
	var lobby_outside := 0
	var still := 0
	var last: Vector3 = node.rig.position
	var frames := 0
	while not node.finished and frames < 20000:
		await process_frame
		frames += 1
		if frames % 10 == 0 and node._line < node._lines.size():
			_press(&"ui_right")
		var here: Vector3 = node.rig.position
		still = still + 1 if Vector2(here.x - last.x, here.z - last.z).length() < 0.0001 else 0
		last = here
		var street := _loop_on(&"E01")
		var lobby := _loop_on(&"E02")
		if street and lobby:
			both += 1
		if (street or lobby) and still >= 3:
			steps_while_still += 1
		if street:
			street_frames += 1
		if lobby:
			lobby_frames += 1
			if node.walk_time < node.walk.t_b:
				lobby_outside += 1
	check(node.finished, "prólogo termina")
	check(street_frames > 0, "calçada/escada: E01 tocou andando")
	check(lobby_frames > 0, "saguão: E02 tocou andando")
	check(both == 0, "nunca os dois pisos ao mesmo tempo")
	check(lobby_outside == 0, "E02 nunca na calçada")
	check(steps_while_still == 0, "sem passos com a câmera parada (%d quadros)" % steps_while_still)
	await _frames(10)
	check(not _loop_on(&"E01") and not _loop_on(&"E02"), "fim do prólogo: sem passos")
	check(_count(&"E04") == counts[&"E04"] + 1, "sentar: E04 uma vez")
	check(_count(&"D06_VIDRO_ABRIR") == counts[&"D06_VIDRO_ABRIR"] + 1, "porta do prédio abre: D06")
	check(_count(&"D06_VIDRO_FECHAR") == counts[&"D06_VIDRO_FECHAR"] + 1, "porta fecha: D06")
	var e01 := StringName("prologue_steps_E01")
	node.queue_free()
	await _frames(3)
	check(audio.sfx_loop(e01) == null, "cena liberada: loops de passos liberados")


func _skip() -> void:
	var node: Node = _spawn(1.0)
	var guard := 0
	while not _loop_on(&"E01") and guard < 900:
		guard += 1
		await process_frame
	check(_loop_on(&"E01"), "começo do prólogo: passos na calçada")
	# Pausa: loop filho da cena para com a árvore.
	paused = true
	var loop: Node = audio.sfx_loop(&"prologue_steps_E01")
	check(loop != null and not loop.can_process(), "pausa: passos pausados")
	paused = false
	node.skip()
	await _frames(5)
	check(not _loop_on(&"E01") and not _loop_on(&"E02"), "pular a cena: passos param")
	node.queue_free()
	await _frames(3)
